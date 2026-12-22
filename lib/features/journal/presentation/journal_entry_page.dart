import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/project.dart';
import '../../../core/models/site_journal_entry.dart';
import '../../../core/utils/formatting.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import 'journal_page.dart';
import 'journal_providers.dart';
import '../../../shared/presentation/project_create_action.dart';
import '../../../shared/presentation/select_with_create.dart';

/// Photo choisie, pas encore envoyée.
class _NewPhoto {
  _NewPhoto(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Page du journal d'un chantier pour un jour : création ou modification.
/// S'il existe déjà une page pour ce chantier et ce jour, elle est reprise.
class JournalEntryPage extends ConsumerStatefulWidget {
  const JournalEntryPage({
    super.key,
    required this.project,
    required this.day,
    this.entry,
    this.readOnly = false,
    this.today,
  });

  final Project? project;
  final DateTime day;
  final SiteJournalEntry? entry;
  final bool readOnly;
  final DateTime? today;

  @override
  ConsumerState<JournalEntryPage> createState() => _JournalEntryPageState();
}

class _JournalEntryPageState extends ConsumerState<JournalEntryPage> {
  late String? _projectId = widget.entry?.projectId ?? widget.project?.id;
  late DateTime _day = dateOnly(widget.entry?.day ?? widget.day);
  SiteJournalEntry? _entry;

  final _workDone = TextEditingController();
  final _deliveries = TextEditingController();
  final _issues = TextEditingController();
  final _visits = TextEditingController();
  final _workers = TextEditingController();
  JournalWeather? _weather;
  bool _stopped = false;
  List<String> _kept = [];
  final List<String> _removed = [];
  final List<_NewPhoto> _newPhotos = [];

  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;

  DateTime get _today => dateOnly(widget.today ?? DateTime.now());
  bool get _isSaved => (_entry?.id ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    for (final c in [_workDone, _deliveries, _issues, _visits, _workers]) {
      c.addListener(_markDirty);
    }
    final entry = widget.entry;
    if (entry != null) {
      _fill(entry);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    for (final c in [_workDone, _deliveries, _issues, _visits, _workers]) {
      c.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty && !_loading) {
      setState(() => _dirty = true);
    }
  }

  void _snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  /// Remplit le formulaire avec une page (ou le vide si [entry] est null).
  void _fill(SiteJournalEntry? entry) {
    final wasLoading = _loading;
    _loading = true;
    _entry = entry;
    _workDone.text = entry?.workDone ?? '';
    _deliveries.text = entry?.deliveries ?? '';
    _issues.text = entry?.issues ?? '';
    _visits.text = entry?.visits ?? '';
    final count = entry?.workersCount ?? 0;
    _workers.text = count > 0 ? '$count' : '';
    _weather = entry?.weather;
    _stopped = entry?.isStopped ?? false;
    _kept = [...?entry?.photoPaths];
    _removed.clear();
    _loading = wasLoading;
  }

  /// Cherche la page existante du chantier et du jour choisis.
  Future<void> _lookup() async {
    final projectId = _projectId;
    if (projectId == null) {
      return;
    }
    setState(() => _loading = true);
    try {
      final existing =
          await ref.read(journalRepositoryProvider).fetchEntry(projectId, _day);
      if (!mounted) {
        return;
      }
      if (existing != null) {
        setState(() => _fill(existing));
        if (_dirty) {
          _snack('Une page existe déjà pour ce jour : elle est affichée.');
        }
        _dirty = false;
      } else if (_isSaved) {
        setState(() => _fill(null));
      }
    } catch (error) {
      _snack('Lecture impossible : $error');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: _today,
    );
    if (picked != null && dateOnly(picked) != _day) {
      setState(() => _day = dateOnly(picked));
      await _lookup();
    }
  }

  Future<void> _pickPhotos({required bool camera}) async {
    final picker = ImagePicker();
    try {
      final files = <XFile>[];
      if (camera) {
        final shot = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1920,
          imageQuality: 80,
        );
        if (shot != null) {
          files.add(shot);
        }
      } else {
        files.addAll(
            await picker.pickMultiImage(maxWidth: 1920, imageQuality: 80));
      }
      if (files.isEmpty) {
        return;
      }
      final photos = [
        for (final f in files) _NewPhoto(f.name, await f.readAsBytes()),
      ];
      setState(() {
        _newPhotos.addAll(photos);
        _dirty = true;
      });
    } catch (error) {
      _snack('Photo impossible : $error');
    }
  }

  int get _workersCount => int.tryParse(_workers.text.trim()) ?? 0;

  void _setWorkers(int value) {
    _workers.text = value <= 0 ? '' : '$value';
  }

  Future<void> _save() async {
    final projectId = _projectId;
    if (projectId == null) {
      _snack('Choisissez le chantier.');
      return;
    }
    final profile = await ref.read(currentProfileProvider.future);
    if (profile == null) {
      _snack('Profil introuvable : reconnectez-vous.');
      return;
    }
    final base = _entry ??
        SiteJournalEntry(
          id: '',
          companyId: profile.companyId,
          projectId: projectId,
          day: _day,
          authorId: profile.id,
          authorName: profile.fullName,
        );
    var draft = base.copyWith(
      projectId: projectId,
      day: _day,
      weather: () => _weather,
      workersCount: _workersCount,
      isStopped: _stopped,
      workDone: _workDone.text,
      deliveries: _deliveries.text,
      issues: _issues.text,
      visits: _visits.text,
      photoPaths: _kept,
    );
    if (draft.isBlank && _newPhotos.isEmpty) {
      _snack('Rien à enregistrer : remplissez au moins une rubrique.');
      return;
    }

    setState(() => _saving = true);
    final repo = ref.read(journalRepositoryProvider);
    final uploaded = <String>[];
    try {
      for (final photo in _newPhotos) {
        final path = journalPhotoPath(
            projectId: projectId, day: _day, fileName: photo.name);
        await repo.uploadPhoto(
          path: path,
          bytes: photo.bytes,
          mimeType: journalPhotoMime(photo.name),
        );
        uploaded.add(path);
      }
      draft = draft.copyWith(photoPaths: [..._kept, ...uploaded]);
      await repo.save(draft);
      await repo.removePhotos(_removed);
      if (mounted) {
        _dirty = false;
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      await repo.removePhotos(uploaded);
      final duplicate = error is PostgrestException && error.code == '23505';
      _snack(duplicate
          ? 'Quelqu’un vient d’ouvrir la page de ce jour pour ce chantier. '
              'Revenez à la liste et complétez-la.'
          : 'Enregistrement impossible : $error');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _delete() async {
    final entry = _entry;
    if (entry == null || !_isSaved) {
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cette page ?'),
        content: Text('La page du ${formatDay(entry.day)} et ses photos seront '
            'supprimées définitivement.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: context.palette.danger,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) {
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(journalRepositoryProvider).delete(entry);
      if (mounted) {
        _dirty = false;
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      _snack('Suppression impossible : $error');
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Quitter sans enregistrer ?'),
        content: const Text('Ce que vous avez saisi sera perdu.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Rester'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      _dirty = false;
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final readOnly = widget.readOnly;
    final editable = !readOnly && !_saving && !_loading;
    final projects = ref.watch(projectsProvider).value ?? const <Project>[];
    final projectName = projects
            .where((p) => p.id == _projectId)
            .map((p) => p.name)
            .firstOrNull ??
        widget.project?.name ??
        'Chantier';
    final canMove = editable && !_isSaved;
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    return PopScope(
      canPop: !_dirty || readOnly,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmLeave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(readOnly
              ? 'Journal de chantier'
              : _isSaved
                  ? 'Compléter la page'
                  : 'Nouvelle page du journal'),
          actions: [
            if (!readOnly && _isSaved)
              IconButton(
                tooltip: 'Supprimer la page',
                onPressed: editable ? _delete : null,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        bottomNavigationBar: readOnly
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: editable ? _save : null,
                    icon: _saving
                        ? const PremiumButtonProgress()
                        : const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
                  ),
                ),
              ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                if (_loading) const LinearProgressIndicator(),
                _Block(
                  icon: Icons.apartment_outlined,
                  color: ModuleColors.projects,
                  title: 'Chantier et date',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (canMove && projects.length > 1)
                        SelectWithCreate<String>(
                          value: _projectId,
                          createLabel: 'Nouveau projet…',
                          onCreate: newProjectAction(context, ref),
                          decoration:
                              const InputDecoration(labelText: 'Chantier'),
                          items: [
                            for (final p in projects)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(p.name,
                                    overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (id) {
                            if (id != null && id != _projectId) {
                              setState(() => _projectId = id);
                              _lookup();
                            }
                          },
                        )
                      else
                        Text(
                          projectName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: colors.title,
                          ),
                        ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          alignment: Alignment.centerLeft,
                          minimumSize: const Size.fromHeight(46),
                        ),
                        onPressed: canMove ? _pickDay : null,
                        icon: const Icon(Icons.event_outlined),
                        label: Text(journalDayLabel(_day)),
                      ),
                      if (_entry != null && _entry!.authorName.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Page ouverte par ${_entry!.authorName}',
                            style: TextStyle(
                                color: colors.textSoft, fontSize: 12.5),
                          ),
                        ),
                    ],
                  ),
                ),
                _Block(
                  icon: Icons.wb_sunny_outlined,
                  color: colors.info,
                  title: 'Conditions du jour',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final w in JournalWeather.values)
                          ChoiceChip(
                            avatar: Icon(w.icon, size: 18),
                            label: Text(w.label),
                            selected: _weather == w,
                            onSelected: editable
                                ? (on) => setState(() {
                                      _weather = on ? w : null;
                                      _dirty = true;
                                    })
                                : null,
                          ),
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(
                          child: Text(
                            'Personnes présentes',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Une de moins',
                          onPressed: editable && _workersCount > 0
                              ? () => _setWorkers(_workersCount - 1)
                              : null,
                          icon: const Icon(Icons.remove),
                        ),
                        SizedBox(
                          width: 70,
                          child: TextField(
                            key: const ValueKey('journal-workers'),
                            controller: _workers,
                            enabled: editable,
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            decoration: const InputDecoration(
                              hintText: '0',
                              isDense: true,
                            ),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Une de plus',
                          onPressed: editable
                              ? () => _setWorkers(_workersCount + 1)
                              : null,
                          icon: const Icon(Icons.add),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _stopped,
                        onChanged: editable
                            ? (v) => setState(() {
                                  _stopped = v;
                                  _dirty = true;
                                })
                            : null,
                        title: const Text('Chantier arrêté ce jour'),
                        subtitle:
                            const Text('Intempérie, attente de matériaux… '
                                'Indiquez la raison plus bas.'),
                        secondary: Icon(Icons.block,
                            color: _stopped ? colors.danger : colors.textSoft),
                      ),
                    ],
                  ),
                ),
                _Block(
                  icon: Icons.edit_note,
                  color: ModuleColors.journal,
                  title: 'Ce qui s’est passé',
                  child: Column(children: [
                    _TextBlock(
                      fieldKey: const ValueKey('journal-work'),
                      controller: _workDone,
                      enabled: editable,
                      icon: Icons.construction,
                      color: ModuleColors.journal,
                      label: 'Travaux réalisés',
                      hint: 'Ex. : coulage dalle R+1, ferraillage des '
                          'poteaux, maçonnerie façade nord…',
                    ),
                    _TextBlock(
                      fieldKey: const ValueKey('journal-deliveries'),
                      controller: _deliveries,
                      enabled: editable,
                      icon: Icons.local_shipping_outlined,
                      color: ModuleColors.achats,
                      label: 'Livraisons reçues',
                      hint: 'Ex. : 20 t de ciment, 2 camions de sable…',
                    ),
                    _TextBlock(
                      fieldKey: const ValueKey('journal-issues'),
                      controller: _issues,
                      enabled: editable,
                      icon: Icons.warning_amber_rounded,
                      color: colors.danger,
                      label: _stopped
                          ? 'Raison de l’arrêt et problèmes'
                          : 'Problèmes et incidents',
                      hint: 'Ex. : retard de livraison, panne de la '
                          'bétonnière, accident…',
                    ),
                    _TextBlock(
                      fieldKey: const ValueKey('journal-visits'),
                      controller: _visits,
                      enabled: editable,
                      icon: Icons.groups_2_outlined,
                      color: colors.purple,
                      label: 'Visites',
                      hint: 'Ex. : client, architecte, bureau de contrôle…',
                    ),
                  ]),
                ),
                _Block(
                  icon: Icons.photo_camera_outlined,
                  color: ModuleColors.documents,
                  title: 'Photos',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_kept.isEmpty && _newPhotos.isEmpty)
                        Text(
                          readOnly
                              ? 'Aucune photo.'
                              : 'Ajoutez des photos de l’avancement, des '
                                  'livraisons ou des problèmes.',
                          style: TextStyle(color: colors.textSoft),
                        )
                      else
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (var i = 0; i < _kept.length; i++)
                            _RemovableThumb(
                              onRemove: editable
                                  ? () => setState(() {
                                        _removed.add(_kept.removeAt(i));
                                        _dirty = true;
                                      })
                                  : null,
                              child: JournalPhotoThumb(
                                path: _kept[i],
                                size: 96,
                                onTap: () =>
                                    showJournalPhotos(context, _kept, i),
                              ),
                            ),
                          for (var i = 0; i < _newPhotos.length; i++)
                            _RemovableThumb(
                              onRemove: editable
                                  ? () => setState(() => _newPhotos.removeAt(i))
                                  : null,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  _newPhotos[i].bytes,
                                  width: 96,
                                  height: 96,
                                  fit: BoxFit.cover,
                                  cacheWidth: 288,
                                ),
                              ),
                            ),
                        ]),
                      if (!readOnly) ...[
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (isMobile)
                            FilledButton.tonalIcon(
                              onPressed: editable
                                  ? () => _pickPhotos(camera: true)
                                  : null,
                              icon: const Icon(Icons.photo_camera),
                              label: const Text('Prendre une photo'),
                            ),
                          OutlinedButton.icon(
                            onPressed: editable
                                ? () => _pickPhotos(camera: false)
                                : null,
                            icon:
                                const Icon(Icons.add_photo_alternate_outlined),
                            label: Text(isMobile
                                ? 'Depuis la galerie'
                                : 'Ajouter des photos'),
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte d'une partie du formulaire, avec son titre et sa couleur.
class _Block extends StatelessWidget {
  const _Block({
    required this.icon,
    required this.color,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final Color color;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PremiumSurfaceCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: colors.title,
                ),
              ),
            ]),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _TextBlock extends StatelessWidget {
  const _TextBlock({
    required this.fieldKey,
    required this.controller,
    required this.enabled,
    required this.icon,
    required this.color,
    required this.label,
    required this.hint,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final bool enabled;
  final IconData icon;
  final Color color;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: fieldKey,
        controller: controller,
        enabled: enabled,
        minLines: 2,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: true,
          prefixIcon: Icon(icon, color: color),
        ),
      ),
    );
  }
}

class _RemovableThumb extends StatelessWidget {
  const _RemovableThumb({required this.child, this.onRemove});

  final Widget child;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      child,
      if (onRemove != null)
        Positioned(
          top: -6,
          right: -6,
          child: Material(
            color: context.palette.danger,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
        ),
    ]);
  }
}
