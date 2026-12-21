import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/role_permissions.dart';
import '../../core/services/device_token_service.dart';
import '../../features/settings/presentation/providers/role_permissions_providers.dart';
import 'module_access.dart';

import '../../app/theme/app_palette_colors.dart';
import '../../app/theme/module_colors.dart';
import '../../core/services/live_refresh.dart';
import '../../core/services/supabase_service.dart';
import '../../core/providers/module_refresh_provider.dart';
import '../../core/providers/navigation_history.dart';
import '../../features/chat/presentation/providers/chat_providers.dart';
import 'premium_ui.dart';
import 'signature_icon.dart';
import '../../features/checklist/services/checklist_reminders.dart';

/// Clé stable du contenu de la coque : quand la largeur change (rotation
/// portrait/paysage), la coque passe du tiroir à la barre latérale, mais
/// l'écran affiché est déplacé tel quel au lieu d'être recréé. Le projet,
/// la conversation, les saisies en cours et le défilement sont conservés.
final GlobalKey _shellContentKey = GlobalKey(debugLabel: 'shellContent');

class MainShellPage extends StatelessWidget {
  const MainShellPage({super.key, required this.child});

  final Widget child;

  /// Menu regroupé par thèmes (titre de section, entrées).
  static const sections = <(String, List<(String, IconData, String)>)>[
    (
      'Pilotage',
      [
        ('/dashboard', Icons.space_dashboard_outlined, 'Tableau de bord'),
        ('/projects', Icons.apartment_outlined, 'Projets'),
        ('/budget', Icons.account_balance_wallet_outlined, 'Budget'),
        ('/encaissements', Icons.point_of_sale_outlined, 'Encaissements'),
        ('/checklist', Icons.checklist_rtl_outlined, 'Check-list'),
      ]
    ),
    (
      'Études & chiffrage',
      [
        ('/metrage', Icons.straighten_outlined, 'Métré & Devis'),
        ('/technique', Icons.engineering_outlined, 'Technique'),
      ]
    ),
    (
      'Chantier',
      [
        ('/planning', Icons.calendar_month_outlined, 'Planning'),
        ('/journal', Icons.menu_book_outlined, 'Journal'),
        ('/achats', Icons.shopping_cart_outlined, 'Achats'),
        ('/documents', Icons.folder_outlined, 'Documents'),
        ('/paye', Icons.payments_outlined, 'Paye'),
      ]
    ),
    (
      'Échanges',
      [
        ('/chat', Icons.chat_bubble_outline, 'Chat'),
        ('/reports', Icons.picture_as_pdf_outlined, 'Rapports'),
      ]
    ),
    (
      '',
      [
        ('/settings', Icons.settings_outlined, 'Paramètres'),
      ]
    ),
  ];

  static final items = [for (final s in sections) ...s.$2];

  /// Anciennes adresses regroupées dans un module fusionné.
  static const _aliases = {
    '/quantitatif': '/metrage',
    '/devis': '/metrage',
    '/factures': '/metrage',
    '/situations': '/metrage',
  };

  int _currentIndex(String location) {
    var path = location;
    for (final alias in _aliases.entries) {
      if (path.startsWith(alias.key)) {
        path = alias.value;
      }
    }
    final index = items.indexWhere((item) => path.startsWith(item.$1));
    return index >= 0 ? index : 0;
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Se déconnecter'),
        content: const Text('Tu vas être déconnecté de ton compte.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: PremiumButtonStyles.destructive(context),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    await DeviceTokenService.unregisterCurrentToken();
    await SupabaseService.client.auth.signOut();

    if (!context.mounted) {
      return;
    }

    context.go('/login');
  }

  static const _compactBreakpoint = 760.0;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    final colors = context.palette;
    final selectedIndex = _currentIndex(location);

    // Bouton retour d'Android : revient au module précédent au lieu de
    // quitter l'application (les écrans ouverts par-dessus se ferment
    // d'abord normalement).
    return Consumer(
      builder: (context, ref, child) {
        // Rappels de la check-list reprogrammés sur ce téléphone.
        ref.watch(checklistRemindersSyncProvider);
        // Accusés « reçu » des messages du chat arrivés sur ce téléphone.
        ref.watch(chatDeliverySyncProvider);
        final canGoBack = ref.watch(navigationHistoryProvider).length >= 2 ||
            !location.startsWith('/dashboard');
        return PopScope(
          canPop: !canGoBack,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              ref
                  .read(navigationHistoryProvider.notifier)
                  .back(GoRouter.of(context));
            }
          },
          child: child!,
        );
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < _compactBreakpoint;
          final content = KeyedSubtree(
            key: _shellContentKey,
            child: LiveRefreshScope(
              child: PremiumWatermarkBackground(
                child: ModuleAccessGate(location: location, child: child),
              ),
            ),
          );

          if (isCompact) {
            return Scaffold(
              drawer: Drawer(
                width: 248,
                backgroundColor: colors.header,
                child: SafeArea(
                  child: _NavRailContent(
                    colors: colors,
                    selectedIndex: selectedIndex,
                    onSelect: (path) {
                      Navigator.of(context).pop();
                      context.go(path);
                    },
                    onLogout: () => _confirmLogout(context),
                  ),
                ),
              ),
              body: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Builder(
                      builder: (context) => Container(
                        // Fondue avec la barre de titre du module, juste
                        // dessous : un seul bloc bleu nuit.
                        color: colors.header,
                        padding: const EdgeInsets.fromLTRB(4, 0, 12, 0),
                        child: Row(
                          children: [
                            Consumer(
                              builder: (context, ref, _) {
                                final unread =
                                    ref.watch(chatUnreadTotalProvider);
                                return IconButton(
                                  icon: Badge(
                                    isLabelVisible: unread > 0,
                                    backgroundColor: const Color(0xFFE53935),
                                    label:
                                        Text(unread > 99 ? '99+' : '$unread'),
                                    child: Icon(Icons.menu,
                                        color: colors.onHeader),
                                  ),
                                  tooltip: unread > 0
                                      ? 'Menu ($unread message(s) non lu(s))'
                                      : 'Menu',
                                  onPressed: () =>
                                      Scaffold.of(context).openDrawer(),
                                );
                              },
                            ),
                            SignatureIcon(
                              items[selectedIndex].$2,
                              size: 24,
                              color: ModuleColors.forRoute(
                                  items[selectedIndex].$1),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                items[selectedIndex].$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      colors.onHeader.withValues(alpha: 0.75),
                                ),
                              ),
                            ),
                            Text(
                              'MDI Build',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: colors.yellow,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(child: content),
                  ],
                ),
              ),
            );
          }

          return Scaffold(
            body: Row(
              children: [
                Container(
                  width: constraints.maxWidth < 1000 ? 220 : 244,
                  color: colors.header,
                  // Protège la barre des encoches / barres système en paysage.
                  child: SafeArea(
                    right: false,
                    child: _NavRailContent(
                      colors: colors,
                      selectedIndex: selectedIndex,
                      onSelect: context.go,
                      onLogout: () => _confirmLogout(context),
                    ),
                  ),
                ),
                Container(width: 3, color: colors.yellow),
                Expanded(
                  child: SafeArea(
                    left: false,
                    top: false,
                    bottom: false,
                    child: content,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

bool _isVisible(WidgetRef ref, String route) {
  final module = moduleKeyForLocation(route);
  return module == null ||
      ref.watch(moduleLevelProvider(module)) != PermissionLevel.none;
}

class _NavRailContent extends ConsumerWidget {
  const _NavRailContent({
    required this.colors,
    required this.selectedIndex,
    required this.onSelect,
    required this.onLogout,
  });

  final AppPaletteColors colors;
  final int selectedIndex;
  final ValueChanged<String> onSelect;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Modules ouverts au rôle de l'utilisateur.
    final visibleSections = [
      for (final section in MainShellPage.sections)
        (
          section.$1,
          [
            for (final item in section.$2)
              if (_isVisible(ref, item.$1))
                item
              // « Métré & Devis » sans le métré : ouvre directement les devis.
              else if (item.$1 == '/metrage' && _isVisible(ref, '/devis'))
                ('/devis', item.$2, item.$3),
          ],
        ),
    ].where((section) => section.$2.isNotEmpty);

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BrandHeader(colors: colors),
                for (final section in visibleSections) ...[
                  if (section.$1.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 16, 4),
                      child: Text(
                        section.$1.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w900,
                          color: colors.yellow.withValues(alpha: 0.9),
                        ),
                      ),
                    )
                  else
                    Divider(
                      height: 20,
                      indent: 16,
                      endIndent: 16,
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  for (final item in section.$2)
                    Consumer(
                      builder: (context, ref, _) => _RailItem(
                        icon: item.$2,
                        color: ModuleColors.forRoute(item.$1),
                        label: item.$3,
                        selected:
                            MainShellPage.items.indexOf(item) == selectedIndex,
                        // Pastille rouge : messages non lus du chat.
                        badge: switch (item.$1) {
                          '/chat' => ref.watch(chatUnreadTotalProvider),
                          // Tâches non faites qui me sont destinées.
                          '/checklist' =>
                            ref.watch(checklistRemindersSyncProvider).value ??
                                0,
                          _ => 0,
                        },
                        onTap: () => onSelect(item.$1),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: 'Actualiser',
                  child: OutlinedButton(
                    onPressed: () => ref
                        .read(moduleRefreshRevisionProvider.notifier)
                        .refresh(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      iconColor: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.7),
                          width: 1.6),
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: const Icon(Icons.refresh, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Tooltip(
                  message: 'Déconnexion',
                  child: OutlinedButton(
                    onPressed: onLogout,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFF8A80),
                      iconColor: const Color(0xFFFF8A80),
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      side: const BorderSide(
                          color: Color(0xFFFF8A80), width: 1.6),
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: const Icon(Icons.logout, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.colors});

  final AppPaletteColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.asset(
            'assets/images/logo.png',
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                Icon(Icons.apartment, color: colors.yellow, size: 32),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MDI Build',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: colors.onHeader,
                ),
              ),
              Text(
                'Gestion de chantier',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.yellow,
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Entrée de menu : icône dans la couleur du module + libellé. L'entrée
/// active est repérée par un fond éclairci, un trait or à gauche et un
/// libellé en gras.
class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final Color color;
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected
              ? Colors.white.withValues(alpha: 0.13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            hoverColor: Colors.white.withValues(alpha: 0.07),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 4,
                    height: selected ? 28 : 0,
                    decoration: BoxDecoration(
                      color: colors.yellow,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SignatureIcon(icon,
                      size: 30, highlighted: selected, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.82),
                      ),
                    ),
                  ),
                  if (badge > 0) ...[
                    const SizedBox(width: 6),
                    UnreadBubble(count: badge),
                  ],
                  const SizedBox(width: 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
