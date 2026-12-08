import 'package:flutter/widgets.dart' show FontWeight;

/// Bundled monospace fonts (all open licence). Family names match pubspec.yaml.
class EditorFont {
  const EditorFont(this.family, this.label, this.note);
  final String family, label, note;
}

const editorFonts = <EditorFont>[
  EditorFont('JetBrainsMono', 'JetBrains Mono', 'Tall, very readable'),
  EditorFont('FiraCode', 'Fira Code', 'Programming ligatures'),
  EditorFont('CascadiaCode', 'Cascadia Code', 'Microsoft, ligatures'),
  EditorFont('SourceCodePro', 'Source Code Pro', 'Adobe, clean'),
  EditorFont('Hack', 'Hack', 'Sharp, made for code'),
  EditorFont('IBMPlexMono', 'IBM Plex Mono', 'Technical, friendly'),
  EditorFont('RobotoMono', 'Roboto Mono', 'Neutral, compact'),
  EditorFont('UbuntuMono', 'Ubuntu Mono', 'Narrow, terminal feel'),
  EditorFont('SpaceMono', 'Space Mono', 'Quirky, geometric'),
  EditorFont('DMMono', 'DM Mono', 'Low-contrast, crisp'),
  EditorFont('Cousine', 'Cousine', 'Courier-compatible'),
  EditorFont('ShareTechMono', 'Share Tech Mono', 'Squared, technical'),
  EditorFont('VT323', 'VT323', 'Retro terminal, pixel'),
  EditorFont('CutiveMono', 'Cutive Mono', 'Typewriter feel'),
];

EditorFont editorFontById(String family) => editorFonts.firstWhere(
  (f) => f.family == family,
  orElse: () => editorFonts.first,
);

/// Font weight choices for the editor and the terminal. Most bundled fonts
/// ship Regular + Medium, so those are the two offered; Flutter falls back to
/// the closest available weight for fonts without a 500 variant.
const fontWeights = <(String, String)>[
  ('normal', 'Regular'),
  ('medium', 'Medium'),
];

/// FontWeight for a weight id ('normal' | 'medium').
FontWeight fontWeightById(String id) => switch (id) {
  'medium' => FontWeight.w500,
  _ => FontWeight.normal,
};

/// Display label for a weight id ('normal' | 'medium').
String fontWeightLabel(String id) => fontWeights
    .firstWhere((w) => w.$1 == id, orElse: () => fontWeights.first)
    .$2;
