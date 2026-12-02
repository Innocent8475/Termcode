import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// File / folder glyph (Iconsax Broken only). File types get a tint.
class FsIcon extends StatelessWidget {
  const FsIcon({super.key, required this.isDir, this.ext = '', this.size = 24});
  final bool isDir;
  final String ext;
  final double size;

  static const _blue = Color(0xFF2F7BF6);
  static const _amber = Color(0xFFF5A623);
  static const _green = Color(0xFF34A853);
  static const _purple = Color(0xFF8B5CF6);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (isDir) return Icon(IconsaxPlusBroken.folder_2, size: size + 1, color: c.ink);
    switch (ext) {
      case 'dart':
        return Icon(IconsaxPlusBroken.document_code, size: size, color: _blue);
      case 'yaml':
      case 'yml':
      case 'json':
      case 'xml':
        return Icon(IconsaxPlusBroken.document_code, size: size, color: _amber);
      case 'md':
      case 'txt':
        return Icon(IconsaxPlusBroken.document_text, size: size, color: c.muted);
      case 'html':
      case 'css':
      case 'js':
      case 'ts':
        return Icon(IconsaxPlusBroken.document_code, size: size, color: _purple);
      case 'sh':
        return Icon(IconsaxPlusBroken.command_square, size: size, color: _green);
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'webp':
        return Icon(IconsaxPlusBroken.gallery, size: size, color: _green);
      default:
        return Icon(IconsaxPlusBroken.document_1, size: size, color: c.icon);
    }
  }
}
