import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/project.dart';
import '../../features/achats/presentation/achats_page.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/chat/presentation/chat_page.dart';
import '../../features/checklist/presentation/checklist_page.dart';
import '../../features/budget/presentation/budget_page.dart';
import '../../features/encaissements/presentation/encaissements_page.dart';
import '../../features/journal/presentation/journal_page.dart';
import '../../features/paye/presentation/paye_page.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/devis/presentation/devis_page.dart';
import '../../features/documents/presentation/documents_page.dart';
import '../../features/factures/presentation/invoice_page.dart';
import '../../features/metrage/presentation/metre_quantitatif_page.dart';
import '../../features/planning/presentation/planning_page.dart';
import '../../features/projects/presentation/project_form_page.dart';
import '../../features/projects/presentation/projects_page.dart';
import '../../features/reports/presentation/reports_page.dart';
import '../../features/settings/presentation/appearance_settings_page.dart';
import '../../features/settings/presentation/clients_page.dart';
import '../../features/settings/presentation/company_settings_page.dart';
import '../../features/settings/presentation/notifications_settings_page.dart';
import '../../features/settings/presentation/roles_privileges_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/settings/presentation/suppliers_page.dart';
import '../../features/settings/presentation/tax_rates_page.dart';
import '../../features/technique/presentation/technique_page.dart';
import '../../shared/presentation/main_shell_page.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = _authOrNull();

  return GoRouter(
    initialLocation: auth == null ? '/login' : '/dashboard',
    // Réévalue la redirection à chaque changement d'état d'authentification
    // (connexion / déconnexion / rafraîchissement de session).
    refreshListenable:
        auth == null ? null : _AuthRefreshNotifier(auth.onAuthStateChange),
    redirect: (context, state) {
      if (auth == null) {
        return null;
      }
      final loggedIn = auth.currentSession != null;
      final goingToLogin = state.matchedLocation == '/login';

      // Pas de session et on n'est pas déjà sur le login → aller au login.
      if (!loggedIn && !goingToLogin) {
        return '/login';
      }
      // Session valide mais on arrive sur le login → aller au dashboard.
      // (C'est ce qui garde l'utilisateur connecté au redémarrage de l'appli.)
      if (loggedIn && goingToLogin) {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      ShellRoute(
        builder: (context, state, child) => MainShellPage(child: child),
        routes: [
          GoRoute(
              path: '/dashboard',
              builder: (context, state) => const DashboardPage()),
          GoRoute(
              path: '/projects',
              builder: (context, state) => const ProjectsPage()),
          GoRoute(
              path: '/projects/new',
              builder: (context, state) =>
                  ProjectFormPage(project: state.extra as Project?)),
          GoRoute(
              path: '/planning',
              builder: (context, state) => const PlanningPage()),
          GoRoute(
              path: '/metrage',
              builder: (context, state) => const MetreQuantitatifPage()),
          GoRoute(
              path: '/quantitatif',
              builder: (context, state) =>
                  const MetreQuantitatifPage(initialTab: MetreTab.quantitatif)),
          GoRoute(
              path: '/devis',
              builder: (context, state) =>
                  const MetreQuantitatifPage(initialTab: MetreTab.devis)),
          GoRoute(
              path: '/devis/new',
              builder: (context, state) => const DevisPage()),
          GoRoute(
              path: '/devis/:quoteId/edit',
              builder: (context, state) =>
                  DevisPage(quoteId: state.pathParameters['quoteId'])),
          GoRoute(
              path: '/factures',
              builder: (context, state) =>
                  const MetreQuantitatifPage(initialTab: MetreTab.factures)),
          GoRoute(
              path: '/situations',
              builder: (context, state) =>
                  const MetreQuantitatifPage(initialTab: MetreTab.situations)),
          GoRoute(
              path: '/factures/new',
              builder: (context, state) => InvoicePage(
                    key: ValueKey(state.uri.toString()),
                    fromQuoteId: state.uri.queryParameters['quoteId'],
                  )),
          GoRoute(
              path: '/factures/:invoiceId/edit',
              builder: (context, state) => InvoicePage(
                    key: ValueKey(state.pathParameters['invoiceId']),
                    invoiceId: state.pathParameters['invoiceId'],
                  )),
          GoRoute(
              path: '/technique',
              builder: (context, state) => const TechniquePage()),
          GoRoute(
              path: '/checklist',
              builder: (context, state) => const ChecklistPage()),
          GoRoute(
              path: '/budget', builder: (context, state) => const BudgetPage()),
          GoRoute(
              path: '/encaissements',
              builder: (context, state) => const EncaissementsPage()),
          GoRoute(
              path: '/journal',
              builder: (context, state) => const JournalPage()),
          GoRoute(
              path: '/achats', builder: (context, state) => const AchatsPage()),
          GoRoute(path: '/paye', builder: (context, state) => const PayePage()),
          GoRoute(
              path: '/documents',
              builder: (context, state) => const DocumentsPage()),
          GoRoute(path: '/chat', builder: (context, state) => const ChatPage()),
          GoRoute(
              path: '/reports',
              builder: (context, state) => const ReportsPage()),
          GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsPage()),
          GoRoute(
              path: '/settings/company',
              builder: (context, state) => const CompanySettingsPage()),
          GoRoute(
              path: '/settings/clients',
              builder: (context, state) => const ClientsPage()),
          GoRoute(
              path: '/settings/suppliers',
              builder: (context, state) => const SuppliersPage()),
          GoRoute(
              path: '/settings/taxes',
              builder: (context, state) => const TaxRatesPage()),
          GoRoute(
              path: '/settings/roles',
              builder: (context, state) => const RolesPrivilegesPage()),
          GoRoute(
              path: '/settings/notifications',
              builder: (context, state) => const NotificationsSettingsPage()),
          GoRoute(
              path: '/settings/appearance',
              builder: (context, state) => const AppearanceSettingsPage()),
        ],
      ),
    ],
  );
});

/// Transforme le flux d'état d'authentification Supabase en [Listenable]
/// pour que GoRouter réévalue sa redirection à chaque connexion/déconnexion.
class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier(Stream<AuthState> stream) {
    notifyListeners();
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

/// Client d'authentification Supabase, ou null si Supabase n'est pas
/// initialisé (tests de widgets) : dans ce cas, pas de garde de connexion.
GoTrueClient? _authOrNull() {
  try {
    return Supabase.instance.client.auth;
  } catch (_) {
    return null;
  }
}
