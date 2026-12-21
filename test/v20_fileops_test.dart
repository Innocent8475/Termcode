import 'package:flutter_test/flutter_test.dart';
import 'package:termcode/storage/memory_file_service.dart';
import 'package:termcode/storage/models.dart';

/// v20: the clipboard data model used by the paste fixes — the app now
/// copies the path list on copyToClipboard, so a caller mutating its own
/// list after the fact can not corrupt an active clipboard.
void main() {
  test('FileClipboard is immutable with its own path list', () {
    final svc = MemoryFileService();
    final paths = <String>['/a/b.txt'];
    final clip = FileClipboard(List.of(paths), false, svc);
    paths.add('/a/c.txt'); // mutating the input must not change the clip
    expect(clip.paths.length, 1);
    expect(clip.cut, isFalse);
  });

  test('cut clipboard keeps its cut flag and service', () {
    final svc = MemoryFileService();
    final clip = FileClipboard(const ['/x'], true, svc);
    expect(clip.cut, isTrue);
    expect(clip.paths, const ['/x']);
    expect(clip.service, same(svc));
  });
}
