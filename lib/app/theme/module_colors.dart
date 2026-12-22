import 'package:flutter/material.dart';

/// Couleur propre à chaque module : on reconnaît le module d'un coup d'œil
/// (menu, tuiles du tableau de bord, raccourcis). Teintes franches qui
/// portent une icône blanche en mode clair comme en mode sombre.
class ModuleColors {
  ModuleColors._();

  static const dashboard = Color(0xFF4F46E5); // indigo
  static const projects = Color(0xFF0E7490); // bleu pétrole
  static const checklist = Color(0xFF15803D); // vert
  static const metrage = Color(0xFFEA580C); // orange
  static const devis = Color(0xFFC2410C); // orange brûlé
  static const factures = Color(0xFF0F766E); // sarcelle
  static const technique = Color(0xFF475569); // acier
  static const planning = Color(0xFF2563EB); // bleu
  static const journal = Color(0xFF4D7C0F); // vert olive
  static const budget = Color(0xFF0D9488); // turquoise
  static const encaissements = Color(0xFF059669); // émeraude
  static const achats = Color(0xFFB45309); // ambre
  static const documents = Color(0xFF7C3AED); // violet
  static const paye = Color(0xFFDB2777); // rose
  static const chat = Color(0xFF0284C7); // ciel
  static const reports = Color(0xFFDC2626); // rouge
  static const settings = Color(0xFF64748B); // ardoise

  // Modules regroupés (menu) : couleur du groupe.
  static const projetsDepenses = projects;
  static const finances = Color(0xFF047857); // vert finance
  static const etudes = metrage;
  static const chantier = planning;

  static const _byRoute = <String, Color>{
    '/dashboard': dashboard,
    '/projects': projects,
    '/checklist': checklist,
    '/metrage': metrage,
    '/quantitatif': metrage,
    '/devis': devis,
    '/factures': factures,
    '/situations': factures,
    '/technique': technique,
    '/planning': planning,
    '/journal': journal,
    '/budget': budget,
    '/encaissements': encaissements,
    '/achats': achats,
    '/documents': documents,
    '/paye': paye,
    '/chat': chat,
    '/reports': reports,
    '/settings': settings,
    '/finances': finances,
  };

  /// Couleur du module affiché à cette adresse (ardoise par défaut).
  static Color forRoute(String route) {
    for (final entry in _byRoute.entries) {
      if (route.startsWith(entry.key)) {
        return entry.value;
      }
    }
    return settings;
  }
}
