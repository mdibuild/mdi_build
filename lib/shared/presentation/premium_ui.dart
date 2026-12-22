import 'package:flutter/material.dart';

import '../../app/theme/app_palette_colors.dart';
import '../../app/theme/app_spacing.dart';
import 'signature_icon.dart';

/// Ombre très légère des cartes (mode clair) : la carte se détache du fond
/// sans effet de relief appuyé.
List<BoxShadow> premiumCardShadow(AppPaletteColors colors,
        {bool raised = false}) =>
    colors.isDark
        ? const []
        : [
            BoxShadow(
              color: const Color(0xFF0C1A26)
                  .withValues(alpha: raised ? 0.08 : 0.04),
              blurRadius: raised ? 18 : 3,
              offset: Offset(0, raised ? 6 : 1),
            ),
          ];

/// Carte de contenu : fond blanc, fin liseré, arrondi régulier. Cliquable
/// si [onTap] est fourni (survol souligné, curseur main, clavier).
class PremiumSurfaceCard extends StatefulWidget {
  const PremiumSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  State<PremiumSurfaceCard> createState() => _PremiumSurfaceCardState();
}

class _PremiumSurfaceCardState extends State<PremiumSurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final radius = BorderRadius.circular(AppRadius.card);
    final hovered = _hovered && widget.onTap != null;

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      margin: widget.margin,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: radius,
        border: Border.all(
          color: hovered ? colors.borderStrong : colors.border,
        ),
        boxShadow: premiumCardShadow(colors, raised: hovered),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: widget.onTap == null
            ? Padding(padding: widget.padding, child: widget.child)
            : InkWell(
                onTap: widget.onTap,
                onHover: (value) => setState(() => _hovered = value),
                hoverColor: Colors.transparent,
                child: Padding(padding: widget.padding, child: widget.child),
              ),
      ),
    );

    return content;
  }
}

/// Couleur du texte posé sur le bandeau d'en-tête bleu pétrole.
Color heroForeground(BuildContext context) => context.palette.onHeader;

/// Bandeau de synthèse d'un écran (devis, facture, liste…) : fond bleu
/// pétrole de la marque, quadrillage de plan très discret, titre, sous-titre
/// et actions. Sobre et compact.
class PremiumHeroHeader extends StatelessWidget {
  const PremiumHeroHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final foreground = heroForeground(context);
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;

        final texts = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 3,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: colors.yellow,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: foreground,
                fontSize: compact ? 19 : 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                subtitle,
                maxLines: compact ? 3 : 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: foreground.withValues(alpha: 0.78),
                ),
              ),
            ],
          ],
        );

        final content = Padding(
          padding: EdgeInsets.fromLTRB(
              compact ? 18 : 24, compact ? 18 : 20, compact ? 18 : 24, 20),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    texts,
                    if (trailing != null) ...[
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _HeroActionsTheme(child: trailing!),
                      ),
                    ],
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: texts),
                    if (trailing != null) ...[
                      const SizedBox(width: 20),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: _HeroActionsTheme(child: trailing!),
                        ),
                      ),
                    ],
                  ],
                ),
        );

        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [colors.header, colors.headerAlt],
            ),
          ),
          child: Stack(
            children: [
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: BlueprintGridPainter()),
                ),
              ),
              content,
            ],
          ),
        );
      },
    );
  }
}

/// Quadrillage de plan très discret (rappel du logo), plus visible vers la
/// droite, pour les bandeaux bleu pétrole.
class BlueprintGridPainter extends CustomPainter {
  const BlueprintGridPainter({this.step = 28, this.opacity = 0.07});

  final double step;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: opacity),
        ],
        stops: const [0.35, 1],
      ).createShader(rect);
    for (var x = size.width; x > 0; x -= step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(BlueprintGridPainter oldDelegate) =>
      oldDelegate.step != step || oldDelegate.opacity != opacity;
}

/// Adapte les boutons posés sur le fond bleu pétrole de l'en-tête : action
/// principale en or de la marque, action secondaire en contour blanc.
class _HeroActionsTheme extends StatelessWidget {
  const _HeroActionsTheme({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.palette;
    const onHighlight = Color(0xFF0A1F2C);

    Color? disabledOr(Set<WidgetState> states, Color color) =>
        states.contains(WidgetState.disabled)
            ? Colors.white.withValues(alpha: 0.6)
            : color;

    final primary =
        (theme.elevatedButtonTheme.style ?? const ButtonStyle()).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Colors.white.withValues(alpha: 0.18)
            : colors.yellow,
      ),
      foregroundColor:
          WidgetStateProperty.resolveWith((s) => disabledOr(s, onHighlight)),
      iconColor:
          WidgetStateProperty.resolveWith((s) => disabledOr(s, onHighlight)),
      overlayColor: WidgetStatePropertyAll(
        onHighlight.withValues(alpha: 0.08),
      ),
      side: const WidgetStatePropertyAll(BorderSide.none),
    );

    final secondary =
        (theme.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.hovered)
              ? Colors.white.withValues(alpha: 0.10)
              : Colors.white.withValues(alpha: 0.04)),
      foregroundColor:
          WidgetStateProperty.resolveWith((s) => disabledOr(s, Colors.white)),
      iconColor:
          WidgetStateProperty.resolveWith((s) => disabledOr(s, Colors.white)),
      side: WidgetStatePropertyAll(
        BorderSide(color: Colors.white.withValues(alpha: 0.45)),
      ),
      overlayColor: WidgetStatePropertyAll(
        Colors.white.withValues(alpha: 0.10),
      ),
    );

    return Theme(
      data: theme.copyWith(
        elevatedButtonTheme: ElevatedButtonThemeData(style: primary),
        filledButtonTheme: FilledButtonThemeData(style: primary),
        outlinedButtonTheme: OutlinedButtonThemeData(style: secondary),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(foregroundColor: Colors.white),
        ),
        textTheme: theme.textTheme.apply(
          bodyColor: Colors.white,
          displayColor: Colors.white,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: child,
      ),
    );
  }
}

/// Styles de boutons partagés hors thème.
class PremiumButtonStyles {
  PremiumButtonStyles._();

  /// Action destructive (supprimer, déconnecter…) : fond rouge, texte blanc.
  static ButtonStyle destructive(BuildContext context) {
    final colors = context.palette;
    return FilledButton.styleFrom(
      backgroundColor: colors.danger,
      foregroundColor: Colors.white,
      iconColor: Colors.white,
      disabledBackgroundColor: colors.border,
      disabledForegroundColor: colors.textSoft,
    );
  }
}

/// Petit indicateur de chargement à placer dans un bouton pendant une action.
class PremiumButtonProgress extends StatelessWidget {
  const PremiumButtonProgress({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: 2.2,
        color: IconTheme.of(context).color ??
            DefaultTextStyle.of(context).style.color,
      ),
    );
  }
}

/// Mise en page « en-tête + liste » qui reste utilisable quelle que soit la
/// hauteur disponible (portrait, paysage, clavier ouvert) :
/// - s'il y a la place, l'en-tête s'affiche entièrement au-dessus de la liste ;
/// - sinon il est limité à une part de la hauteur et devient défilable,
///   la liste conservant toujours l'espace restant.
/// Évite les débordements des écrans `Column(en-tête…, Expanded(liste))`.
class AdaptiveHeaderLayout extends StatelessWidget {
  const AdaptiveHeaderLayout({
    super.key,
    required this.header,
    required this.body,
    this.maxHeaderFraction = 0.45,
    this.spacing = 12,
  });

  final List<Widget> header;
  final Widget body;
  final double maxHeaderFraction;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Téléphone : la page défile d'un seul tenant (en-tête puis liste),
        // au lieu d'un en-tête tronqué qui défile à part.
        if (header.isNotEmpty &&
            constraints.maxHeight.isFinite &&
            constraints.maxWidth < AppBreakpoints.compact) {
          return NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...header, SizedBox(height: spacing)],
                ),
              ),
            ],
            body: body,
          );
        }

        final maxHeader = constraints.maxHeight.isFinite
            ? constraints.maxHeight * maxHeaderFraction
            : double.infinity;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeader),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: header,
                ),
              ),
            ),
            SizedBox(height: spacing),
            Expanded(child: body),
          ],
        );
      },
    );
  }
}

/// Titre de section dans une carte : titre net, sous-titre discret,
/// action facultative à droite.
class PremiumSectionHeader extends StatelessWidget {
  const PremiumSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: colors.title,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.textSoft,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 12),
          trailing!,
        ],
      ],
    );
  }
}

/// Indicateur chiffré (KPI) : pictogramme teinté, libellé discret, valeur
/// en grand. Cliquable si [onTap] est fourni.
/// Grille d'indicateurs : les tuiles se partagent toute la largeur, en
/// colonnes égales (2 sur téléphone, jusqu'à [maxColumns] sur grand écran).
class PremiumMetricGrid extends StatelessWidget {
  const PremiumMetricGrid({
    super.key,
    required this.children,
    this.minTileWidth = 200,
    this.maxColumns = 6,
    this.spacing = 12,
  });

  final List<Widget> children;
  final double minTileWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final fit = ((width + spacing) / (minTileWidth + spacing)).floor();
      final columns = fit.clamp(width < 520 ? 2 : 1, maxColumns).clamp(
            1,
            children.length,
          );
      final tile = (width - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final child in children) SizedBox(width: tile, child: child),
        ],
      );
    });
  }
}

class PremiumMetricTile extends StatefulWidget {
  const PremiumMetricTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
    this.color,
    this.width = 188,
    this.caption,
  });

  final String label;
  final String value;
  final IconData icon;

  /// Couleur de l'indicateur (pictogramme) ; couleur d'action par défaut.
  final Color? color;

  /// Si fourni, la tuile devient cliquable (navigation ou action).
  final VoidCallback? onTap;

  /// Largeur fixe (rangées qui passent à la ligne) ; null : toute la place.
  final double? width;

  /// Précision sous la valeur (évolution, période…).
  final String? caption;

  @override
  State<PremiumMetricTile> createState() => _PremiumMetricTileState();
}

class _PremiumMetricTileState extends State<PremiumMetricTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final theme = Theme.of(context);
    final tone = widget.color ?? colors.petrol;
    final radius = BorderRadius.circular(AppRadius.tile);
    final hovered = _hovered && widget.onTap != null;

    final chevron = Icon(Icons.chevron_right,
        size: 18,
        color:
            hovered ? colors.petrol : colors.textSoft.withValues(alpha: 0.6));

    Widget texts() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: colors.textSoft,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                widget.value,
                maxLines: 1,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: colors.title,
                  letterSpacing: -0.4,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (widget.caption != null)
              Text(
                widget.caption!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
          ],
        );

    // Tuile étroite (téléphone, 2 colonnes) : pictogramme au-dessus.
    final content = LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 210) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                SignatureIcon(widget.icon, size: 32, color: tone),
                const Spacer(),
                if (widget.onTap != null) chevron,
              ]),
              const SizedBox(height: 10),
              texts(),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            SignatureIcon(widget.icon, size: 38, color: tone),
            const SizedBox(width: 12),
            Expanded(child: texts()),
            if (widget.onTap != null) chevron,
          ],
        ),
      );
    });

    return SizedBox(
      width: widget.width,
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side:
              BorderSide(color: hovered ? colors.borderStrong : colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: widget.onTap == null
            ? content
            : InkWell(
                onTap: widget.onTap,
                onHover: (value) => setState(() => _hovered = value),
                hoverColor: colors.surfaceAlt.withValues(alpha: 0.6),
                child: content,
              ),
      ),
    );
  }
}

/// Pastille de statut : fond teinté, texte de la couleur du statut.
class PremiumStatusBadge extends StatelessWidget {
  const PremiumStatusBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foregroundColor.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: foregroundColor,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class PremiumActionRow extends StatelessWidget {
  const PremiumActionRow({
    super.key,
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: children,
    );
  }
}

/// Information « libellé : valeur » (fiches) : libellé discret au-dessus,
/// valeur bien lisible.
class PremiumInfoLine extends StatelessWidget {
  const PremiumInfoLine({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final safeValue = value.trim().isEmpty ? '—' : value.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textSoft,
                fontWeight: FontWeight.w500,
              ),
        ),
        const SizedBox(height: 3),
        Text(
          safeValue,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.title,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

/// État vide ou message d'information au centre d'une zone : pictogramme,
/// titre, explication et action facultative.
class PremiumEmptyState extends StatelessWidget {
  const PremiumEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final theme = Theme.of(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SignatureIcon(icon, size: 52, color: color ?? colors.textSoft),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.textSoft),
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 18),
            action!,
          ],
        ],
      ),
    );
    // Dans une zone de hauteur limitée (petit écran), le message défile
    // au lieu de déborder.
    return LayoutBuilder(
      builder: (context, constraints) => constraints.hasBoundedHeight
          ? SingleChildScrollView(primary: false, child: content)
          : content,
    );
  }
}

/// Ancien filigrane du logo : retiré pour ne pas brouiller la lecture
/// (il formait un rectangle gris par-dessus les cartes). Conservé comme
/// simple passe-plat.
class PremiumWatermarkBackground extends StatelessWidget {
  const PremiumWatermarkBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Variante « drop-in » d'un `Column(children: [en-tête…, Expanded(liste)])` :
/// mêmes enfants, mais l'en-tête (tout sauf le dernier enfant, qui doit être
/// un `Expanded`/`Flexible`) devient défilable et plafonné à une part de la
/// hauteur quand la place manque (paysage, clavier ouvert, petit écran).
/// Quand la place suffit, le rendu est identique à un `Column` classique.
class AdaptiveHeaderColumn extends StatelessWidget {
  const AdaptiveHeaderColumn({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    this.maxHeaderFraction = 0.45,
  }) : assert(children.length > 0);

  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;
  final double maxHeaderFraction;

  @override
  Widget build(BuildContext context) {
    final body = children.last;
    assert(
      body is Flexible,
      'AdaptiveHeaderColumn : le dernier enfant doit être Expanded/Flexible.',
    );
    final header = children.sublist(0, children.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Téléphone : la page défile d'un seul tenant (en-tête puis liste),
        // au lieu d'un en-tête tronqué qui défile à part.
        if (header.isNotEmpty &&
            constraints.maxHeight.isFinite &&
            constraints.maxWidth < AppBreakpoints.compact) {
          return NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: crossAxisAlignment,
                  children: header,
                ),
              ),
            ],
            body: (body as Flexible).child,
          );
        }

        final maxHeader = constraints.maxHeight.isFinite
            ? constraints.maxHeight * maxHeaderFraction
            : double.infinity;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeader),
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: crossAxisAlignment,
                    children: header,
                  ),
                ),
              ),
            body,
          ],
        );
      },
    );
  }
}

/// Pastille rouge indiquant un nombre d'éléments non lus (« 99+ » au-delà).
class UnreadBubble extends StatelessWidget {
  const UnreadBubble({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) {
      return const SizedBox.shrink();
    }
    final text = count > 99 ? '99+' : '$count';
    return Semantics(
      label: '$count non lu${count > 1 ? 's' : ''}',
      child: Container(
        constraints: const BoxConstraints(minWidth: 20),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE5372B),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}
