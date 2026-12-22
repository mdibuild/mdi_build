import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_palette_colors.dart';
import '../../app/theme/app_spacing.dart';
import '../../core/providers/module_refresh_provider.dart';
import '../../core/providers/navigation_history.dart';
import '../../core/services/device_token_service.dart';
import '../../core/services/live_refresh.dart';
import '../../core/services/supabase_service.dart';
import '../../features/chat/presentation/providers/chat_providers.dart';
import '../../features/checklist/services/checklist_reminders.dart';
import '../../features/projects/presentation/providers/current_profile_provider.dart';
import 'app_navigation.dart';
import 'module_access.dart';
import 'premium_ui.dart';

/// Clé stable du contenu de la coque : quand la largeur change (rotation
/// portrait/paysage), la coque passe de la barre du bas à la barre latérale,
/// mais l'écran affiché est déplacé tel quel au lieu d'être recréé. Le
/// projet, la conversation, les saisies en cours et le défilement sont
/// conservés.
final GlobalKey _shellContentKey = GlobalKey(debugLabel: 'shellContent');

/// Coque de l'application :
/// - ordinateur : barre latérale bleu pétrole (complète en grand écran,
///   réduite aux icônes sur écran moyen) ;
/// - téléphone : barre de navigation en bas, avec « Plus » pour le reste.
class MainShellPage extends StatelessWidget {
  const MainShellPage({super.key, required this.child});

  final Widget child;

  /// Menu regroupé par thèmes (voir [AppNavigation]).
  static const sections = AppNavigation.sections;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();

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
          final width = constraints.maxWidth;
          final content = KeyedSubtree(
            key: _shellContentKey,
            child: LiveRefreshScope(
              child: PremiumWatermarkBackground(
                child: ModuleAccessGate(location: location, child: child),
              ),
            ),
          );

          if (width < AppBreakpoints.compact) {
            return Scaffold(
              body: content,
              bottomNavigationBar: _PhoneNavigationBar(location: location),
            );
          }

          final expanded = width >= AppBreakpoints.wide;
          return Scaffold(
            body: Row(
              children: [
                _Sidebar(location: location, expanded: expanded),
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

/// Confirme puis déconnecte l'utilisateur.
Future<void> confirmLogout(BuildContext context) async {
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

/// Pastille d'une entrée du menu : messages non lus (chat), tâches à faire
/// qui me sont destinées (suivi de chantier → check-list).
int _badgeFor(WidgetRef ref, AppNavItem item) => switch (item.id) {
      'chat' => ref.watch(chatUnreadTotalProvider),
      'chantier' => ref.watch(checklistRemindersSyncProvider).value ?? 0,
      _ => 0,
    };

// ---------------------------------------------------------------------------
// Barre latérale (ordinateur, tablette, téléphone en paysage)
// ---------------------------------------------------------------------------

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.location, required this.expanded});

  final String location;
  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final selected = AppNavigation.itemFor(location);

    Widget entry(AppNavItem item) {
      final route = entryRoute(ref, item);
      if (route == null) {
        return const SizedBox.shrink();
      }
      return _SidebarItem(
        item: item,
        expanded: expanded,
        selected: item == selected,
        badge: _badgeFor(ref, item),
        onTap: () => context.go(route),
      );
    }

    final sections = [
      for (final section in AppNavigation.sections)
        (
          section.label,
          [
            for (final item in section.items)
              if (entryRoute(ref, item) != null) item,
          ],
        ),
    ].where((section) => section.$2.isNotEmpty).toList();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: expanded ? 256 : 76,
      decoration: BoxDecoration(
        color: colors.header,
        border: Border(
          right: BorderSide(
            color: colors.isDark
                ? colors.border
                : Colors.black.withValues(alpha: 0.12),
          ),
        ),
      ),
      // Protège la barre des encoches / barres système en paysage.
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BrandHeader(expanded: expanded),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    expanded ? 12 : 10, 4, expanded ? 12 : 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final section in sections) ...[
                      if (section.$1.isNotEmpty)
                        expanded
                            ? Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(12, 18, 12, 6),
                                child: Text(
                                  section.$1.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 1.1,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        Colors.white.withValues(alpha: 0.42),
                                  ),
                                ),
                              )
                            : Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Divider(
                                  height: 1,
                                  indent: 14,
                                  endIndent: 14,
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                              ),
                      for (final item in section.$2) entry(item),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 10),
              child: entry(AppNavigation.settings),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Divider(
                  height: 1, color: Colors.white.withValues(alpha: 0.10)),
            ),
            _UserFooter(expanded: expanded),
          ],
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.asset(
        'assets/images/logo.png',
        width: 38,
        height: 38,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.apartment, color: colors.yellow, size: 30),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(expanded ? 20 : 19, 18, 16, 10),
      child: expanded
          ? Row(children: [
              logo,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MDI Build',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Études & réalisation',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: colors.yellow.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ])
          : Align(alignment: Alignment.centerLeft, child: logo),
    );
  }
}

/// Entrée du menu latéral. L'entrée active : fond éclairci, trait or à
/// gauche, pictogramme plein et libellé en blanc.
class _SidebarItem extends StatefulWidget {
  const _SidebarItem({
    required this.item,
    required this.expanded,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final AppNavItem item;
  final bool expanded;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final selected = widget.selected;
    final item = widget.item;
    final foreground =
        selected ? Colors.white : Colors.white.withValues(alpha: 0.74);
    final background = selected
        ? Colors.white.withValues(alpha: 0.11)
        : _hovered
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.transparent;

    final icon = Icon(
      selected ? item.selectedIcon : item.icon,
      size: 21,
      color: selected ? colors.yellow : foreground,
    );

    final body = SizedBox(
      height: 42,
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          Positioned(
            left: 0,
            top: 10,
            bottom: 10,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 3,
              decoration: BoxDecoration(
                color: selected ? colors.yellow : Colors.transparent,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          if (widget.expanded)
            Padding(
              padding: const EdgeInsets.only(left: 14, right: 10),
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: foreground,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                  if (widget.badge > 0) UnreadBubble(count: widget.badge),
                ],
              ),
            )
          else
            Center(
              child: Badge(
                isLabelVisible: widget.badge > 0,
                label: Text(widget.badge > 99 ? '99+' : '${widget.badge}'),
                offset: const Offset(10, -8),
                child: icon,
              ),
            ),
        ],
      ),
    );

    final tile = Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Semantics(
        selected: selected,
        button: true,
        label: widget.expanded ? null : item.label,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(9),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (value) => setState(() => _hovered = value),
            hoverColor: Colors.transparent,
            splashColor: Colors.white.withValues(alpha: 0.08),
            highlightColor: Colors.white.withValues(alpha: 0.04),
            child: body,
          ),
        ),
      ),
    );

    return widget.expanded
        ? tile
        : Tooltip(
            message: item.label,
            preferBelow: false,
            verticalOffset: 0,
            margin: const EdgeInsets.only(left: 76),
            child: tile,
          );
  }
}

/// Pied du menu : utilisateur connecté, actualiser, se déconnecter.
class _UserFooter extends ConsumerWidget {
  const _UserFooter({required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final profile = ref.watch(currentProfileProvider).value;
    final name = (profile?.fullName.trim().isNotEmpty ?? false)
        ? profile!.fullName.trim()
        : 'Mon compte';
    final role = profile?.role.label ?? 'MDI Build';

    final iconStyle = IconButton.styleFrom(
      foregroundColor: Colors.white.withValues(alpha: 0.78),
      hoverColor: Colors.white.withValues(alpha: 0.08),
      minimumSize: const Size(36, 36),
      maximumSize: const Size(36, 36),
      padding: EdgeInsets.zero,
    );
    final refresh = IconButton(
      tooltip: 'Actualiser',
      style: iconStyle,
      iconSize: 19,
      onPressed: () =>
          ref.read(moduleRefreshRevisionProvider.notifier).refresh(),
      icon: const Icon(Icons.refresh_rounded),
    );
    final logout = IconButton(
      tooltip: 'Déconnexion',
      style: iconStyle.copyWith(
        foregroundColor: const WidgetStatePropertyAll(Color(0xFFFFA39A)),
      ),
      iconSize: 19,
      onPressed: () => confirmLogout(context),
      icon: const Icon(Icons.logout_rounded),
    );
    final avatar = _Avatar(name: name, color: colors.yellow, size: 34);

    if (!expanded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
        child: Column(children: [
          Tooltip(message: '$name · $role', child: avatar),
          const SizedBox(height: 6),
          refresh,
          logout,
        ]),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                Text(
                  role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          refresh,
          logout,
        ],
      ),
    );
  }
}

/// Pastille ronde aux initiales de l'utilisateur.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.color, this.size = 34});

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words =
        name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final initials = words.isEmpty
        ? '?'
        : words.length == 1
            ? words.first.substring(0, 1).toUpperCase()
            : (words.first[0] + words[1][0]).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        initials,
        style: TextStyle(
          fontSize: size * 0.38,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF0A1F2C),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Téléphone : barre de navigation en bas
// ---------------------------------------------------------------------------

class _PhoneNavigationBar extends ConsumerWidget {
  const _PhoneNavigationBar({required this.location});

  final String location;

  /// Nombre d'entrées directes (la dernière place est pour « Plus »).
  static const _direct = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final open = [
      for (final item in AppNavigation.all)
        if (item != AppNavigation.settings && entryRoute(ref, item) != null)
          item,
    ];
    final direct = open.take(_direct).toList();
    final more = open.skip(_direct).toList();
    final current = AppNavigation.itemFor(location);
    final index = direct.indexOf(current);
    final moreBadge =
        more.fold<int>(0, (sum, item) => sum + _badgeFor(ref, item));

    Widget badged(Widget icon, int count) => Badge(
          isLabelVisible: count > 0,
          label: Text(count > 99 ? '99+' : '$count'),
          child: icon,
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: NavigationBar(
        selectedIndex: index >= 0 ? index : direct.length,
        onDestinationSelected: (i) {
          if (i < direct.length) {
            final route = entryRoute(ref, direct[i]);
            if (route != null) {
              context.go(route);
            }
          } else {
            _showMoreSheet(context, more, current);
          }
        },
        destinations: [
          for (final item in direct)
            NavigationDestination(
              icon: badged(Icon(item.icon), _badgeFor(ref, item)),
              selectedIcon:
                  badged(Icon(item.selectedIcon), _badgeFor(ref, item)),
              label: item.shortLabel ?? item.label,
              tooltip: item.label,
            ),
          NavigationDestination(
            icon: badged(const Icon(Icons.apps_rounded), moreBadge),
            label: 'Plus',
            tooltip: 'Autres modules et compte',
          ),
        ],
      ),
    );
  }
}

/// Feuille « Plus » du téléphone : autres modules, paramètres, compte.
void _showMoreSheet(
    BuildContext context, List<AppNavItem> items, AppNavItem current) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => Consumer(
      builder: (sheetContext, ref, _) {
        final colors = sheetContext.palette;
        final theme = Theme.of(sheetContext);
        final profile = ref.watch(currentProfileProvider).value;
        final settingsRoute = entryRoute(ref, AppNavigation.settings);

        void open(String? route) {
          Navigator.of(sheetContext).pop();
          if (route != null) {
            context.go(route);
          }
        }

        Widget tile(AppNavItem item) {
          final badge = _badgeFor(ref, item);
          final selected = item == current;
          return Material(
            color: selected ? colors.petrolSoft : colors.surfaceAlt,
            borderRadius: BorderRadius.circular(AppRadius.tile),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.tile),
              onTap: () => open(entryRoute(ref, item)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: colors.tint(item.color, 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(item.icon,
                            size: 20, color: colors.readable(item.color)),
                      ),
                      const Spacer(),
                      UnreadBubble(count: badge),
                    ]),
                    const SizedBox(height: 10),
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (items.isNotEmpty) ...[
                  Text('Modules', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.9,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [for (final item in items) tile(item)],
                  ),
                  const SizedBox(height: 18),
                ],
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.border),
                    borderRadius: BorderRadius.circular(AppRadius.tile),
                  ),
                  child: Column(children: [
                    if (profile != null)
                      ListTile(
                        leading: _Avatar(
                            name: profile.fullName.isEmpty
                                ? '?'
                                : profile.fullName,
                            color: colors.yellow),
                        title: Text(profile.fullName.isEmpty
                            ? 'Mon compte'
                            : profile.fullName),
                        subtitle: Text(profile.role.label),
                      ),
                    if (profile != null) const Divider(height: 1),
                    if (settingsRoute != null)
                      ListTile(
                        leading: const Icon(Icons.settings_outlined),
                        title: const Text('Paramètres'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open(settingsRoute),
                      ),
                    ListTile(
                      leading: const Icon(Icons.refresh_rounded),
                      title: const Text('Actualiser les données'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        ref
                            .read(moduleRefreshRevisionProvider.notifier)
                            .refresh();
                      },
                    ),
                    ListTile(
                      leading: Icon(Icons.logout_rounded, color: colors.danger),
                      title: Text('Se déconnecter',
                          style: TextStyle(color: colors.danger)),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        confirmLogout(context);
                      },
                    ),
                  ]),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
