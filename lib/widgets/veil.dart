import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// design.md §7.1: four-stop veil of the page colour (96% to 0%).
LinearGradient veilGradient(Color bg, {bool fromTop = true}) => LinearGradient(
  begin: fromTop ? Alignment.topCenter : Alignment.bottomCenter,
  end: fromTop ? Alignment.bottomCenter : Alignment.topCenter,
  colors: [bg.fade(0.96), bg.fade(0.80), bg.fade(0.36), bg.fade(0)],
  stops: const [0, 0.45, 0.78, 1],
);

/// Header: veil of 92 + status-bar inset with the header row on top.
class TopVeil extends StatelessWidget {
  const TopVeil({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        IgnorePointer(
          child: Container(
            height: 92 + top,
            decoration: BoxDecoration(gradient: veilGradient(c.bg)),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: top),
          child: child,
        ),
      ],
    );
  }
}

/// Footer: veil from the bottom, action floats over it.
class BottomVeil extends StatelessWidget {
  const BottomVeil({super.key, required this.child, this.side = 20});
  final Widget child;
  final double side;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(side, 44, side, 16 + bottom),
      decoration: BoxDecoration(gradient: veilGradient(c.bg, fromTop: false)),
      child: child,
    );
  }
}
