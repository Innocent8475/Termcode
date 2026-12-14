import 'dart:math';

import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/pressable.dart';

/// Find & replace as a popup dialog over the editor — a real one, with both
/// fields, the match count, the case / regex toggles and prev / next /
/// replace / replace-all in one place. re_editor's [CodeFindController]
/// drives the matches; the editor behind highlights them and scrolls.
class FindReplaceDialog extends StatelessWidget {
  const FindReplaceDialog({super.key, required this.find});
  final CodeFindController find;

  static const _row = 44.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ValueListenableBuilder<CodeFindValue?>(
      valueListenable: find,
      builder: (context, v, _) {
        if (v == null) return const SizedBox.shrink();
        final r = v.result;
        final label = r == null || r.matches.isEmpty
            ? (v.option.pattern.isEmpty ? '' : 'No results')
            : '${max(0, r.index) + 1}/${r.matches.length}';

        Widget field(
          TextEditingController ctl,
          FocusNode? node,
          String hint, {
          Widget? trailing,
          ValueChanged<String>? onSubmitted,
        }) => Container(
          height: _row,
          padding: const EdgeInsets.only(left: 14, right: 6),
          decoration: BoxDecoration(
            color: c.neutral,
            borderRadius: context.rad('input'),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: ctl,
                  focusNode: node,
                  cursorColor: c.ink,
                  style: AppText.input.copyWith(color: c.ink, fontSize: 16),
                  onSubmitted: onSubmitted,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: AppText.input.copyWith(
                      color: c.hint,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        );

        Widget toggle(String t, bool on, VoidCallback f) => Pressable(
          scale: 0.9,
          semanticLabel: t,
          onTap: f,
          builder: (_, _) => Container(
            width: 34,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? c.btnBg : Colors.transparent,
              borderRadius: context.rad('smallElement'),
            ),
            child: Text(
              t,
              style: AppText.label.copyWith(
                color: on ? c.btnFg : c.muted,
                fontSize: 14,
              ),
            ),
          ),
        );

        Widget action(
          IconData icon,
          String label,
          VoidCallback f, {
          bool last = false,
        }) => Expanded(
          child: Pressable(
            scale: 0.94,
            semanticLabel: label,
            onTap: f,
            builder: (_, pressed) => Container(
              height: 46,
              margin: EdgeInsets.only(right: last ? 0 : 8),
              decoration: BoxDecoration(
                color: pressed ? c.neutralActive : c.neutral,
                borderRadius: context.rad('smallElement'),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 19, color: c.ink),
                  const SizedBox(height: 3),
                  Text(label, style: AppText.caption.copyWith(color: c.muted)),
                ],
              ),
            ),
          ),
        );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Find & replace',
                    style: AppText.pageTitle.copyWith(color: c.ink),
                  ),
                ),
                Pressable(
                  scale: 0.9,
                  semanticLabel: 'Close',
                  onTap: () => Navigator.pop(context),
                  builder: (_, _) => Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      IconsaxPlusBroken.close_circle,
                      size: 22,
                      color: c.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            field(
              find.findInputController,
              find.findInputFocusNode,
              'Find',
              onSubmitted: (_) => find.nextMatch(),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: AppText.caption.copyWith(color: c.muted)),
                  const SizedBox(width: 4),
                  toggle(
                    'Aa',
                    v.option.caseSensitive,
                    find.toggleCaseSensitive,
                  ),
                  toggle('.*', v.option.regex, find.toggleRegex),
                ],
              ),
            ),
            const SizedBox(height: 8),
            field(
              find.replaceInputController,
              find.replaceInputFocusNode,
              'Replace with',
              onSubmitted: (_) => find.replaceMatch(),
            ),
            const SizedBox(height: 14),
            // the 2×2 grid the user asked for: Find | Next on the first
            // row, Replace | Replace all on the second — two per row,
            // aligned columns
            Row(
              children: [
                action(
                  IconsaxPlusBroken.arrow_up_2,
                  'Find',
                  find.previousMatch,
                ),
                action(
                  IconsaxPlusBroken.arrow_down_1,
                  'Next',
                  find.nextMatch,
                  last: true,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                action(IconsaxPlusBroken.edit_2, 'Replace', find.replaceMatch),
                action(
                  IconsaxPlusBroken.refresh,
                  'Replace all',
                  find.replaceAllMatches,
                  last: true,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
