import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../config/app_paths.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/toast.dart';
import '../../utils/nav.dart';
import '../../utils/paths.dart';
import '../storage_browser.dart';

/// Picks a theme JSON from any storage (the same file picker the editor's
/// import uses), validates it parses as a theme, copies it into the app's
/// themes folder and reloads — the imported theme appears in the list
/// immediately, ready to tap.
Future<void> importThemeFlow(BuildContext context) async {
  final app = AppScope.read(context);
  final r = await pushPage<PickResult>(
    context,
    const StorageBrowserScreen(mode: BrowseMode.files),
  );
  if (r == null || r.paths.isEmpty || !context.mounted) return;
  var imported = 0;
  final notes = <String>[];
  for (final p in r.paths) {
    try {
      final raw = await r.service.readText(p);
      final t = AppThemeDef.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
      if (t.id == '_template') {
        notes.add('${baseName(p)}: rename the id first');
        continue;
      }
      final dest =
          '${AppPaths.themesDir}/${baseName(p).endsWith('.json') ? baseName(p) : '${baseName(p)}.json'}';
      File(dest).writeAsStringSync(raw);
      imported++;
    } catch (e) {
      notes.add('${baseName(p)}: not a theme file');
    }
  }
  if (imported > 0) {
    await app.reloadConfig(); // the list shows the imported theme at once
  }
  if (context.mounted) {
    showToast(
      context,
      imported > 0
          ? 'Imported $imported theme${imported == 1 ? '' : 's'}'
          : (notes.isEmpty ? 'Nothing imported' : notes.first),
    );
  }
}
