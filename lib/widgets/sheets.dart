import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'app_button.dart';
import 'pressable.dart';

/// design.md §13.1 bottom sheet: surface, top radius from `radius.sheet`, drag handle.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool full = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    barrierColor: context.c.scrim,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (ctx) {
      final c = ctx.c;
      final media = MediaQuery.of(ctx);
      final r = ctx.cfg.radius('sheet');
      final body = Column(
        mainAxisSize: full ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: c.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (full)
            Expanded(child: builder(ctx))
          else
            Flexible(child: builder(ctx)),
        ],
      );
      return Container(
        height: full ? media.size.height * 0.88 : null,
        constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(r)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 8,
              offset: Offset(0, -2),
            ),
          ],
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          24 + media.padding.bottom + media.viewInsets.bottom,
        ),
        child: body,
      );
    },
  );
}

class SheetItem extends StatelessWidget {
  const SheetItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.trailing,
    this.subtitle,
    this.disabled = false,
  });
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;
  final bool disabled;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = danger ? c.danger : c.ink;
    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: Pressable(
        onTap: disabled ? null : onTap,
        scale: 1,
        builder: (context, pressed) => AnimatedContainer(
          duration: context.cfg.motion('fast'),
          height: subtitle == null
              ? context.sz('sheetRow')
              : context.sz('sheetRow') + 8,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: pressed ? c.neutral : Colors.transparent,
            borderRadius: context.rad('row'),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: context.sz('icon'),
                color: danger ? c.danger : c.icon,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodyMedium.copyWith(color: fg),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.small.copyWith(color: c.muted),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Small uppercase label that starts every menu sheet (design.md §13.1).
class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 12),
      child: Text(
        text.toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.upperLabel.copyWith(color: context.c.muted),
      ),
    ),
  );
}

/// design.md §13.2 dialog.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: context.c.scrim,
    transitionDuration: context.cfg.motion('base'),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: ScaleTransition(
        scale: Tween(
          begin: 0.96,
          end: 1.0,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
        child: child,
      ),
    ),
    pageBuilder: (ctx, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            24 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: ctx.c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: ctx.rad('dialog'),
                side: BorderSide(color: ctx.c.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: builder(ctx),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Confirm dialog with the side-by-side dual action row (design.md §6.6).
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final r = await showAppDialog<bool>(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            style: AppText.pageTitle.copyWith(color: ctx.c.ink),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            message,
            style: AppText.small.copyWith(color: ctx.c.muted),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: DialogButton(
                label: 'Cancel',
                onTap: () => Navigator.pop(ctx, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DialogButton(
                label: confirmLabel,
                primary: true,
                destructive: destructive,
                onTap: () => Navigator.pop(ctx, true),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Text input dialog (rename, new file, go to line...). Returns null on cancel.
Future<String?> promptDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initial = '',
  String hint = '',
  bool obscure = false,
  TextInputType? keyboard,
}) {
  return showAppDialog<String>(
    context,
    builder: (ctx) => _PromptBody(
      title: title,
      confirmLabel: confirmLabel,
      initial: initial,
      hint: hint,
      obscure: obscure,
      keyboard: keyboard,
    ),
  );
}

class _PromptBody extends StatefulWidget {
  const _PromptBody({
    required this.title,
    required this.confirmLabel,
    required this.initial,
    required this.hint,
    required this.obscure,
    required this.keyboard,
  });
  final String title, confirmLabel, initial, hint;
  final bool obscure;
  final TextInputType? keyboard;

  @override
  State<_PromptBody> createState() => _PromptBodyState();
}

class _PromptBodyState extends State<_PromptBody> {
  late final TextEditingController _ctl;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctl = TextEditingController(text: widget.initial);
    _ctl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.split('.').first.length,
    );
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _ctl.text.trim();
    if (v.isEmpty) return;
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            widget.title,
            style: AppText.pageTitle.copyWith(color: c.ink),
          ),
        ),
        const SizedBox(height: 14),
        AnimatedContainer(
          duration: context.cfg.motion('fast'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: context.rad('input'),
            border: Border.all(color: _focus.hasFocus ? c.ink : c.border),
            boxShadow: _focus.hasFocus
                ? [BoxShadow(color: c.ink.fade(0.08), spreadRadius: 3)]
                : null,
          ),
          child: TextField(
            controller: _ctl,
            focusNode: _focus,
            autofocus: true,
            obscureText: widget.obscure,
            keyboardType: widget.keyboard,
            cursorColor: c.ink,
            style: AppText.input.copyWith(color: c.ink),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: widget.hint,
              hintStyle: AppText.input.copyWith(color: c.hint),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: DialogButton(
                label: 'Cancel',
                onTap: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DialogButton(
                label: widget.confirmLabel,
                primary: true,
                onTap: _submit,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Scrollable column for long menu sheets.
class SheetList extends StatelessWidget {
  const SheetList({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(mainAxisSize: MainAxisSize.min, children: children),
  );
}

/// Key / value row used in detail sheets.
class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key, this.icon, this.iconColor});
  final String label, value;

  /// Optional leading icon — the language's devicon logo on the Language row.
  final IconData? icon;
  final Color? iconColor;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: iconColor ?? c.muted),
            const SizedBox(width: 6),
          ],
          Text(label, style: AppText.settingsItem.copyWith(color: c.muted)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppText.settingsItem.copyWith(color: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}
