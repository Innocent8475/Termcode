import 'dart:math';

import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/pressable.dart';

/// Find / replace bar shown above the code (re_editor's CodeFindController).
class FindPanel extends StatelessWidget implements PreferredSizeWidget {
  const FindPanel({
    super.key,
    required this.controller,
    required this.readOnly,
  });
  final CodeFindController controller;
  final bool readOnly;

  static const _row = 42.0;

  @override
  Size get preferredSize {
    final v = controller.value;
    if (v == null) return Size.zero;
    return Size.fromHeight(16 + _row + (v.replaceMode ? _row + 6 : 0));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ValueListenableBuilder<CodeFindValue?>(
      valueListenable: controller,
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
        }) => Expanded(
          child: Container(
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
          ),
        );
        Widget small(Widget child, VoidCallback f, {bool on = false}) =>
            Pressable(
              scale: 0.9,
              onTap: f,
              builder: (_, _) => Container(
                width: 34,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? c.btnBg : Colors.transparent,
                  borderRadius: context.rad('smallElement'),
                ),
                child: child,
              ),
            );
        Widget txt(String t, bool on) => Text(
          t,
          style: AppText.label.copyWith(
            color: on ? c.btnFg : c.muted,
            fontSize: 14,
          ),
        );
        Widget icon(IconData i, VoidCallback f) => Pressable(
          scale: 0.9,
          onTap: f,
          builder: (_, _) => SizedBox(
            width: 36,
            height: _row,
            child: Icon(i, size: 20, color: c.ink),
          ),
        );
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(bottom: BorderSide(color: c.border, width: 0.6)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  field(
                    controller.findInputController,
                    controller.findInputFocusNode,
                    'Find',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: AppText.caption.copyWith(color: c.muted),
                        ),
                        const SizedBox(width: 4),
                        small(
                          txt('Aa', v.option.caseSensitive),
                          controller.toggleCaseSensitive,
                          on: v.option.caseSensitive,
                        ),
                        small(
                          txt('.*', v.option.regex),
                          controller.toggleRegex,
                          on: v.option.regex,
                        ),
                      ],
                    ),
                  ),
                  icon(IconsaxPlusBroken.arrow_up_2, controller.previousMatch),
                  icon(IconsaxPlusBroken.arrow_down_1, controller.nextMatch),
                  icon(IconsaxPlusBroken.close_circle, controller.close),
                ],
              ),
              if (v.replaceMode) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    field(
                      controller.replaceInputController,
                      controller.replaceInputFocusNode,
                      'Replace',
                    ),
                    icon(IconsaxPlusBroken.edit_2, controller.replaceMatch),
                    icon(
                      IconsaxPlusBroken.refresh,
                      controller.replaceAllMatches,
                    ),
                    const SizedBox(width: 36),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
