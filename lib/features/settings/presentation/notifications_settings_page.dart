import 'package:flutter/material.dart';
import 'package:mdi_build/shared/presentation/project_module_scaffold.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/battery_exemption_service.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import 'providers/settings_providers.dart';

const _modules = [
  (
    'planning',
    'Alertes planning',
    'Tâches en retard, à échéance aujourd\'hui ou proche.'
  ),
  ('chat', 'Alertes chat', 'Nouveau message dans le chat d\'un projet.'),
  ('achats', 'Alertes achats', 'Changement de statut d\'un achat.'),
];

class NotificationsSettingsPage extends ConsumerStatefulWidget {
  const NotificationsSettingsPage({super.key});

  @override
  ConsumerState<NotificationsSettingsPage> createState() =>
      _NotificationsSettingsPageState();
}

class _NotificationsSettingsPageState
    extends ConsumerState<NotificationsSettingsPage> {
  Future<void> _setPreference(
    String profileId,
    String module,
    bool enabled,
  ) async {
    try {
      await ref.read(notificationPreferencesRepositoryProvider).setPreference(
            profileId: profileId,
            module: module,
            enabled: enabled,
          );
      ref.invalidate(notificationPreferencesProvider(profileId));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur préférence : $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);

    return ProjectModuleScaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: profileAsync.when(
        data: (profile) {
          if (profile == null) {
            return const Center(child: Text('Profil introuvable.'));
          }

          final prefsAsync =
              ref.watch(notificationPreferencesProvider(profile.id));

          return prefsAsync.when(
            data: (prefs) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (BatteryExemptionService.supported)
                    const _BatteryExemptionCard(),
                  const PremiumSectionHeader(
                    title: 'Notifications',
                    subtitle:
                        'Une case par module — décoche ce que tu ne veux pas recevoir.',
                  ),
                  const SizedBox(height: 16),
                  for (final module in _modules) ...[
                    PremiumSurfaceCard(
                      padding: EdgeInsets.zero,
                      child: SwitchListTile(
                        title: Text(module.$2),
                        subtitle: Text(module.$3),
                        value: prefs[module.$1] ?? true,
                        onChanged: (value) =>
                            _setPreference(profile.id, module.$1, value),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Erreur préférences : $error')),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Erreur profil : $error')),
      ),
    );
  }
}

/// Rappelle d'autoriser l'arrière-plan tant que le téléphone peut retarder
/// les notifications pour économiser la batterie.
class _BatteryExemptionCard extends StatefulWidget {
  const _BatteryExemptionCard();

  @override
  State<_BatteryExemptionCard> createState() => _BatteryExemptionCardState();
}

class _BatteryExemptionCardState extends State<_BatteryExemptionCard>
    with WidgetsBindingObserver {
  bool _exempt = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _check();
    }
  }

  Future<void> _check() async {
    final exempt = await BatteryExemptionService.isExempt();
    if (mounted) {
      setState(() => _exempt = exempt);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_exempt) {
      return const SizedBox.shrink();
    }
    return const Card(
      margin: EdgeInsets.only(bottom: 16),
      child: ListTile(
        leading: Icon(Icons.battery_alert_outlined),
        title: Text('Notifications parfois en retard ?'),
        subtitle:
            Text('Le téléphone économise la batterie et peut les retarder.'),
        trailing: TextButton(
          onPressed: BatteryExemptionService.request,
          child: Text('Autoriser'),
        ),
      ),
    );
  }
}
