import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:termcode/storage/sftp_file_service.dart';
import 'package:termcode/theme/editor_fonts.dart';

/// v14: the sudo/groups/sftp fixes and the new themes & fonts.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sftp: keyboard-interactive prompts are answered with the password', () {
    final answers = SshConnection.answerPrompts([
      SSHUserInfoPrompt('Password: ', false),
      SSHUserInfoPrompt('Login as: ', true),
    ], 'secret');
    expect(answers, ['secret', '']); // hidden → password, echoed → empty
  });

  test('themes: every bundled theme is complete and unique', () {
    const reqColors = [
      'bg',
      'surface',
      'neutral',
      'neutralActive',
      'chip',
      'chipActive',
      'ink',
      'muted',
      'hint',
      'icon',
      'disabled',
      'border',
      'divider',
      'danger',
      'btnBg',
      'btnFg',
      'scrim',
      'shadow',
      'handle',
      'lineHighlight',
    ];
    const reqSyntax = [
      'keyword',
      'type',
      'string',
      'number',
      'comment',
      'meta',
      'literal',
    ];
    final dir = Directory('assets/themes');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList();
    expect(files, hasLength(13)); // 5 originals + 7 new + Graphite
    final ids = <String>{};
    for (final f in files) {
      final t = (jsonDecode(f.readAsStringSync()) as Map)
          .cast<String, dynamic>();
      final id = t['id'] as String;
      expect(id, f.path.split('/').last.split('.').first);
      expect(ids.add(id), isTrue, reason: 'duplicate theme id $id');
      expect(['dark', 'light'], contains(t['brightness']));
      final colors = (t['colors'] as Map).cast<String, String>();
      for (final k in reqColors) {
        expect(colors[k], isNotNull, reason: '$id misses color $k');
      }
      final syntax = (t['syntax'] as Map).cast<String, String>();
      for (final k in reqSyntax) {
        expect(syntax[k], isNotNull, reason: '$id misses syntax $k');
      }
      for (final v in {...colors.values, ...syntax.values}) {
        final h = v.replaceFirst('#', '');
        expect(
          h.length == 6 || h.length == 8,
          isTrue,
          reason: '$id: $v is not a hex colour',
        );
      }
    }
    // the seven new ones are really there
    expect(
      ids,
      containsAll(const [
        'dracula',
        'nord',
        'tokyo-night',
        'one-dark',
        'gruvbox',
        'solarized',
        'catppuccin',
        'graphite',
      ]),
    );
  });

  test('fonts: the five new families ship and are registered', () {
    const newFonts = {
      'DMMono': ['DMMono-Regular.ttf', 'DMMono-Medium.ttf'],
      'Cousine': ['Cousine-Regular.ttf', 'Cousine-Bold.ttf'],
      'ShareTechMono': ['ShareTechMono-Regular.ttf'],
      'VT323': ['VT323-Regular.ttf'],
      'CutiveMono': ['CutiveMono-Regular.ttf'],
    };
    final declared = File('pubspec.yaml').readAsStringSync();
    for (final e in newFonts.entries) {
      final f = editorFonts.firstWhere((x) => x.family == e.key);
      expect(f.label, isNotEmpty);
      expect(declared, contains('family: ${e.key}'));
      for (final file in e.value) {
        final p = File('assets/fonts/$file');
        expect(p.existsSync(), isTrue, reason: '$file missing');
        expect(p.lengthSync(), greaterThan(20000));
        // sfnt magic: ttf/otf
        final head = p.readAsBytesSync().sublist(0, 4);
        expect(
          head,
          anyOf(
            equals([0, 1, 0, 0]),
            equals('true'.codeUnits),
            equals('OTTO'.codeUnits),
          ),
          reason: '$file is not a font',
        );
      }
    }
    expect(editorFonts, hasLength(14)); // 9 original + 5 new
  });
}
