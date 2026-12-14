import 'package:material_ui/material_ui.dart';

/// Text styles from design.md §3. Letter spacing is part of the look, never reset it.
/// Font families are read once from the JSON config (see [AppText.configure]).
class AppText {
  AppText._();

  static String family = 'CabinetGrotesk';
  static String mono = 'JetBrainsMono';

  static void configure({required String ui, required String monoFont}) {
    family = ui;
    mono = monoFont;
  }

  static TextStyle get _base =>
      TextStyle(fontFamily: family, letterSpacing: 0.6);

  static TextStyle get headerTitle => _base.copyWith(
    fontSize: 19,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
  );
  static TextStyle get pageTitle => _base.copyWith(
    fontSize: 22,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
  );
  static TextStyle get sheetTitle => _base.copyWith(
    fontSize: 20,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
  );
  static TextStyle get label => _base.copyWith(
    fontSize: 15.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.7,
  );
  static TextStyle get body => _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w400,
    height: 1.55,
    letterSpacing: 0.8,
  );
  static TextStyle get bodyMedium => _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.7,
  );
  static TextStyle get input => _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w400,
    height: 1.4,
    letterSpacing: 0.7,
  );
  static TextStyle get small => _base.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.4,
    letterSpacing: 0.7,
  );
  static TextStyle get caption => _base.copyWith(
    fontSize: 14.5,
    fontWeight: FontWeight.w400,
    height: 1.4,
    letterSpacing: 0.7,
  );
  static TextStyle get chip => _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.7,
  );
  static TextStyle get buttonSm => _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.6,
  );
  static TextStyle get fileName => _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.7,
  );
  static TextStyle get settingsItem => _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.7,
  );
  static TextStyle get upperLabel => _base.copyWith(
    fontSize: 14.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.0,
  );
  static TextStyle get status => _base.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.5,
  );
  static TextStyle get monoSmall => TextStyle(
    fontFamily: mono,
    fontSize: 13.5,
    height: 1.55,
    letterSpacing: 0,
  );
}
