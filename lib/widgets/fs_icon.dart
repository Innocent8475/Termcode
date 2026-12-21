import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../utils/language_icon.dart';

/// File / folder glyph. Folders and non-code files get the Iconsax Broken
/// glyph; code files get the REAL devicon logo of their language/framework
/// (dev_icons) so the tree reads like any other modern editor.
class FsIcon extends StatelessWidget {
  const FsIcon({
    super.key,
    required this.isDir,
    this.ext = '',
    this.size = 24,
    this.symlink = false,
    this.name = '',
  });
  final bool isDir;
  final String ext;
  final double size;

  /// Full file name — used for config/package-file logos (package.json,
  /// pubspec.yaml, go.mod …) that have no useful extension.
  final String name;

  /// Draws a small arrow badge at the bottom-right (file-manager style) so
  /// links like /sdcard or ~/storage stand out from real folders.
  final bool symlink;

  static const _amber = Color(0xFFF5A623);
  static const _green = Color(0xFF34A853);
  static const _purple = Color(0xFF8B5CF6);
  static const _red = Color(0xFFEA4335);
  static const _teal = Color(0xFF00B8A9);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (!symlink) return _glyph(c);
    // link badge: the glyph with a small arrow chip, like desktop managers
    final badge = size / 2.6;
    return SizedBox(
      width: size + 2,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Align(alignment: Alignment.topLeft, child: _glyph(c)),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: badge,
              height: badge,
              decoration: BoxDecoration(
                color: c.bg,
                shape: BoxShape.circle,
                border: Border.all(color: c.border, width: 0.8),
              ),
              alignment: Alignment.center,
              child: Icon(
                IconsaxPlusBroken.arrow_up_2,
                size: badge * 0.62,
                color: c.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glyph(AppColors c) {
    if (isDir) return Icon(IconsaxPlusBroken.folder_2, size: size + 1, color: c.ink);

    // Real language/framework logos first (dev_icons): every supported
    // language and framework gets its actual logo in the tree.
    if (name.isNotEmpty) {
      final fwIcon = frameworkIconForFile(name);
      if (fwIcon != null) {
        return Icon(fwIcon, size: size, color: kDevIconDefaultColor);
      }
    }
    final langIcon = languageIcon(ext);
    if (langIcon != null) {
      return Icon(langIcon, size: size, color: kDevIconDefaultColor);
    }

    switch (ext) {
      case 'sh':
      case 'bash':
        return Icon(
          IconsaxPlusBroken.command_square,
          size: size,
          color: _green,
        );
      case 'json':
      case 'yaml':
      case 'yml':
      case 'toml':
      case 'xml':
      case 'ini':
      case 'conf':
      case 'env':
        return Icon(IconsaxPlusBroken.document_code, size: size, color: _amber);
      case 'md':
      case 'txt':
      case 'doc':
      case 'docx':
      case 'rtf':
        return Icon(
          IconsaxPlusBroken.document_text,
          size: size,
          color: c.muted,
        );
      // media
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'webp':
      case 'bmp':
      case 'svg':
      case 'ico':
      case 'heic':
        return Icon(IconsaxPlusBroken.gallery, size: size, color: _green);
      case 'mp4':
      case 'mkv':
      case 'webm':
      case 'mov':
      case 'avi':
      case '3gp':
        return Icon(IconsaxPlusBroken.video_play, size: size, color: _purple);
      case 'mp3':
      case 'wav':
      case 'ogg':
      case 'flac':
      case 'm4a':
        return Icon(IconsaxPlusBroken.music, size: size, color: _purple);
      // archives / binaries
      case 'zip':
      case 'tar':
      case 'gz':
      case '7z':
      case 'rar':
      case 'apk':
      case 'aab':
      case 'jar':
        return Icon(IconsaxPlusBroken.archive_1, size: size, color: _amber);
      case 'pdf':
        return Icon(
          IconsaxPlusBroken.document_download,
          size: size,
          color: _red,
        );
      case 'ttf':
      case 'otf':
      case 'woff':
      case 'woff2':
        return Icon(IconsaxPlusBroken.text, size: size, color: _teal);
      case 'lock':
      case 'mod':
        return Icon(IconsaxPlusBroken.lock, size: size, color: _amber);
      case 'gitignore':
      case 'gitattributes':
        return Icon(IconsaxPlusBroken.code_circle, size: size, color: _red);
      default:
        if (ext.isEmpty) {
          return Icon(IconsaxPlusBroken.document_1, size: size, color: c.icon);
        }
        return Icon(IconsaxPlusBroken.document_code, size: size, color: c.icon);
    }
  }
}
