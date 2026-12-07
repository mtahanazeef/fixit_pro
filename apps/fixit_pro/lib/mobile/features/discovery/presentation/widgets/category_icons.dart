import 'package:material_ui/material_ui.dart';

/// Icon for a service category. Unknown categories get a generic tool icon,
/// so a category an admin adds later still looks fine.
IconData categoryIcon(String categoryId) => switch (categoryId) {
      'plumbing' => Icons.plumbing,
      'electrical' => Icons.electrical_services,
      'ac-repair' => Icons.ac_unit,
      'appliance-repair' => Icons.kitchen,
      'painting' => Icons.format_paint,
      'carpentry' => Icons.handyman,
      'cleaning' => Icons.cleaning_services,
      _ => Icons.build_outlined,
    };
