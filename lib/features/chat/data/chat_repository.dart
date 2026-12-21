import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/services/notify_event_service.dart';
import '../../../core/services/supabase_service.dart';
import '../domain/chat_receipts.dart';

class ChatRepository {
  ChatRepository({
    SupabaseClient? client,
    String storageBucket = 'project-documents',
  })  : _client = client ?? SupabaseService.client,
        _storageBucket = storageBucket;

  final SupabaseClient _client;
  final String _storageBucket;

  /// Relecture de contrôle des derniers messages : si un événement temps
  /// réel se perd (réseau de chantier), l'écran se recale quand même.
  static const _safetyRefresh = Duration(seconds: 20);
  static const _safetyWindow = 100;

  /// Messages où [column] = [value], tenus à jour par le temps réel (nouveau
  /// message, accusé ✓✓…) et par une relecture de contrôle régulière.
  Stream<List<ChatMessage>> _liveMessages(
    String column,
    String value, {
    bool Function(Map<String, dynamic> row)? keep,
  }) {
    late final StreamController<List<ChatMessage>> controller;
    RealtimeChannel? channel;
    Timer? timer;
    var rows = <String, Map<String, dynamic>>{};
    var emitted = <ChatMessage>[];
    var hasEmitted = false;
    var loaded = false;
    var liveEvents = 0;

    void emit() {
      if (controller.isClosed || !loaded) {
        return;
      }
      final messages = [
        for (final row in rows.values)
          if (keep == null || keep(row)) ChatMessage.fromMap(row),
      ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (hasEmitted && listEquals(messages, emitted)) {
        return; // rien de neuf : l'écran ne se reconstruit pas
      }
      hasEmitted = true;
      emitted = messages;
      controller.add(messages);
    }

    Future<void> reload({required bool complete}) async {
      try {
        // Un événement arrivé pendant la lecture est plus récent qu'elle : on
        // relit plutôt que de revenir en arrière (✓✓ bleu qui redeviendrait
        // gris).
        for (var attempt = 0; attempt < 3; attempt++) {
          final seen = liveEvents;
          final query =
              _client.from('project_chat_messages').select().eq(column, value);
          final fetched = complete
              ? await query
              : await query
                  .order('created_at', ascending: false)
                  .limit(_safetyWindow);
          if (seen != liveEvents) {
            continue;
          }
          rows = mergeChatRows(
            rows,
            List<Map<String, dynamic>>.from(fetched),
            complete: complete || fetched.length < _safetyWindow,
          );
          loaded = true;
          emit();
          return;
        }
      } catch (error, stack) {
        // Une relecture ratée ne remplace pas ce qui est déjà affiché.
        if (!hasEmitted && !controller.isClosed) {
          controller.addError(error, stack);
        }
      }
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        reload(complete: true);
        channel = _client
            .channel('chat-live-$column-$value-'
                '${DateTime.now().microsecondsSinceEpoch}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'project_chat_messages',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: column,
                value: value,
              ),
              callback: (payload) {
                liveEvents++;
                if (payload.eventType == PostgresChangeEvent.delete) {
                  rows.remove(payload.oldRecord['id']?.toString());
                } else {
                  rows[payload.newRecord['id'].toString()] = payload.newRecord;
                }
                emit();
              },
            )
            .subscribe((status, _) {
          // (Re)connexion : relit ce qui a pu être manqué entre-temps.
          if (status == RealtimeSubscribeStatus.subscribed) {
            reload(complete: true);
          }
        });
        timer = Timer.periodic(_safetyRefresh, (_) {
          final state = WidgetsBinding.instance.lifecycleState;
          if (state == null ||
              state == AppLifecycleState.resumed ||
              state == AppLifecycleState.inactive) {
            reload(complete: false);
          }
        });
      },
      onCancel: () async {
        timer?.cancel();
        final current = channel;
        if (current != null) {
          await _client.removeChannel(current);
        }
        await controller.close();
      },
    );
    return controller.stream;
  }

  /// Messages du chat général de l'entreprise (sans projet), sans jamais les
  /// mélanger avec les conversations de projets.
  Stream<List<ChatMessage>> streamGeneralMessages(String companyId) {
    return _liveMessages(
      'company_id',
      companyId,
      keep: (row) => row['project_id'] == null,
    );
  }

  /// Tous les messages visibles de l'entreprise (toutes conversations),
  /// pour compter les non-lus de chaque conversation.
  Stream<List<ChatMessage>> streamCompanyMessages(String companyId) {
    return _liveMessages('company_id', companyId);
  }

  /// Messages d'un projet donné uniquement.
  Stream<List<ChatMessage>> streamProjectMessages(String projectId) {
    return _liveMessages('project_id', projectId);
  }

  /// [projectId] null = message du chat général.
  Future<void> sendText({
    required String companyId,
    required String? projectId,
    required String senderId,
    required String senderName,
    required String text,
    String? recipientId,
    String? recipientName,
    String? replyToId,
  }) async {
    final now = DateTime.now();

    final message = ChatMessage(
      id: '',
      companyId: companyId,
      projectId: projectId,
      senderId: senderId,
      senderName: senderName,
      messageType: 'text',
      textContent: text.trim(),
      fileSize: 0,
      recipientId: recipientId,
      recipientName: recipientName,
      replyToId: replyToId,
      createdAt: now,
      updatedAt: now,
    );

    final id = await _insertMessage(message);

    await NotifyEventService.send(
      companyId: companyId,
      projectId: projectId,
      module: 'chat',
      // Permet d'ouvrir directement la bonne conversation au toucher.
      data: _chatNotificationData(projectId),
      title: senderName,
      body: message.textContent,
      recipientProfileId: recipientId,
      chatMessageId: id,
    );
  }

  /// Enregistre le message et renvoie son identifiant (null s'il n'a pas pu
  /// être relu : la notification de secours partira sans lui).
  Future<String?> _insertMessage(ChatMessage message) async {
    final row = await _client
        .from('project_chat_messages')
        .insert(message.toInsertMap())
        .select('id')
        .maybeSingle();
    return row?['id']?.toString();
  }

  /// [projectId] null = pièce jointe du chat général.
  Future<void> sendBinaryMessage({
    required String companyId,
    required String? projectId,
    required String senderId,
    required String senderName,
    required String messageType,
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    int? audioDurationMs,
    String? recipientId,
    String? recipientName,
    String? replyToId,
  }) async {
    final now = DateTime.now();
    final safeFileName = _sanitizeFileName(fileName);
    final folder =
        projectId == null ? 'chat/general/$companyId' : 'chat/$projectId';
    final filePath = '$folder/${now.microsecondsSinceEpoch}_$safeFileName';

    await _client.storage.from(_storageBucket).uploadBinary(
          filePath,
          bytes,
          fileOptions: FileOptions(
            contentType: mimeType,
            upsert: false,
          ),
        );

    final message = ChatMessage(
      id: '',
      companyId: companyId,
      projectId: projectId,
      senderId: senderId,
      senderName: senderName,
      messageType: messageType,
      textContent: '',
      bucketId: _storageBucket,
      filePath: filePath,
      fileName: fileName,
      mimeType: mimeType,
      fileSize: bytes.length,
      audioDurationMs: audioDurationMs,
      recipientId: recipientId,
      recipientName: recipientName,
      replyToId: replyToId,
      createdAt: now,
      updatedAt: now,
    );

    final id = await _insertMessage(message);

    await NotifyEventService.send(
      companyId: companyId,
      projectId: projectId,
      module: 'chat',
      // Permet d'ouvrir directement la bonne conversation au toucher.
      data: _chatNotificationData(projectId),
      title: senderName,
      body: _attachmentNotificationBody(messageType),
      recipientProfileId: recipientId,
      chatMessageId: id,
    );
  }

  String _attachmentNotificationBody(String messageType) {
    switch (messageType) {
      case 'image':
        return 'Photo envoyée';
      case 'audio':
        return 'Message audio envoyé';
      default:
        return 'Fichier envoyé';
    }
  }

  Future<void> deleteMessage(ChatMessage message) async {
    await _client.from('project_chat_messages').delete().eq('id', message.id);

    if (message.hasAttachment) {
      try {
        await _client.storage
            .from(message.bucketId!)
            .remove([message.filePath!]);
      } catch (_) {
        // Le message est supprimé ; la pièce jointe orpheline n'est pas bloquante.
      }
    }
  }

  /// Ma réaction à un message (null = la retirer). Une seule par personne,
  /// comme sur WhatsApp ; enregistrée par le serveur sans écraser celles
  /// des autres.
  Future<void> react(String messageId, String? emoji) async {
    await _client.rpc('chat_react', params: {
      'p_message_id': messageId,
      'p_emoji': emoji,
    });
  }

  /// Signale en une fois des messages comme reçus sur ce téléphone.
  Future<void> markDelivered(List<String> ids) async {
    if (ids.isEmpty) {
      return;
    }
    await _client.rpc('chat_mark_delivered', params: {'message_ids': ids});
  }

  /// Signale en une fois des messages comme lus (groupe et privés). Une
  /// erreur remonte : l'appelant recommencera.
  Future<void> markReadMany(List<String> ids) async {
    if (ids.isEmpty) {
      return;
    }
    await _client.rpc('chat_mark_read', params: {'message_ids': ids});
  }

  /// Modifie le texte d'un message déjà envoyé et horodate la modification.
  Future<void> editText({
    required String messageId,
    required String newText,
  }) async {
    final now = DateTime.now().toIso8601String();
    await _client.from('project_chat_messages').update({
      'text_content': newText.trim(),
      'edited_at': now,
      'updated_at': now,
    }).eq('id', messageId);
  }

  static Map<String, dynamic> _chatNotificationData(String? projectId) => {
        'conversation': projectId == null ? 'general' : 'project',
        if (projectId != null) 'projectId': projectId,
      };

  Future<String> createSignedUrl({
    required String bucketId,
    required String filePath,
    int expiresInSeconds = 3600,
  }) {
    return _client.storage
        .from(bucketId)
        .createSignedUrl(filePath, expiresInSeconds);
  }

  String _sanitizeFileName(String value) {
    return value
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
  }
}
