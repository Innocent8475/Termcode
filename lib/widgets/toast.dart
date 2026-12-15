import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../storage/fs_entry.dart';
import '../theme/app_colors.dart';

/// design.md §13.3 toast: btnBg fill, 2.2 s, close icon. Replaces the current one.
void showToast(BuildContext context, String message) {
  final c = context.c;
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      duration: const Duration(milliseconds: 2200),
      content: Row(
        children: [
          Expanded(child: Text(message)),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: m.hideCurrentSnackBar,
            child: Icon(
              IconsaxPlusBroken.close_circle,
              size: 20,
              color: c.btnFg.fade(0.7),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Runs [action] and turns storage errors into a toast. Returns true on success.
Future<bool> guard(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on FsException catch (e) {
    if (context.mounted) showToast(context, e.message);
  } catch (e) {
    if (context.mounted) showToast(context, '$e');
  }
  return false;
}
