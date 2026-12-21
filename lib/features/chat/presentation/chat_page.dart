import '../../../shared/presentation/module_access.dart';
import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mdi_build/shared/presentation/project_module_scaffold.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/models/settings_user_entry.dart';
import '../../../core/services/firebase_push_service.dart';
import '../../../shared/presentation/module_filters.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_workspace_toolbar.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import '../../settings/presentation/providers/settings_providers.dart';
import '../domain/chat_unread.dart';
import 'providers/chat_providers.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../domain/chat_receipts.dart';

String _timeLabel(DateTime value) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(value.hour)}:${two(value.minute)}';
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

const _weekdays = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

/// Libellé d'un séparateur de date : « Aujourd'hui », « Hier », le jour de
/// la semaine pour les 7 derniers jours, sinon la date complète.
String _dayLabel(DateTime value) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(value.year, value.month, value.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) {
    return "Aujourd'hui";
  }
  if (diff == 1) {
    return 'Hier';
  }
  if (diff > 1 && diff < 7) {
    return _weekdays[value.weekday - 1];
  }
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year}';
}

/// Couleurs de l'espace de discussion, reprises de WhatsApp (clair/sombre).
class _WaColors {
  const _WaColors(this.isDark);

  factory _WaColors.of(BuildContext context) =>
      _WaColors(Theme.of(context).brightness == Brightness.dark);

  final bool isDark;

  Color get wallpaper =>
      isDark ? const Color(0xFF0B141A) : const Color(0xFFEFEAE2);
  Color get outgoing =>
      isDark ? const Color(0xFF005C4B) : const Color(0xFFD9FDD3);
  Color get incoming => isDark ? const Color(0xFF202C33) : Colors.white;
  Color get text => isDark ? const Color(0xFFE9EDEF) : const Color(0xFF111B21);
  Color get meta => isDark ? const Color(0xFF8696A0) : const Color(0xFF667781);
  Color get metaOutgoing =>
      isDark ? const Color(0xFFA9C7C1) : const Color(0xFF667781);
  Color get pill => isDark ? const Color(0xFF182229) : Colors.white;
  Color get pillText =>
      isDark ? const Color(0xFF8696A0) : const Color(0xFF54656F);
  Color get composer => isDark ? const Color(0xFF2A3942) : Colors.white;
  Color get accent => const Color(0xFF00A884);
  Color get readTick => const Color(0xFF53BDEB);

  /// Couleurs des noms d'auteurs dans les conversations à plusieurs.
  List<Color> get authorColors => isDark
      ? const [
          Color(0xFF53BDEB),
          Color(0xFFFF72A1),
          Color(0xFF06CF9C),
          Color(0xFFFFA97A),
          Color(0xFFA791FF),
          Color(0xFF71EB85),
          Color(0xFFFF6E6E),
          Color(0xFF35CDDE),
        ]
      : const [
          Color(0xFF0A6FD6),
          Color(0xFFC2185B),
          Color(0xFF00796B),
          Color(0xFFD84315),
          Color(0xFF5E35B1),
          Color(0xFF2E7D32),
          Color(0xFFC62828),
          Color(0xFF00838F),
        ];

  Color authorColor(String? key) {
    final value = key ?? '';
    var sum = 0;
    for (final unit in value.codeUnits) {
      sum += unit;
    }
    return authorColors[sum % authorColors.length];
  }
}

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key});

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage>
    with WidgetsBindingObserver {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final FocusNode _composerFocus =
      FocusNode(onKeyEvent: _handleComposerKey);
  final AudioRecorder _recorder = AudioRecorder();

  bool _sending = false;

  /// Messages déjà signalés « lus » (pas d'envoi en double).
  final Set<String> _readSent = <String>{};
  Timer? _readRetry;
  bool _recording = false;

  /// Message vocal enregistré, en attente : réécouter, supprimer ou envoyer.
  String? _voicePath;
  Duration _voiceLength = Duration.zero;
  DateTime? _recordStartedAt;
  Timer? _recordTicker;
  final AudioPlayer _voicePreview = AudioPlayer();
  bool _voicePlaying = false;

  /// Message auquel on répond (glisser la bulle vers la droite).
  ChatMessage? _replyTo;
  bool _searching = false;
  bool _filtering = false;
  bool _showJumpToBottom = false;
  String _search = '';
  String _contentFilter = 'all';

  /// Filtre « Personne » : `all`, `mine` (mes messages) ou l'identifiant
  /// d'un collègue (ses messages et nos échanges privés).
  String _personFilter = 'all';
  String? _recipientId;
  String? _recipientName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
    _voicePreview.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() => _voicePlaying = false);
      }
    });
    if (!kIsWeb) {
      FirebasePushService.clearModule('chat');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _readRetry?.cancel();
    _recordTicker?.cancel();
    _voicePreview.dispose();
    _messageController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _composerFocus.dispose();
    _recorder.dispose();
    super.dispose();
  }

  void _onScroll() {
    final show = _scrollController.hasClients && _scrollController.offset > 320;
    if (show != _showJumpToBottom) {
      setState(() => _showJumpToBottom = show);
    }
  }

  /// La liste est inversée : la position 0 correspond aux derniers messages.
  void _jumpToBottom() {
    if (!_scrollController.hasClients) {
      return;
    }
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  /// Sur ordinateur (web/bureau) : Entrée envoie, Maj+Entrée va à la ligne.
  KeyEventResult _handleComposerKey(FocusNode node, KeyEvent event) {
    final desktopLike = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
    if (!desktopLike || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final isEnter = event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!isEnter || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    _sendText();
    return KeyEventResult.handled;
  }

  /// Destination de l'envoi, d'après le seul sélecteur du haut : « Tous les
  /// projets » = message général (hors projet), sinon le projet choisi.
  Future<({bool ok, String? projectId})> _resolveTarget() async {
    if (ref.read(projectScopeAllProvider)) {
      // Une réponse reste dans la conversation du message d'origine.
      return (ok: true, projectId: _replyTo?.projectId);
    }
    final project = await ref.read(selectedProjectProvider.future);
    if (project == null) {
      return (ok: false, projectId: null);
    }
    return (ok: true, projectId: project.id);
  }

  void _showAllProjects() {
    ref.read(projectScopeAllProvider.notifier).set(true);
    _jumpToBottom();
  }

  List<SettingsUserEntry> _colleagues() {
    final profile = ref.read(currentProfileProvider).value;
    if (profile == null) {
      return const [];
    }
    return (ref.read(companyUsersProvider(profile.companyId)).value ??
            const <SettingsUserEntry>[])
        .where((u) => u.id != profile.id)
        .toList();
  }

  /// Le filtre « Personne » désigne un collègue (pas « tous » ni « moi »).
  String? get _personPeer =>
      _personFilter == 'all' || _personFilter == 'mine' ? null : _personFilter;

  /// Destinataire réel : la personne choisie pour ce message ; sinon, en
  /// conversation filtrée sur un collègue, ce collègue ; sinon tout le monde.
  ({String? id, String? name}) get _effectiveRecipient {
    if (_recipientId != null) {
      return (id: _recipientId, name: _recipientName);
    }
    // Réponse à un message privé : la réponse reste privée entre nous.
    final reply = _replyTo;
    final myId = ref.read(currentProfileProvider).value?.id;
    if (reply != null && reply.recipientId != null) {
      final mine = reply.senderId == myId;
      return (
        id: mine ? reply.recipientId : reply.senderId,
        name: mine ? reply.recipientName : _authorOf(reply),
      );
    }
    final peer = _personPeer;
    if (peer == null) {
      return (id: null, name: null);
    }
    final name = _colleagues()
        .where((u) => u.id == peer)
        .map((u) => u.displayName)
        .firstOrNull;
    return (id: peer, name: name);
  }

  void _refresh() {
    ref.invalidate(currentProjectMessagesProvider);
    ref.invalidate(companyChatMessagesProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Messages actualisés'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _closeSearch() {
    _searchController.clear();
    setState(() {
      _searching = false;
      _search = '';
    });
  }

  bool get _hasMessageFilters =>
      _search.trim().isNotEmpty ||
      _contentFilter != 'all' ||
      _personFilter != 'all';

  void _resetMessageFilters() {
    _searchController.clear();
    setState(() {
      _search = '';
      _contentFilter = 'all';
      _personFilter = 'all';
    });
  }

  void _toggleMessageFilters() {
    FocusScope.of(context).unfocus();
    setState(() => _filtering = !_filtering);
  }

  List<ChatMessage> _filterMessages(List<ChatMessage> all, String? myId) {
    final query = _search.trim().toLowerCase();
    final peer = _personPeer;
    return all.where((message) {
      final contentMatch =
          _contentFilter == 'all' || message.messageType == _contentFilter;
      final authorMatch = switch (_personFilter) {
        'all' => true,
        'mine' => myId != null && message.senderId == myId,
        // Ses messages à tous ou à moi, et les miens qui lui sont adressés.
        _ => (message.senderId == peer &&
                (message.recipientId == null || message.recipientId == myId)) ||
            (myId != null &&
                message.senderId == myId &&
                message.recipientId == peer),
      };
      final textMatch = query.isEmpty ||
          message.textContent.toLowerCase().contains(query) ||
          message.senderName.toLowerCase().contains(query) ||
          (message.fileName ?? '').toLowerCase().contains(query);
      return contentMatch && authorMatch && textMatch;
    }).toList();
  }

  Widget _buildMessageFilters(List<SettingsUserEntry> colleagues) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 178,
              child: ModuleFilterDropdown<String>(
                label: 'Type de contenu',
                value: _contentFilter,
                items: const [
                  DropdownMenuItem(
                      value: 'all', child: Text('Tous les contenus')),
                  DropdownMenuItem(value: 'text', child: Text('Textes')),
                  DropdownMenuItem(value: 'image', child: Text('Photos')),
                  DropdownMenuItem(value: 'file', child: Text('Documents')),
                  DropdownMenuItem(value: 'audio', child: Text('Audio')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _contentFilter = value);
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 178,
              child: ModuleFilterDropdown<String>(
                label: 'Personne',
                value: _personFilter,
                items: [
                  const DropdownMenuItem(
                      value: 'all', child: Text('Tout le monde')),
                  const DropdownMenuItem(
                      value: 'mine', child: Text('Mes messages')),
                  for (final entry in colleagues)
                    DropdownMenuItem(
                      value: entry.id,
                      child: Text(entry.displayName,
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _personFilter = value);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendText() async {
    if (_sending) {
      return;
    }

    final text = _messageController.text.trim();
    if (text.isEmpty) {
      return;
    }

    final profile = await ref.read(currentProfileProvider.future);
    final target = await _resolveTarget();

    if (profile == null || !target.ok) {
      return;
    }

    setState(() {
      _sending = true;
    });

    try {
      await ref.read(chatRepositoryProvider).sendText(
            companyId: profile.companyId,
            projectId: target.projectId,
            senderId: profile.id,
            senderName: '${profile.fullName} · ${profile.role.label}',
            text: text,
            recipientId: _effectiveRecipient.id,
            recipientName: _effectiveRecipient.name,
            replyToId: _replyTo?.id,
          );

      _messageController.clear();
      _replyTo = null;
      _jumpToBottom();
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur message : $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _recipientId = null;
          _recipientName = null;
        });
      }
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 88,
    );

    if (picked == null) {
      return;
    }

    final bytes = await picked.readAsBytes();

    await _sendAttachment(
      bytes: bytes,
      fileName: picked.name,
      mimeType: _resolveMimeType(picked.name, preferred: 'image/jpeg'),
      messageType: 'image',
    );
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFiles(
      allowMultiple: false,
      withData: true,
      type: FileType.any,
    );

    if (picked == null || picked.files.isEmpty) {
      return;
    }

    final file = picked.files.single;
    final bytes = file.bytes;

    if (bytes == null) {
      return;
    }

    await _sendAttachment(
      bytes: bytes,
      fileName: file.name,
      mimeType: _resolveMimeType(file.name),
      messageType: 'file',
    );
  }

  /// Message vocal, comme sur WhatsApp : enregistrer, puis réécouter,
  /// supprimer ou envoyer.
  Future<void> _startRecording() async {
    final allowed = await _recorder.hasPermission();
    if (!allowed) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone non autorisé.')),
        );
      }
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final path =
        '${tempDir.path}/chat_record_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(), path: path);
    if (!mounted) {
      return;
    }

    final startedAt = DateTime.now();
    _recordStartedAt = startedAt;
    _recordTicker?.cancel();
    _recordTicker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) {
        setState(() => _voiceLength = DateTime.now().difference(startedAt));
      }
    });
    setState(() {
      _recording = true;
      _voicePath = null;
      _voiceLength = Duration.zero;
    });
  }

  /// Arrête l'enregistrement : le message attend (réécouter, supprimer ou
  /// envoyer).
  Future<void> _stopRecording() async {
    _recordTicker?.cancel();
    final path = await _recorder.stop();
    if (!mounted) {
      return;
    }
    final startedAt = _recordStartedAt;
    setState(() {
      _recording = false;
      _voicePath = path;
      if (startedAt != null) {
        _voiceLength = DateTime.now().difference(startedAt);
      }
    });
  }

  /// Supprime le message vocal (en cours ou enregistré) sans l'envoyer.
  Future<void> _discardVoice() async {
    _recordTicker?.cancel();
    var path = _voicePath;
    if (_recording) {
      path = await _recorder.stop();
    }
    await _voicePreview.stop();
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {
        // Fichier temporaire : sans importance.
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _recording = false;
      _voicePath = null;
      _voicePlaying = false;
      _voiceLength = Duration.zero;
    });
  }

  Future<void> _toggleVoicePreview() async {
    final path = _voicePath;
    if (path == null) {
      return;
    }
    if (_voicePlaying) {
      await _voicePreview.pause();
      if (mounted) {
        setState(() => _voicePlaying = false);
      }
      return;
    }
    await _voicePreview.play(DeviceFileSource(path));
    if (mounted) {
      setState(() => _voicePlaying = true);
    }
  }

  /// Envoie le message vocal (arrête d'abord l'enregistrement en cours). En
  /// cas d'échec, il reste en attente pour un nouvel essai.
  Future<void> _sendVoice() async {
    if (_recording) {
      await _stopRecording();
    }
    final path = _voicePath;
    if (path == null) {
      return;
    }
    await _voicePreview.stop();
    final file = File(path);
    if (!await file.exists()) {
      await _discardVoice();
      return;
    }
    final sent = await _sendAttachment(
      bytes: await file.readAsBytes(),
      fileName: 'audio_${DateTime.now().millisecondsSinceEpoch}.m4a',
      mimeType: 'audio/mp4',
      messageType: 'audio',
      audioDurationMs: _voiceLength.inMilliseconds,
    );
    if (sent) {
      await _discardVoice();
    }
  }

  void _startReply(ChatMessage message) {
    setState(() => _replyTo = message);
    _composerFocus.requestFocus();
  }

  /// Envoie une pièce jointe ; renvoie true si elle est partie.
  Future<bool> _sendAttachment({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required String messageType,
    int? audioDurationMs,
  }) async {
    if (_sending) {
      return false;
    }

    final profile = await ref.read(currentProfileProvider.future);
    final target = await _resolveTarget();

    if (profile == null || !target.ok) {
      return false;
    }

    setState(() {
      _sending = true;
    });

    try {
      await ref.read(chatRepositoryProvider).sendBinaryMessage(
            companyId: profile.companyId,
            projectId: target.projectId,
            senderId: profile.id,
            senderName: '${profile.fullName} · ${profile.role.label}',
            messageType: messageType,
            bytes: bytes,
            fileName: fileName,
            mimeType: mimeType,
            audioDurationMs: audioDurationMs,
            recipientId: _effectiveRecipient.id,
            recipientName: _effectiveRecipient.name,
            replyToId: _replyTo?.id,
          );
      _replyTo = null;
      _jumpToBottom();
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur pièce jointe : $error')),
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _recipientId = null;
          _recipientName = null;
        });
      }
    }
  }

  String _resolveMimeType(String fileName, {String? preferred}) {
    if (preferred != null && preferred.trim().isNotEmpty) {
      return preferred;
    }

    final lower = fileName.toLowerCase();

    if (lower.endsWith('.png')) {
      return 'image/png';
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.pdf')) {
      return 'application/pdf';
    }
    if (lower.endsWith('.txt')) {
      return 'text/plain';
    }
    if (lower.endsWith('.mp3')) {
      return 'audio/mpeg';
    }
    if (lower.endsWith('.m4a')) {
      return 'audio/mp4';
    }

    return 'application/octet-stream';
  }

  /// Retour dans l'appli : les messages arrivés entre-temps sont lus.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  /// Accusés de lecture : marque comme lus les messages qui me sont
  /// adressés dans la conversation affichée (après le rendu), seulement si
  /// l'appli est à l'écran. En cas d'échec (réseau), nouvel essai.
  void _scheduleMarkRead(List<ChatMessage> messages, String? myId) {
    if (myId == null) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.detached) {
      return;
    }
    final ids = toMarkRead(messages, myId).where(_readSent.add).toList();
    if (ids.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _readSent.removeAll(ids);
        return;
      }
      try {
        await ref.read(chatRepositoryProvider).markReadMany(ids);
      } catch (_) {
        _readSent.removeAll(ids);
        _readRetry?.cancel();
        _readRetry = Timer(const Duration(seconds: 5), () {
          if (mounted) {
            setState(() {});
          }
        });
      }
    });
  }

  /// Conversation affichée = lue jusqu'à son dernier message (pastille).
  void _scheduleMarkSeen(List<ChatMessage> messages, String key) {
    if (messages.isEmpty) {
      return;
    }
    var latest = messages.first.createdAt;
    for (final m in messages) {
      if (m.createdAt.isAfter(latest)) {
        latest = m.createdAt;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(chatReadStateProvider.notifier).markSeen(key, latest);
      }
    });
  }

  Future<void> _pickRecipient(List<SettingsUserEntry> recipients) async {
    final picked = await showModalBottomSheet<SettingsUserEntry?>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Destinataire',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.groups_outlined),
                  title: const Text('Tout le monde'),
                  subtitle:
                      const Text('Message visible par toute la conversation'),
                  selected: _recipientId == null,
                  onTap: () => Navigator.of(sheetContext).pop(),
                ),
                for (final entry in recipients)
                  ListTile(
                    leading: const Icon(Icons.lock_person_outlined),
                    title: Text(entry.displayName),
                    subtitle: Text('Message privé · ${entry.role}'),
                    selected: entry.id == _recipientId,
                    onTap: () => Navigator.of(sheetContext).pop(entry),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted) {
      return;
    }
    setState(() {
      _recipientId = picked?.id;
      _recipientName = picked?.displayName;
    });
  }

  Future<void> _openAttachMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        Widget option(
          IconData icon,
          String label,
          Color color,
          Future<void> Function() action,
        ) {
          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Navigator.of(sheetContext).pop();
              action();
            },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: color,
                    child: Icon(icon, color: Colors.white, size: 26),
                  ),
                  const SizedBox(height: 8),
                  Text(label),
                ],
              ),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 12,
              runSpacing: 8,
              children: [
                option(
                  Icons.photo_library_rounded,
                  'Galerie',
                  const Color(0xFFBF59CF),
                  _pickImage,
                ),
                option(
                  Icons.insert_drive_file_rounded,
                  'Document',
                  const Color(0xFF7F66FF),
                  _pickFile,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final wa = _WaColors.of(context);
    final projectAsync = ref.watch(selectedProjectProvider);
    final project = projectAsync.value;
    // Un seul choix, celui du haut : « Tous les projets » réunit toutes les
    // conversations (chantiers et messages généraux), un projet ouvre la
    // sienne.
    final scopeAll = ref.watch(projectScopeAllProvider);
    final noProject = !scopeAll && projectAsync.hasValue && project == null;
    // Les notifications des autres projets restent affichées.
    FirebasePushService.visibleChatProject = scopeAll ? null : project?.id;
    final messagesAsync = scopeAll
        ? ref.watch(allChatMessagesProvider)
        : ref.watch(currentProjectMessagesProvider);
    final projectNames = scopeAll
        ? <String, String>{
            for (final p in ref.watch(projectsProvider).value ?? const [])
              p.id: p.name,
          }
        : const <String, String>{};
    final profile = ref.watch(currentProfileProvider).value;
    final List<SettingsUserEntry> recipients = profile == null
        ? const []
        : (ref.watch(companyUsersProvider(profile.companyId)).value ?? const [])
            .where((entry) => entry.id != profile.id)
            .toList();
    final availableHeight = MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final shortViewport = availableHeight < 300;
    final unread = ref.watch(chatUnreadByConversationProvider);
    final conversationKey = chatConversationKey(project?.id);
    // Non-lus affichés dans la liste des projets du haut.
    final badges = <String, int>{
      ProjectWorkspaceToolbar.allProjectsKey:
          unread.values.fold<int>(0, (sum, n) => sum + n),
      for (final e in unread.entries)
        if (e.key != 'general') e.key: e.value,
    };

    return ProjectModuleScaffold(
      backgroundColor: wa.wallpaper,
      projectBadges: badges,
      appBar: _buildAppBar(
        context,
        scopeAll: scopeAll,
        projectName: project?.name,
        shortViewport: shortViewport,
      ),
      body: Column(
        children: [
          if (!noProject &&
              _filtering &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            _buildMessageFilters(recipients),
          if (!noProject && _hasMessageFilters && !shortViewport)
            Material(
              color: Theme.of(context).colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        messagesAsync.hasValue
                            ? '${_filterMessages(messagesAsync.value!, profile?.id).length} '
                                'sur ${messagesAsync.value!.length} messages'
                            : 'Filtrage de la conversation',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    IconButton(
                      constraints:
                          const BoxConstraints(minWidth: 36, minHeight: 32),
                      padding: const EdgeInsets.all(6),
                      tooltip: 'Réinitialiser les filtres du chat',
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 20),
                      onPressed: _resetMessageFilters,
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: noProject
                ? _NoProjectPanel(onShowAll: _showAllProjects)
                : _buildMessages(
                    wa,
                    messagesAsync,
                    myId: profile?.id,
                    scopeAll: scopeAll,
                    projectName: project?.name,
                    conversationKey: conversationKey,
                    members: {
                      for (final entry in recipients)
                        entry.id: entry.displayName,
                    },
                    projectNames: scopeAll ? projectNames : null,
                  ),
          ),
          if (!noProject)
            ModuleEditGate(
              module: 'chat',
              child: _buildComposer(wa, recipients),
            ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    required bool scopeAll,
    required String? projectName,
    required bool shortViewport,
  }) {
    final theme = Theme.of(context);
    final onBar = theme.appBarTheme.foregroundColor ?? Colors.white;

    if (_searching) {
      return AppBar(
        toolbarHeight: shortViewport ? 44 : null,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Fermer la recherche',
          onPressed: _closeSearch,
        ),
        titleSpacing: 0,
        title: TextField(
          controller: _searchController,
          autofocus: true,
          cursorColor: onBar,
          style: TextStyle(color: onBar, fontSize: 17),
          onChanged: (value) => setState(() => _search = value),
          decoration: InputDecoration(
            hintText: 'Rechercher dans la conversation…',
            hintStyle: TextStyle(color: onBar.withValues(alpha: 0.7)),
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
        actions: [
          if (_hasMessageFilters && shortViewport)
            IconButton(
              tooltip: 'Réinitialiser les filtres du chat',
              icon: const Icon(Icons.filter_alt_off_outlined),
              onPressed: _resetMessageFilters,
            ),
          IconButton(
            icon:
                Icon(_filtering ? Icons.filter_alt : Icons.filter_alt_outlined),
            tooltip: 'Filtres des messages',
            onPressed: _toggleMessageFilters,
          ),
          if (_search.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Effacer',
              onPressed: () {
                _searchController.clear();
                setState(() => _search = '');
              },
            ),
        ],
      );
    }

    final title =
        scopeAll ? 'Tous les projets' : (projectName ?? 'Chat projet');
    final subtitle = scopeAll
        ? 'Tous les chantiers et messages généraux'
        : 'Conversation du projet';

    return AppBar(
      toolbarHeight: shortViewport ? 44 : null,
      titleSpacing: 8,
      title: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: onBar.withValues(alpha: 0.18),
            child: Icon(
              scopeAll ? Icons.groups_rounded : Icons.apartment_rounded,
              color: onBar,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: onBar,
                  ),
                ),
                if (!shortViewport)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: onBar.withValues(alpha: 0.82),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (_hasMessageFilters && shortViewport)
          IconButton(
            tooltip: 'Réinitialiser les filtres du chat',
            icon: const Icon(Icons.filter_alt_off_outlined),
            onPressed: _resetMessageFilters,
          ),
        IconButton(
          icon: Icon(
              _filtering || _contentFilter != 'all' || _personFilter != 'all'
                  ? Icons.filter_alt
                  : Icons.filter_alt_outlined),
          tooltip: 'Filtres des messages',
          onPressed: _toggleMessageFilters,
        ),
        IconButton(
          icon: const Icon(Icons.search),
          tooltip: 'Rechercher',
          onPressed: () => setState(() => _searching = true),
        ),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Actualiser',
          onPressed: _refresh,
        ),
      ],
    );
  }

  Widget _buildMessages(
    _WaColors wa,
    AsyncValue<List<ChatMessage>> messagesAsync, {
    required String? myId,
    required bool scopeAll,
    required String? projectName,
    required String conversationKey,
    Map<String, String> members = const {},
    Map<String, String>? projectNames,
  }) {
    return messagesAsync.when(
      data: (all) {
        _scheduleMarkRead(all, myId);
        if (projectNames == null) {
          _scheduleMarkSeen(all, conversationKey);
        } else {
          // Vue « Tous les projets » : chaque conversation affichée est vue.
          final byKey = <String, List<ChatMessage>>{};
          for (final m in all) {
            byKey
                .putIfAbsent(chatConversationKey(m.projectId), () => [])
                .add(m);
          }
          byKey.forEach((key, list) => _scheduleMarkSeen(list, key));
        }

        final messages = _filterMessages(all, myId);
        final byId = {for (final m in all) m.id: m};

        if (messages.isEmpty) {
          return _ChatNotice(
            wa: wa,
            icon: _hasMessageFilters ? Icons.search_off : Icons.forum_outlined,
            text: _hasMessageFilters
                ? 'Aucun message ne correspond aux filtres de cette conversation.'
                : scopeAll
                    ? 'Aucun message pour l’instant.\nUn message écrit ici est '
                        'visible par toute l’équipe et n’est rattaché à aucun '
                        'projet.'
                    : 'Aucun message pour ${projectName ?? 'ce projet'}.\n'
                        'Écrivez le premier message de la conversation.',
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxBubble =
                (constraints.maxWidth * 0.80).clamp(160.0, 560.0).toDouble();

            return Stack(
              children: [
                ListView.builder(
                  controller: _scrollController,
                  reverse: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final index = messages.length - 1 - i;
                    final message = messages[index];
                    final previous = index > 0 ? messages[index - 1] : null;
                    final showDate = previous == null ||
                        !_sameDay(previous.createdAt, message.createdAt);
                    final firstOfGroup =
                        showDate || previous.senderId != message.senderId;
                    final isMine = myId != null && message.senderId == myId;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDate)
                          _DateChip(wa: wa, date: message.createdAt),
                        _MessageBubble(
                          key: ValueKey(message.id),
                          message: message,
                          quoted: message.replyToId == null
                              ? null
                              : byId[message.replyToId],
                          onReply: _startReply,
                          members: members,
                          contextLabel: projectNames == null
                              ? null
                              : message.projectId == null
                                  ? 'Chat général'
                                  : projectNames[message.projectId] ?? 'Projet',
                          isMine: isMine,
                          myId: myId,
                          firstOfGroup: firstOfGroup,
                          showAuthor: !isMine && firstOfGroup,
                          maxWidth: maxBubble,
                          wa: wa,
                        ),
                      ],
                    );
                  },
                ),
                if (_showJumpToBottom)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Material(
                      color: wa.pill,
                      shape: const CircleBorder(),
                      elevation: 2,
                      child: IconButton(
                        tooltip: 'Derniers messages',
                        icon: Icon(
                          Icons.keyboard_double_arrow_down,
                          color: wa.meta,
                        ),
                        onPressed: _jumpToBottom,
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ChatNotice(
        wa: wa,
        icon: Icons.error_outline,
        text: 'Erreur chat : $error',
      ),
    );
  }

  Widget _buildComposer(_WaColors wa, List<SettingsUserEntry> recipients) {
    final privateTo = _effectiveRecipient;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_replyTo != null)
              _ReplyBanner(
                wa: wa,
                message: _replyTo!,
                onClose: () => setState(() => _replyTo = null),
              ),
            if (privateTo.id != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                decoration: BoxDecoration(
                  color: wa.composer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border(left: BorderSide(color: wa.accent, width: 4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline, size: 16, color: wa.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Message privé à ${privateTo.name ?? 'Utilisateur'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: wa.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Envoyer à tout le monde',
                      icon: Icon(Icons.close, size: 20, color: wa.meta),
                      onPressed: () => setState(() {
                        _recipientId = null;
                        _recipientName = null;
                        // Conversation filtrée sur ce collègue : on revient
                        // à toute l'équipe.
                        if (_personPeer != null) {
                          _personFilter = 'all';
                        }
                      }),
                    ),
                  ],
                ),
              ),
            if (_recording || _voicePath != null)
              _buildVoiceBar(wa)
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      decoration: BoxDecoration(
                        color: wa.composer,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 1.5,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Message privé',
                            icon: Icon(
                              privateTo.id == null
                                  ? Icons.person_add_alt_1_outlined
                                  : Icons.lock_person,
                              color: privateTo.id == null ? wa.meta : wa.accent,
                            ),
                            onPressed: _sending || recipients.isEmpty
                                ? null
                                : () => _pickRecipient(recipients),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _messageController,
                              focusNode: _composerFocus,
                              enabled: !_recording,
                              minLines: 1,
                              maxLines: 5,
                              keyboardType: TextInputType.multiline,
                              textCapitalization: TextCapitalization.sentences,
                              cursorColor: wa.accent,
                              style: TextStyle(color: wa.text, fontSize: 16),
                              decoration: InputDecoration(
                                hintText: _recording
                                    ? 'Enregistrement audio…'
                                    : 'Message',
                                hintStyle: TextStyle(color: wa.meta),
                                filled: false,
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 13),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Joindre un fichier',
                            icon: Transform.rotate(
                              angle: -0.7,
                              child: Icon(Icons.attach_file, color: wa.meta),
                            ),
                            onPressed:
                                _sending || _recording ? null : _openAttachMenu,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _messageController,
                    builder: (context, value, _) {
                      final hasText = value.text.trim().isNotEmpty;
                      return _RoundActionButton(
                        color: wa.accent,
                        icon: hasText ? Icons.send_rounded : Icons.mic_rounded,
                        tooltip: hasText ? 'Envoyer' : 'Message vocal',
                        busy: _sending,
                        onPressed: _sending
                            ? null
                            : (hasText ? _sendText : _startRecording),
                      );
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Message vocal : enregistrement en cours ou réécoute avant envoi.
  Widget _buildVoiceBar(_WaColors wa) {
    String two(int v) => v.toString().padLeft(2, '0');
    final length =
        '${_voiceLength.inMinutes}:${two(_voiceLength.inSeconds % 60)}';
    const red = Color(0xFFE53935);
    return Row(
      children: [
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              color: wa.composer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Supprimer le message vocal',
                  icon: const Icon(Icons.delete_outline, color: red),
                  onPressed: _sending ? null : _discardVoice,
                ),
                if (_recording) ...[
                  const Icon(Icons.fiber_manual_record, color: red, size: 14),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Enregistrement… $length',
                      style: TextStyle(color: wa.text, fontSize: 15),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Arrêter pour réécouter',
                    icon: Icon(Icons.stop_circle_outlined, color: wa.accent),
                    onPressed: _stopRecording,
                  ),
                ] else ...[
                  IconButton(
                    tooltip: _voicePlaying ? 'Pause' : 'Réécouter',
                    icon: Icon(
                      _voicePlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_fill,
                      color: wa.accent,
                    ),
                    onPressed: _toggleVoicePreview,
                  ),
                  Expanded(
                    child: Text(
                      'Message vocal · $length',
                      style: TextStyle(color: wa.text, fontSize: 15),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        _RoundActionButton(
          color: wa.accent,
          icon: Icons.send_rounded,
          tooltip: 'Envoyer le message vocal',
          busy: _sending,
          onPressed: _sending ? null : _sendVoice,
        ),
      ],
    );
  }
}

class _NoProjectPanel extends StatelessWidget {
  const _NoProjectPanel({required this.onShowAll});

  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.apartment_rounded,
                    size: 40,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Aucun projet sélectionné',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Choisissez un projet dans la liste en haut pour ouvrir '
                    'sa conversation, ou affichez tous les projets.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: onShowAll,
                    icon: const Icon(Icons.groups_rounded),
                    label: const Text('Voir tous les projets'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Encart d'information centré sur le fond de discussion (vide, erreur…).
class _ChatNotice extends StatelessWidget {
  const _ChatNotice({
    required this.wa,
    required this.icon,
    required this.text,
  });

  final _WaColors wa;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: wa.pill,
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 1,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: wa.pillText),
                const SizedBox(height: 8),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: wa.pillText, height: 1.4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.wa, required this.date});

  final _WaColors wa;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: wa.pill,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 1,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          _dayLabel(date),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: wa.pillText,
          ),
        ),
      ),
    );
  }
}

class _RoundActionButton extends StatelessWidget {
  const _RoundActionButton({
    required this.color,
    required this.icon,
    required this.tooltip,
    required this.busy,
    required this.onPressed,
  });

  final Color color;
  final IconData icon;
  final String tooltip;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Material(
            color: color,
            shape: const CircleBorder(),
            elevation: 1,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(icon, color: Colors.white, size: 24),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Petite pointe de bulle (comme WhatsApp) sur le premier message d'un groupe.
class _BubbleTailPainter extends CustomPainter {
  const _BubbleTailPainter({required this.color, required this.isMine});

  final Color color;
  final bool isMine;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (isMine) {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(0, size.height)
        ..close();
    } else {
      path
        ..moveTo(size.width, 0)
        ..lineTo(0, 0)
        ..lineTo(size.width, size.height)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BubbleTailPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isMine != isMine;
}

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.myId,
    required this.firstOfGroup,
    required this.showAuthor,
    required this.maxWidth,
    required this.wa,
    this.members = const {},
    this.contextLabel,
    this.quoted,
    this.onReply,
  });

  final ChatMessage message;

  /// Message cité (réponse) ; null s'il n'est plus disponible.
  final ChatMessage? quoted;
  final ValueChanged<ChatMessage>? onReply;

  /// Membres de l'entreprise autres que moi (accusés des messages de groupe).
  /// Autres personnes de l'entreprise (identifiant → nom).
  final Map<String, String> members;

  /// Chantier du message (vue « Tous les projets »).
  final String? contextLabel;
  final bool isMine;
  final String? myId;
  final bool firstOfGroup;
  final bool showAuthor;
  final double maxWidth;
  final _WaColors wa;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer le message'),
        content: const Text('Ce message sera supprimé pour tout le monde.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: PremiumButtonStyles.destructive(context),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ref.read(chatRepositoryProvider).deleteMessage(message);
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur suppression : $error')),
      );
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController(text: message.textContent);
    final newText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier le message'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 5,
          decoration: const InputDecoration(hintText: 'Nouveau texte'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (newText == null || newText.isEmpty || newText == message.textContent) {
      return;
    }

    try {
      await ref
          .read(chatRepositoryProvider)
          .editText(messageId: message.id, newText: newText);
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur modification : $error')),
      );
    }
  }

  Future<void> _react(
    BuildContext context,
    WidgetRef ref,
    String? emoji,
  ) async {
    try {
      await ref.read(chatRepositoryProvider).react(message.id, emoji);
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$error'.contains('chat_react')
            ? 'Réactions pas encore activées : passez le script SQL '
                '2026_chat_reponses_reactions.sql.'
            : 'Réaction impossible : $error'),
      ));
    }
  }

  /// Appui long (ou clic droit) : réagir, répondre, copier ; pour mes
  /// messages, aussi « lu par », modifier et supprimer.
  void _showActions(BuildContext context, WidgetRef ref) {
    if (message.id.isEmpty) {
      return;
    }
    final error = Theme.of(context).colorScheme.error;
    final readerNames = [
      for (final id in groupReaders(message)) members[id] ?? 'Utilisateur',
    ];
    final mine = myId == null ? null : message.reactions[myId];
    final reactionNames = [
      for (final e in message.reactions.entries)
        '${e.key == myId ? 'Vous' : members[e.key] ?? 'Utilisateur'} ${e.value}',
    ];

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  children: [
                    for (final emoji in _quickReactions)
                      Semantics(
                        button: true,
                        selected: emoji == mine,
                        label: 'Réagir $emoji',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(24),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _react(context, ref, emoji == mine ? null : emoji);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: emoji == mine
                                  ? wa.accent.withValues(alpha: 0.22)
                                  : null,
                            ),
                            child: Text(emoji,
                                style: const TextStyle(fontSize: 26)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (reactionNames.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.emoji_emotions_outlined),
                  title: Text(reactionNames.join(' · ')),
                  subtitle: mine == null
                      ? null
                      : const Text('Touchez votre emoji pour le retirer'),
                ),
              if (onReply != null)
                ListTile(
                  leading: const Icon(Icons.reply),
                  title: const Text('Répondre'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onReply!(message);
                  },
                ),
              if (message.isText)
                ListTile(
                  leading: const Icon(Icons.copy_outlined),
                  title: const Text('Copier le texte'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Clipboard.setData(ClipboardData(text: message.textContent));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Texte copié'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
              if (isMine && message.recipientId == null)
                ListTile(
                  leading: Icon(Icons.done_all, color: wa.readTick),
                  title: Text(readerNames.isEmpty
                      ? 'Pas encore lu'
                      : 'Lu par : ${readerNames.join(', ')}'),
                ),
              if (isMine && message.isText)
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Modifier'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _edit(context, ref);
                  },
                ),
              if (isMine)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: error),
                  title: Text('Supprimer', style: TextStyle(color: error)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _delete(context, ref);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final background = isMine ? wa.outgoing : wa.incoming;
    final metaColor = isMine ? wa.metaOutgoing : wa.meta;
    // Accusés sur tous mes messages (texte, photo, audio, fichier ; groupe
    // ou privé) : ✓ envoyé, ✓✓ reçu, ✓✓ bleu lu.
    final showReceipt = isMine;
    final receipt = receiptFor(message);
    // Message de groupe lu par une partie de l'équipe : « 1/2 ».
    final readers = groupReaders(message).length;
    final partialRead = showReceipt &&
        message.recipientId == null &&
        readers > 0 &&
        readers < members.length;
    final metaWidth = 38.0 +
        (message.isEdited ? 52 : 0) +
        (showReceipt ? 20 : 0) +
        (partialRead ? 26 : 0);

    final meta = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (message.isEdited)
          Text(
            'modifié ',
            style: TextStyle(
              fontSize: 11.5,
              fontStyle: FontStyle.italic,
              color: metaColor,
            ),
          ),
        Text(
          _timeLabel(message.createdAt),
          style: TextStyle(fontSize: 11.5, color: metaColor),
        ),
        if (showReceipt) ...[
          const SizedBox(width: 3),
          Icon(
            receipt == ReceiptState.sent ? Icons.done : Icons.done_all,
            size: 16,
            color: receipt == ReceiptState.read ? wa.readTick : metaColor,
          ),
          if (partialRead)
            Text(
              ' $readers/${members.length}',
              style: TextStyle(fontSize: 11, color: wa.readTick),
            ),
        ],
      ],
    );

    final nameParts = message.senderName.split(' · ');
    final authorName = nameParts.first;
    final authorRole =
        nameParts.length > 1 ? nameParts.sublist(1).join(' · ') : null;

    final String? basePrivateLabel;
    if (message.recipientId == null) {
      basePrivateLabel = null;
    } else if (!isMine && message.recipientId == myId) {
      basePrivateLabel = 'Privé · pour vous';
    } else {
      basePrivateLabel = 'Privé · à ${message.recipientName ?? 'Utilisateur'}';
    }
    final privateLabel = [
      if (contextLabel != null) contextLabel!,
      if (basePrivateLabel != null) basePrivateLabel,
    ].join(' · ');

    final Widget content;
    if (message.isText) {
      content = Stack(
        children: [
          Text.rich(
            TextSpan(
              text: message.textContent,
              children: [
                // Réserve la place de l'heure en fin de dernière ligne.
                WidgetSpan(child: SizedBox(width: metaWidth, height: 12)),
              ],
            ),
            style: TextStyle(fontSize: 15.5, height: 1.3, color: wa.text),
          ),
          Positioned(right: 0, bottom: 0, child: meta),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.isImage && message.hasAttachment)
            _ImageAttachment(message: message)
          else if (message.isFile && message.hasAttachment)
            _FileAttachment(message: message)
          else if (message.isAudio && message.hasAttachment)
            _AudioAttachment(message: message)
          else
            Text(
              'Pièce jointe indisponible',
              style: TextStyle(fontStyle: FontStyle.italic, color: metaColor),
            ),
          const SizedBox(height: 3),
          meta,
        ],
      );
    }

    const radius = Radius.circular(8);
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: message.isImage
          ? const EdgeInsets.all(4)
          : const EdgeInsets.fromLTRB(9, 6, 9, 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.only(
          topLeft: !isMine && firstOfGroup ? Radius.zero : radius,
          topRight: isMine && firstOfGroup ? Radius.zero : radius,
          bottomLeft: radius,
          bottomRight: radius,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x21000000),
            blurRadius: 0.6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: wa.text),
        child: IconTheme.merge(
          data: IconThemeData(color: wa.text),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showAuthor)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    message.isImage ? 5 : 0,
                    message.isImage ? 2 : 0,
                    0,
                    2,
                  ),
                  child: Text.rich(
                    TextSpan(
                      text: authorName,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: wa.authorColor(message.senderId),
                      ),
                      children: [
                        if (authorRole != null)
                          TextSpan(
                            text: '  ~ $authorRole',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: wa.meta,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (privateLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                          basePrivateLabel != null
                              ? Icons.lock_outline
                              : Icons.apartment_outlined,
                          size: 12,
                          color: metaColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          privateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: metaColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (message.replyToId != null)
                _QuotedMessage(wa: wa, quoted: quoted, isMine: isMine),
              content,
            ],
          ),
        ),
      ),
    );

    final reacted = message.reactions.values.toList();
    final reactionSummary = <String>{...reacted}.take(3).join();

    final row = Padding(
      padding: EdgeInsets.only(
        top: firstOfGroup ? 6 : 2,
        bottom: reacted.isEmpty ? 0 : 16,
        left: isMine ? 48 : 8,
        right: isMine ? 8 : 48,
      ),
      child: Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: () => _showActions(context, ref),
          onSecondaryTap: () => _showActions(context, ref),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              bubble,
              if (reacted.isNotEmpty)
                Positioned(
                  bottom: -16,
                  right: isMine ? 10 : null,
                  left: isMine ? null : 10,
                  child: GestureDetector(
                    onTap: () => _showActions(context, ref),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: wa.pill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: wa.wallpaper, width: 1.5),
                      ),
                      child: Text(
                        reacted.length > 1
                            ? '$reactionSummary ${reacted.length}'
                            : reactionSummary,
                        style: TextStyle(fontSize: 13, color: wa.meta),
                      ),
                    ),
                  ),
                ),
              if (firstOfGroup)
                Positioned(
                  top: 0,
                  right: isMine ? -7 : null,
                  left: isMine ? null : -7,
                  child: CustomPaint(
                    size: const Size(8, 10),
                    painter: _BubbleTailPainter(
                      color: background,
                      isMine: isMine,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (onReply == null || message.id.isEmpty) {
      return row;
    }
    return _SwipeToReply(
      iconColor: wa.meta,
      onReply: () => onReply!(message),
      child: row,
    );
  }
}

/// Réactions proposées à l'appui long.
const _quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Auteur d'un message, sans son rôle.
String _authorOf(ChatMessage message) => message.senderName.split(' · ').first;

/// Aperçu d'un message sur une ligne (citation, réponse en cours).
String _messageSnippet(ChatMessage message) => switch (message.messageType) {
      'image' => '📷 Photo',
      'audio' => '🎤 Message vocal',
      'file' => '📄 ${message.fileName ?? 'Document'}',
      _ => message.textContent,
    };

/// Message cité en haut d'une réponse.
class _QuotedMessage extends StatelessWidget {
  const _QuotedMessage({
    required this.wa,
    required this.quoted,
    required this.isMine,
  });

  final _WaColors wa;
  final ChatMessage? quoted;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final message = quoted;
    final accent = message == null ? wa.meta : wa.authorColor(message.senderId);
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: wa.isDark ? 0.18 : 0.06),
        borderRadius: BorderRadius.circular(6),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: message == null
          ? Text(
              'Message d’origine indisponible',
              style: TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: wa.meta,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _authorOf(message),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                Text(
                  _messageSnippet(message),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, color: wa.meta),
                ),
              ],
            ),
    );
  }
}

/// Réponse en cours, au-dessus du champ de saisie.
class _ReplyBanner extends StatelessWidget {
  const _ReplyBanner({
    required this.wa,
    required this.message,
    required this.onClose,
  });

  final _WaColors wa;
  final ChatMessage message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final accent = wa.authorColor(message.senderId);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: wa.composer,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      child: Row(
        children: [
          Icon(Icons.reply, size: 18, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Réponse à ${_authorOf(message)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                ),
                Text(
                  _messageSnippet(message),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: wa.meta),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Annuler la réponse',
            icon: Icon(Icons.close, size: 20, color: wa.meta),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// Glisser une bulle vers la droite pour y répondre (comme WhatsApp).
class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({
    required this.onReply,
    required this.iconColor,
    required this.child,
  });

  final VoidCallback onReply;
  final Color iconColor;
  final Widget child;

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  static const _trigger = 64.0;
  double _dx = 0;
  bool _armed = false;

  void _reset() => setState(() {
        _dx = 0;
        _armed = false;
      });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) {
        final next = (_dx + details.delta.dx).clamp(0.0, 96.0);
        final armed = next >= _trigger;
        if (armed && !_armed) {
          HapticFeedback.selectionClick();
        }
        setState(() {
          _dx = next;
          _armed = armed;
        });
      },
      onHorizontalDragEnd: (_) {
        if (_armed) {
          widget.onReply();
        }
        _reset();
      },
      onHorizontalDragCancel: _reset,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dx > 8)
            Positioned(
              left: 8,
              child: Opacity(
                opacity: (_dx / _trigger).clamp(0.0, 1.0),
                child: Icon(Icons.reply, color: widget.iconColor),
              ),
            ),
          AnimatedContainer(
            duration: Duration(milliseconds: _dx == 0 ? 180 : 0),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(_dx, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _ImageAttachment extends ConsumerStatefulWidget {
  const _ImageAttachment({
    required this.message,
  });

  final ChatMessage message;

  @override
  ConsumerState<_ImageAttachment> createState() => _ImageAttachmentState();
}

class _ImageAttachmentState extends ConsumerState<_ImageAttachment> {
  late final Future<String> _urlFuture =
      ref.read(chatRepositoryProvider).createSignedUrl(
            bucketId: widget.message.bucketId!,
            filePath: widget.message.filePath!,
          );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _urlFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final url = snapshot.data!;

        return GestureDetector(
          onTap: () => launchUrl(
            Uri.parse(url),
            mode: LaunchMode.externalApplication,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.network(
              url,
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        );
      },
    );
  }
}

class _FileAttachment extends ConsumerWidget {
  const _FileAttachment({
    required this.message,
  });

  final ChatMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textColor = DefaultTextStyle.of(context).style.color;

    return Material(
      color: Colors.black.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () async {
          final url = await ref.read(chatRepositoryProvider).createSignedUrl(
                bucketId: message.bucketId!,
                filePath: message.filePath!,
              );

          await launchUrl(
            Uri.parse(url),
            mode: LaunchMode.externalApplication,
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.insert_drive_file_rounded,
                size: 30,
                color: textColor?.withValues(alpha: 0.75),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  message.fileName ?? 'Fichier',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AudioAttachment extends StatefulWidget {
  const _AudioAttachment({
    required this.message,
  });

  final ChatMessage message;

  @override
  State<_AudioAttachment> createState() => _AudioAttachmentState();
}

class _AudioAttachmentState extends State<_AudioAttachment> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  late final Future<String> _urlFuture = _loadUrl();

  @override
  void initState() {
    super.initState();

    _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playing = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<String> _loadUrl() {
    final container = ProviderScope.containerOf(context, listen: false);

    return container.read(chatRepositoryProvider).createSignedUrl(
          bucketId: widget.message.bucketId!,
          filePath: widget.message.filePath!,
        );
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.message.audioDurationMs == null
        ? '-'
        : (widget.message.audioDurationMs! / 1000).toStringAsFixed(0);

    return FutureBuilder<String>(
      future: _urlFuture,
      builder: (context, snapshot) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: snapshot.hasData
                  ? () async {
                      if (_playing) {
                        await _player.stop();

                        if (mounted) {
                          setState(() {
                            _playing = false;
                          });
                        }
                        return;
                      }

                      await _player.play(UrlSource(snapshot.data!));

                      if (mounted) {
                        setState(() {
                          _playing = true;
                        });
                      }
                    }
                  : null,
              icon: Icon(
                _playing
                    ? Icons.stop_circle_outlined
                    : Icons.play_circle_outline,
              ),
            ),
            Text('Audio · $seconds s'),
          ],
        );
      },
    );
  }
}
