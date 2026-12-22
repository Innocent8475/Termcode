import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_config.dart';
import '../../theme/app_colors.dart';
import '../../utils/nav.dart' show pushPage;
import '../../theme/app_text.dart';
import '../../widgets/pressable.dart';
import 'settings_widgets.dart';

/// One open-source package TermCode is built from, with its license text.
/// `assets/licenses.json` is generated from the REAL LICENSE files (the
/// direct pub dependencies, the three vendored forks, the Flutter SDK) —
/// not a hand-written summary.
class OssLicense {
  const OssLicense(this.name, this.label, this.license);
  final String name;
  final String label;
  final String license;

  static List<OssLicense> parseJson(String raw) {
    final out = <OssLicense>[];
    for (final e in (jsonDecode(raw) as List).whereType<Map>()) {
      final name = e['name'] as String? ?? '';
      final label = e['label'] as String? ?? name;
      final text = e['license'] as String? ?? '';
      if (name.isNotEmpty) out.add(OssLicense(name, label, text));
    }
    return out;
  }
}

/// The list of every package with its license; tapping one shows the full
/// license text. Settings → About → Open-source licenses.
class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key});
  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  List<OssLicense>? _licenses;
  String? _error;

  @override
  void initState() {
    super.initState();
    rootBundle
        .loadString('assets/licenses.json')
        .then((raw) {
          if (mounted) setState(() => _licenses = OssLicense.parseJson(raw));
        })
        .catchError((e) {
          if (mounted) setState(() => _error = '$e');
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final l = _licenses;
    return SettingsScaffold(
      title: 'Open-source licenses',
      children: [
        if (l == null)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _error ?? 'Loading…',
              style: AppText.small.copyWith(color: c.danger),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Text(
              'TermCode is built on open source. ${l.length} packages, '
              'each with the license its authors chose.',
              style: AppText.small.copyWith(color: c.muted),
            ),
          ),
          SGroup(
            rows: [
              for (final e in l)
                SNav(
                  icon: IconsaxPlusBroken.document_text,
                  title: e.label,
                  subtitle: 'View license',
                  onTap: () => pushLicensesText(context, e),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// One full license text, scrollable, monospaced.
Future<void> pushLicensesText(BuildContext context, OssLicense e) {
  final c = context.c;
  return pushPage<void>(
    context,
    Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(
          e.label,
          style: AppText.headerTitle.copyWith(color: c.ink),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Pressable(
            scale: 1,
            onTap: () {},
            builder: (_, _) => Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.neutral,
                borderRadius: context.rad('smallCard'),
              ),
              child: Text(
                e.license,
                style: AppText.monoSmall.copyWith(
                  color: c.ink,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
