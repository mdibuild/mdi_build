import 'package:equatable/equatable.dart';

class ChatMessage extends Equatable {
  const ChatMessage({
    required this.id,
    required this.companyId,
    required this.projectId,
    required this.senderName,
    required this.messageType,
    required this.textContent,
    required this.fileSize,
    required this.createdAt,
    required this.updatedAt,
    this.senderId,
    this.bucketId,
    this.filePath,
    this.fileName,
    this.mimeType,
    this.audioDurationMs,
    this.recipientId,
    this.recipientName,
    this.readAt,
    this.editedAt,
    this.deliveredAt,
    this.deliveredTo = const [],
    this.readBy = const [],
    this.replyToId,
    this.reactions = const {},
  });

  final String id;
  final String companyId;

  /// Projet de la conversation ; null = message du chat général.
  final String? projectId;
  final String? senderId;
  final String senderName;
  final String messageType;
  final String textContent;
  final String? bucketId;
  final String? filePath;
  final String? fileName;
  final String? mimeType;
  final int fileSize;
  final int? audioDurationMs;
  final String? recipientId;
  final String? recipientName;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Date de lecture par le destinataire (null = non lu).
  final DateTime? readAt;

  /// Date de dernière modification du texte (null = jamais modifié).
  final DateTime? editedAt;

  /// Message privé arrivé sur le téléphone du destinataire.
  final DateTime? deliveredAt;

  /// Membres chez qui le message est arrivé (messages de groupe).
  final List<String> deliveredTo;

  /// Membres qui ont lu le message.
  final List<String> readBy;

  /// Message auquel celui-ci répond (null = aucun).
  final String? replyToId;

  /// Réactions : identifiant de la personne → emoji (une par personne).
  final Map<String, String> reactions;

  bool get isGeneral => projectId == null;
  bool get isRead => readAt != null;
  bool get isEdited => editedAt != null;

  bool get isText => messageType == 'text';
  bool get isImage => messageType == 'image';
  bool get isFile => messageType == 'file';
  bool get isAudio => messageType == 'audio';
  bool get hasAttachment =>
      (bucketId ?? '').isNotEmpty && (filePath ?? '').isNotEmpty;

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] as String,
      companyId: map['company_id'] as String,
      projectId: map['project_id']?.toString(),
      senderId: map['sender_id']?.toString(),
      senderName: (map['sender_name'] as String?) ?? 'Utilisateur',
      messageType: (map['message_type'] as String?) ?? 'text',
      textContent: (map['text_content'] as String?) ?? '',
      bucketId: map['bucket_id']?.toString(),
      filePath: map['file_path']?.toString(),
      fileName: map['file_name']?.toString(),
      mimeType: map['mime_type']?.toString(),
      fileSize: _toInt(map['file_size']),
      audioDurationMs: map['audio_duration_ms'] == null
          ? null
          : _toInt(map['audio_duration_ms']),
      recipientId: map['recipient_id']?.toString(),
      recipientName: map['recipient_name']?.toString(),
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      readAt: map['read_at'] == null
          ? null
          : DateTime.tryParse(map['read_at'].toString()),
      editedAt: map['edited_at'] == null
          ? null
          : DateTime.tryParse(map['edited_at'].toString()),
      deliveredAt: map['delivered_at'] == null
          ? null
          : DateTime.tryParse(map['delivered_at'].toString()),
      deliveredTo: _ids(map['delivered_to']),
      readBy: _ids(map['read_by']),
      replyToId: map['reply_to_id']?.toString(),
      reactions: _reactions(map['reactions']),
    );
  }

  Map<String, dynamic> toInsertMap() {
    return <String, dynamic>{
      'company_id': companyId,
      'project_id': projectId,
      'sender_id': senderId,
      'sender_name': senderName,
      'message_type': messageType,
      'text_content': textContent,
      'bucket_id': bucketId,
      'file_path': filePath,
      'file_name': fileName,
      'mime_type': mimeType,
      'file_size': fileSize,
      'audio_duration_ms': audioDurationMs,
      'recipient_id': recipientId,
      'recipient_name': recipientName,
      // Colonne ajoutée par le script SQL des réponses : envoyée seulement
      // si elle sert (les messages ordinaires restent compatibles).
      if (replyToId != null) 'reply_to_id': replyToId,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// Liste d'identifiants, en tableau JSON ou au format Postgres `{a,b}`.
  static List<String> _ids(dynamic value) {
    if (value is List) {
      return [for (final v in value) v.toString()];
    }
    if (value is String && value.length > 2 && value.startsWith('{')) {
      return value.substring(1, value.length - 1).split(',');
    }
    return const <String>[];
  }

  static Map<String, String> _reactions(dynamic value) {
    if (value is! Map) {
      return const {};
    }
    return {
      for (final e in value.entries)
        if (e.value != null && e.value.toString().isNotEmpty)
          e.key.toString(): e.value.toString(),
    };
  }

  static int _toInt(dynamic value) {
    if (value == null) {
      return 0;
    }
    if (value is int) {
      return value;
    }
    return int.tryParse(value.toString()) ?? 0;
  }

  @override
  List<Object?> get props => [
        deliveredAt,
        deliveredTo,
        readBy,
        id,
        companyId,
        projectId,
        senderId,
        senderName,
        messageType,
        textContent,
        bucketId,
        filePath,
        fileName,
        mimeType,
        fileSize,
        audioDurationMs,
        recipientId,
        recipientName,
        createdAt,
        updatedAt,
        readAt,
        editedAt,
        replyToId,
        reactions,
      ];
}
