import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/services/device_token_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/username_auth.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/signature_icon.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();

  bool loading = false;
  bool obscure = true;

  Future<void> login() async {
    FocusScope.of(context).unfocus();
    setState(() => loading = true);

    try {
      await SupabaseService.client.auth.signInWithPassword(
        email: usernameToPseudoEmail(usernameController.text),
        password: passwordController.text,
      );

      unawaited(DeviceTokenService.registerCurrentToken());

      if (!mounted) {
        return;
      }

      context.go('/dashboard');
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur de connexion : $error')),
      );
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Scaffold(
      backgroundColor: colors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Grand écran : panneau de marque à gauche, formulaire à droite.
          final split =
              constraints.maxWidth >= 900 && constraints.maxHeight >= 560;
          if (split) {
            return Row(
              children: [
                const Expanded(flex: 11, child: _BrandPanel()),
                Expanded(
                  flex: 9,
                  child: ColoredBox(
                    color: colors.surface,
                    child: SafeArea(child: _scrollable(constraints, false)),
                  ),
                ),
              ],
            );
          }
          return SafeArea(child: _scrollable(constraints, true));
        },
      ),
    );
  }

  /// Défilable : en paysage ou clavier ouvert, tout reste accessible.
  Widget _scrollable(BoxConstraints constraints, bool withLogo) {
    final shortScreen = constraints.maxHeight < 560;
    return SingleChildScrollView(
      padding:
          EdgeInsets.symmetric(horizontal: 20, vertical: shortScreen ? 12 : 28),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight:
              (constraints.maxHeight - (shortScreen ? 24 : 56)).clamp(0, 10000),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: _form(withLogo: withLogo, shortScreen: shortScreen),
          ),
        ),
      ),
    );
  }

  Widget _form({required bool withLogo, required bool shortScreen}) {
    final colors = context.palette;
    final theme = Theme.of(context);
    final fields = AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: usernameController,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(
              labelText: "Nom d'utilisateur",
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: passwordController,
            obscureText: obscure,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) {
              if (!loading) {
                login();
              }
            },
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: obscure
                    ? 'Afficher le mot de passe'
                    : 'Masquer le mot de passe',
                onPressed: () => setState(() => obscure = !obscure),
                icon: Icon(obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
              ),
            ),
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: loading ? null : login,
            icon: loading
                ? const PremiumButtonProgress()
                : const Icon(Icons.login_rounded),
            label: Text(loading ? 'Connexion…' : 'Se connecter'),
          ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (withLogo) ...[
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(shortScreen ? 14 : 20),
              child: Image.asset(
                'assets/images/logo.png',
                width: shortScreen ? 64 : 96,
                height: shortScreen ? 64 : 96,
                fit: BoxFit.contain,
              ),
            ),
          ),
          SizedBox(height: shortScreen ? 12 : 20),
        ],
        Text(
          'Connexion',
          textAlign: withLogo ? TextAlign.center : TextAlign.start,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.title,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Accédez à votre espace de gestion de chantier.',
          textAlign: withLogo ? TextAlign.center : TextAlign.start,
          style: theme.textTheme.bodyMedium,
        ),
        SizedBox(height: shortScreen ? 16 : 26),
        if (withLogo)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card + 2),
              border: Border.all(color: colors.border),
              boxShadow: premiumCardShadow(colors, raised: true),
            ),
            child: fields,
          )
        else
          fields,
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment:
              withLogo ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Icon(Icons.verified_user_outlined,
                size: 15, color: colors.textSoft),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Identifiants fournis par votre administrateur.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Panneau gauche de l'écran de connexion sur ordinateur : logo, promesse
/// et points forts, sur le bleu pétrole du logo.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final theme = Theme.of(context);
    const white = Colors.white;
    Widget feature(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: white.withValues(alpha: 0.12)),
                ),
                child: Icon(icon, size: 20, color: colors.yellow),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: theme.textTheme.titleSmall?.copyWith(
                            color: white, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(text,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: white.withValues(alpha: 0.66))),
                  ],
                ),
              ),
            ],
          ),
        );

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [BrandColors.petrol, Color(0xFF0B3A52)],
        ),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                  painter: BlueprintGridPainter(step: 34, opacity: 0.08)),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(56, 48, 56, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset('assets/images/logo.png',
                            width: 48, height: 48),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('MDI Build',
                              style: theme.textTheme.titleMedium?.copyWith(
                                  color: white, fontWeight: FontWeight.w700)),
                          Text('Études & réalisation',
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.yellow,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.yellow,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 18),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Text(
                      'Pilotez vos chantiers, de l’étude à la réalisation.',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: white,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Text(
                      'Devis, factures, achats, planning et rapports réunis '
                      'dans un seul outil, sur ordinateur comme sur le '
                      'chantier.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                          color: white.withValues(alpha: 0.74), height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 36),
                  feature(Icons.account_balance_outlined, 'Finances',
                      'Devis, facturation, encaissements et budget.'),
                  feature(Icons.engineering_outlined, 'Suivi de chantier',
                      'Planning, journal de chantier et check-list.'),
                  feature(Icons.receipt_long_outlined, 'Projets & dépenses',
                      'Achats, paye et rentabilité par chantier.'),
                  const Spacer(),
                  Text('© ${DateTime.now().year} MDI Build',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: white.withValues(alpha: 0.5))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
