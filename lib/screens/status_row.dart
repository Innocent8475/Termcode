import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../utils/language.dart';
import '../utils/language_icon.dart';
import '../utils/paths.dart';
import '../widgets/pressable.dart';
import '../widgets/sheets.dart';
import 'git_panel.dart';
import 'palette.dart';

/// "Dart • UTF-8" left (with the language's real devicon logo), "Ln 20, Col
/// 15 ^" right. Tapping the right side opens file info.
class StatusRow extends StatelessWidget {
  const StatusRow({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = AppScope.of(context);
    final tab = s.active;
    final style = AppText.status.copyWith(color: c.muted);
    if (tab == null) {
      return Row(
        children: [if (s.gitBranch != null) _BranchBadge(s.gitBranch!)],
      );
    }
    final lang = langForName(tab.name);
    final langLogo = languageIcon(extOf(tab.name)) ??
        frameworkIconForFile(tab.name);
    return AnimatedBuilder(
      animation: tab.controller,
      builder: (context, _) {
        final sel = tab.controller.selection;
        return Row(
          children: [
            if (s.gitBranch != null) _BranchBadge(s.gitBranch!),
            const SizedBox(width: 10),
            if (langLogo != null) ...[
              Icon(langLogo, size: 14, color: kDevIconDefaultColor),
              const SizedBox(width: 5),
            ],
            Text('${lang.label} • UTF-8', style: style),
            const Spacer(),
            Pressable(
              scale: 0.97,
              onTap: () => showFileInfo(context),
              builder: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    Text(
                      'Ln ${sel.extentIndex + 1}, Col ${sel.extentOffset + 1}',
                      style: style,
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      IconsaxPlusBroken.arrow_up_2,
                      size: 16,
                      color: c.muted,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Branch chip on the left of the status row; tapping opens the Git panel.
class _BranchBadge extends StatelessWidget {
  const _BranchBadge(this.branch);
  final String branch;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressable(
      scale: 0.95,
      onTap: () => openGitPanel(context),
      builder: (_, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: c.chip,
          borderRadius: context.rad('smallElement'),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(IconsaxPlusBroken.code_circle, size: 13, color: c.muted),
            const SizedBox(width: 5),
            Text(
              branch,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.status.copyWith(color: c.muted),
            ),
          ],
        ),
      ),
    );
  }
}

void showFileInfo(BuildContext context) {
  final s = AppScope.read(context);
  final tab = s.active;
  if (tab == null) return;
  final lang = langForName(tab.name);
  final langLogo =
      languageIcon(extOf(tab.name)) ?? frameworkIconForFile(tab.name);
  final text = tab.controller.text;
  final words = text.trim().isEmpty
      ? 0
      : text.trim().split(RegExp(r'\s+')).length;
  showAppSheet<void>(
    context,
    builder: (ctx) {
      return SheetList(
        children: [
          SheetLabel(tab.name),
          DetailRow('Language', lang.label,
              icon: langLogo, iconColor: kDevIconDefaultColor),
          const DetailRow('Encoding', 'UTF-8'),
          DetailRow('Lines', '${tab.controller.lineCount}'),
          DetailRow('Words', '$words'),
          DetailRow('Characters', '${text.length}'),
          DetailRow('Folder', dirName(tab.path)),
          const SizedBox(height: 8),
          SheetItem(
            icon: IconsaxPlusBroken.arrow_right_3,
            label: 'Go to line',
            onTap: () {
              Navigator.pop(ctx);
              goToLineFlow(context);
            },
          ),
        ],
      );
    },
  );
}
