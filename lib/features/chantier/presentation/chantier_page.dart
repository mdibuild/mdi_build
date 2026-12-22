import 'package:flutter/material.dart';

import '../../../shared/presentation/module_hub_page.dart';
import '../../checklist/presentation/checklist_page.dart';
import '../../checklist/services/checklist_reminders.dart';
import '../../journal/presentation/journal_page.dart';
import '../../planning/presentation/planning_page.dart';

/// Onglets du module « Suivi de chantier ».
enum ChantierTab { planning, journal, checklist }

/// Module « Suivi de chantier » : planning des tâches, journal quotidien et
/// check-list des choses à faire.
class ChantierPage extends StatelessWidget {
  const ChantierPage({super.key, this.initialTab = ChantierTab.planning});

  final ChantierTab initialTab;

  static final tabs = <ModuleHubTab<ChantierTab>>[
    ModuleHubTab(
      id: ChantierTab.planning,
      module: 'planning',
      icon: Icons.calendar_month_outlined,
      label: 'Planning',
      builder: () => const PlanningPage(),
    ),
    ModuleHubTab(
      id: ChantierTab.journal,
      module: 'journal',
      icon: Icons.menu_book_outlined,
      label: 'Journal',
      builder: () => const JournalPage(),
    ),
    ModuleHubTab(
      id: ChantierTab.checklist,
      module: 'checklist',
      icon: Icons.checklist_rtl_outlined,
      label: 'Check-list',
      builder: () => const ChecklistPage(),
      // Tâches non faites qui me sont destinées.
      badge: (ref) => ref.watch(checklistRemindersSyncProvider).value ?? 0,
    ),
  ];

  @override
  Widget build(BuildContext context) => ModuleHubPage<ChantierTab>(
        title: 'Suivi de chantier',
        tabs: tabs,
        initialTab: initialTab,
      );
}
