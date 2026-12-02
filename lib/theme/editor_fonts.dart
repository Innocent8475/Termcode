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
];

EditorFont editorFontById(String family) =>
    editorFonts.firstWhere((f) => f.family == family, orElse: () => editorFonts.first);
