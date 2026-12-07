import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// The app theme, with buttons sized for the admin dashboard.
///
/// The shared theme makes every FilledButton as wide as its parent
/// (`Size.fromHeight`). That suits phone forms, but on the dashboard buttons
/// sit inside rows (page headers, Approve / Reject), where an unlimited width
/// breaks the layout and the buttons never appear. Here they get a normal size.
ThemeData adminTheme() {
  return AppTheme.light.copyWith(
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}
