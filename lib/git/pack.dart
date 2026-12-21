import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import 'objects.dart';

// ------------------------------------------------------------------- inflate

/// Minimal DEFLATE (RFC 1951) + zlib wrapper decoder that reports how many
/// input bytes it consumed, so pack entries can be walked sequentially.
/// (Port of the classic "puff" reference algorithm.)
class _Bits {
  _Bits(this.d, this.pos);
  final Uint8List d;
  int pos;
  int bitbuf = 0;
  int bitcnt = 0;

  int getBit() {
    if (bitcnt == 0) {
      bitbuf = d[pos++];
      bitcnt = 8;
    }
    final b = bitbuf & 1;
    bitbuf >>= 1;
    bitcnt--;
    return b;
  }

  int getBits(int need) {
    var v = 0;
    for (var i = 0; i < need; i++) {
      v |= getBit() << i;
    }
    return v;
  }
}

class _Huff {
  final counts = List<int>.filled(16, 0);
  final symbols = <int>[];
}

int _construct(_Huff h, List<int> lens) {
  h.counts.fillRange(0, 16, 0);
  for (final l in lens) {
    h.counts[l]++;
  }
  h.symbols.clear();
  h.symbols.addAll(List<int>.filled(lens.length, 0));
  if (h.counts[0] == lens.length) return 0;
  // check for an over-subscribed or incomplete set of lengths
  var left = 1;
  for (var len = 1; len <= 15; len++) {
    left <<= 1;
    left -= h.counts[len];
    if (left < 0) return left;
  }
  final offs = List<int>.filled(16, 0);
  // offs[1] = 0; offs[len] = offs[len-1] + counts[len-1] for len >= 2
  for (var len = 2; len <= 15; len++) {
    offs[len] = offs[len - 1] + h.counts[len - 1];
  }
  for (var symbol = 0; symbol < lens.length; symbol++) {
    if (lens[symbol] != 0) h.symbols[offs[lens[symbol]]++] = symbol;
  }
  return left;
}

int _decode(_Bits b, _Huff h) {
  var code = 0;
  var first = 0;
  var index = 0;
  for (var len = 1; len <= 15; len++) {
    code |= b.getBit();
    final count = h.counts[len];
    if (code - first < count) {
      return h.symbols[index + (code - first)];
    }
    index += count;
    first = (first + count) << 1;
    code <<= 1;
  }
  return -1;
}

const _lenBase = [
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
  13,
  15,
  17,
  19,
  23,
  27,
  31,
  35,
  43,
  51,
  59,
  67,
  83,
  99,
  115,
  131,
  163,
  195,
  227,
  258,
];
const _lenExtra = [
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  1,
  1,
  1,
  1,
  2,
  2,
  2,
  2,
  3,
  3,
  3,
  3,
  4,
  4,
  4,
  4,
  5,
  5,
  5,
  5,
  0,
];
const _distBase = [
  1,
  2,
  3,
  4,
  5,
  7,
  9,
  13,
  17,
  25,
  33,
  49,
  65,
  97,
  129,
  193,
  257,
  385,
  513,
  769,
  1025,
  1537,
  2049,
  3073,
  4097,
  6145,
  8193,
  12289,
  16385,
  24577,
];
const _distExtra = [
  0,
  0,
  0,
  0,
  1,
  1,
  2,
  2,
  3,
  3,
  4,
  4,
  5,
  5,
  6,
  6,
  7,
  7,
  8,
  8,
  9,
  9,
  10,
  10,
  11,
  11,
  12,
  12,
  13,
  13,
];
const _clOrder = [
  16,
  17,
  18,
  0,
  8,
  7,
  9,
  6,
  10,
  5,
  11,
  4,
  12,
  3,
  13,
  2,
  14,
  1,
  15,
];

final _fixedLitLens = List<int>.generate(
  288,
  (i) => i < 144 ? 8 : (i < 256 ? 9 : (i < 280 ? 7 : 8)),
);
final _fixedDistLens = List<int>.filled(30, 5);
final _fixedLitTable = _Huff();
final _fixedDistTable = _Huff();
var _fixedInit = false;

void _initFixed() {
  if (_fixedInit) return;
  _construct(_fixedLitTable, _fixedLitLens);
  _construct(_fixedDistTable, _fixedDistLens);
  _fixedInit = true;
}

class InflateResult {
  InflateResult(this.out, this.consumed);
  final Uint8List out;
  final int consumed; // bytes of input used incl. 4-byte adler trailer
}

InflateResult inflateZlib(Uint8List d, int start) {
  // zlib header: 2 bytes (CMF/FLG). Raw deflate follows.
  final b = _Bits(d, start + 2);
  final out = <int>[];
  _initFixed();
  var lit = _fixedLitTable;
  var dist = _fixedDistTable;
  var finalBlock = false;
  while (!finalBlock) {
    finalBlock = b.getBit() != 0;
    final btype = b.getBits(2);
    if (btype == 0) {
      // stored block: align to byte boundary
      b.bitbuf = 0;
      b.bitcnt = 0;
      final len = d[b.pos] | (d[b.pos + 1] << 8);
      b.pos += 4;
      out.addAll(d.sublist(b.pos, b.pos + len));
      b.pos += len;
      continue;
    }
    if (btype == 1) {
      lit = _fixedLitTable;
      dist = _fixedDistTable;
    } else if (btype == 2) {
      final hlit = b.getBits(5) + 257;
      final hdist = b.getBits(5) + 1;
      final hclen = b.getBits(4) + 4;
      final clLens = List<int>.filled(19, 0);
      for (var i = 0; i < hclen; i++) {
        clLens[_clOrder[i]] = b.getBits(3);
      }
      final clTable = _Huff();
      _construct(clTable, clLens);
      final lens = List<int>.filled(hlit + hdist, 0);
      var i = 0;
      while (i < hlit + hdist) {
        final sym = _decode(b, clTable);
        if (sym < 0) throw const FormatException('bad code length symbol');
        if (sym < 16) {
          lens[i++] = sym;
        } else {
          var len = 0;
          var val = 0;
          if (sym == 16) {
            if (i == 0) throw const FormatException('no last length');
            len = 3 + b.getBits(2);
            val = lens[i - 1];
          } else if (sym == 17) {
            len = 3 + b.getBits(3);
            val = 0;
          } else {
            len = 11 + b.getBits(7);
            val = 0;
          }
          if (i + len > hlit + hdist)
            throw const FormatException('too many lengths');
          while (len-- > 0) {
            lens[i++] = val;
          }
        }
      }
      // build tables (incomplete dist table with 1 code is legal)
      lit = _Huff();
      final rc = _construct(lit, lens.sublist(0, hlit));
      if (rc < 0) throw const FormatException('over-subscribed lit lengths');
      dist = _Huff();
      final rd = _construct(dist, lens.sublist(hlit));
      if (rd < 0) throw const FormatException('over-subscribed dist lengths');
    } else {
      throw const FormatException('bad block type 3');
    }
    // decode one block
    for (;;) {
      final sym = _decode(b, lit);
      if (sym < 0) throw const FormatException('bad literal code');
      if (sym < 256) {
        out.add(sym);
      } else if (sym == 256) {
        break;
      } else {
        final s = sym - 257;
        if (s >= 29) throw const FormatException('bad length code');
        final len = _lenBase[s] + b.getBits(_lenExtra[s]);
        final ds = _decode(b, dist);
        if (ds < 0 || ds >= 30)
          throw const FormatException('bad distance code');
        final back = _distBase[ds] + b.getBits(_distExtra[ds]);
        if (back > out.length)
          throw const FormatException('distance too far back');
        var from = out.length - back;
        for (var n = 0; n < len; n++) {
          out.add(out[from++]);
        }
      }
    }
  }
  // zlib trailer: 4 bytes adler32 (ignored); consumed is relative to [start]
  final consumed = b.pos - start + 4;
  return InflateResult(Uint8List.fromList(out), consumed);
}

// ------------------------------------------------------------------- entries

class PackEntry {
  PackEntry(
    this.type,
    this.data,
    this.offset,
    this.compressedEnd, {
    this.deltaBaseOffset,
    this.deltaBaseSha,
  });
  final int type; // 1..4, 6=ofs-delta, 7=ref-delta
  final Uint8List data; // raw (maybe delta) data
  final int offset;
  final int compressedEnd; // offset just past the compressed stream
  final int? deltaBaseOffset;
  final String? deltaBaseSha;
}

class PackInfo {
  PackInfo(this.packName);
  final String packName;
}

const _typeNames = {1: 'commit', 2: 'tree', 3: 'blob', 4: 'tag'};

/// Scans a pack buffer sequentially, returning entries with raw data.
List<PackEntry> scanPackEntries(Uint8List d) {
  if (d.length < 12) return const [];
  final count = ByteData.sublistView(d).getUint32(8, Endian.big);
  final out = <PackEntry>[];
  var i = 12;
  for (var n = 0; n < count; n++) {
    final offset = i;
    var c = d[i++];
    final type = (c >> 4) & 7;
    var len = c & 15;
    var shift = 4;
    while (c & 0x80 != 0) {
      c = d[i++];
      len |= (c & 0x7F) << shift;
      shift += 7;
    }
    int? baseOff;
    String? baseSha;
    if (type == 6) {
      c = d[i++];
      var ofs = c & 0x7F;
      while (c & 0x80 != 0) {
        c = d[i++];
        ofs = ((ofs + 1) << 7) | (c & 0x7F);
      }
      baseOff = offset - ofs;
    } else if (type == 7) {
      baseSha = d
          .sublist(i, i + 20)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      i += 20;
    }
    final r = inflateZlib(d, i);
    if (r.out.length != len) {
      throw FormatException(
        'pack entry at $offset: expected $len bytes, got ${r.out.length}',
      );
    }
    i += r.consumed;
    out.add(
      PackEntry(
        type,
        r.out,
        offset,
        i,
        deltaBaseOffset: baseOff,
        deltaBaseSha: baseSha,
      ),
    );
  }
  return out;
}

/// Applies a git delta buffer to [base].
Uint8List applyDelta(Uint8List base, Uint8List delta) {
  var i = 0;
  int readVarint() {
    var c = delta[i++];
    var v = c & 0x7F;
    var shift = 7;
    while (c & 0x80 != 0) {
      c = delta[i++];
      v |= (c & 0x7F) << shift;
      shift += 7;
    }
    return v;
  }

  final baseSize = readVarint();
  if (baseSize != base.length)
    throw const FormatException('delta base size mismatch');
  final resultSize = readVarint();
  final out = BytesBuilder(copy: false);
  while (i < delta.length) {
    final c = delta[i++];
    if (c & 0x80 != 0) {
      var off = 0, len = 0;
      for (var b = 0; b < 4; b++) {
        if (c & (1 << b) != 0) off |= delta[i++] << (8 * b);
      }
      for (var b = 0; b < 3; b++) {
        if (c & (1 << (4 + b)) != 0) len |= delta[i++] << (8 * b);
      }
      if (len == 0) len = 0x10000;
      if (off + len > base.length)
        throw const FormatException('delta copy out of range');
      out.add(base.sublist(off, off + len));
    } else if (c != 0) {
      out.add(delta.sublist(i, i + c));
      i += c;
    } else {
      throw const FormatException('bad delta opcode 0');
    }
  }
  final res = out.takeBytes();
  if (res.length != resultSize)
    throw const FormatException('delta result size mismatch');
  return res;
}

// -------------------------------------------------------------------- reader

/// Random access to one pack (needs its .idx).
class PackReader {
  PackReader(this.gitDir, this.packName) {
    _idx = _loadIdx(File('$gitDir/objects/pack/$packName.idx'));
  }

  final String gitDir;
  final String packName;
  Map<String, int> _idx = {};
  Uint8List? _packCache;
  final Map<int, Uint8List> _resolved = {};

  ObjStore? _store;
  final List<PackReader> _others = [];

  /// Wires up fallback object sources for ref-deltas pointing outside.
  void attach(ObjStore store, List<PackReader> allPacks) {
    _store = store;
    _others
      ..clear()
      ..addAll(allPacks.where((p) => !identical(p, this)));
  }

  bool get hasIdx => _idx.isNotEmpty;

  Map<String, int> get idx => _idx;

  bool hasObject(String sha) => _idx.containsKey(sha);

  Uint8List _packBytes() =>
      _packCache ??= File('$gitDir/objects/pack/$packName.pack')
          .readAsBytesSync();

  Map<String, int> _loadIdx(File f) {
    if (!f.existsSync()) return {};
    final d = f.readAsBytesSync();
    if (d.length < 8 + 256 * 4 + 20) return {};
    final bd = ByteData.sublistView(d);
    if (d[0] == 0xFF && d[1] == 0x74 && d[2] == 0x4F && d[3] == 0x63) {
      if (bd.getUint32(4, Endian.big) != 2) return {};
      final n = bd.getUint32(8 + 255 * 4, Endian.big);
      final out = <String, int>{};
      final shaBase = 8 + 256 * 4;
      final crcBase = shaBase + n * 20;
      final offBase = crcBase + n * 4;
      final bigBase = offBase + n * 4;
      for (var i = 0; i < n; i++) {
        final sha = d
            .sublist(shaBase + i * 20, shaBase + i * 20 + 20)
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
        var off = bd.getUint32(offBase + i * 4, Endian.big);
        if (off & 0x80000000 != 0) {
          off = bd.getUint64(bigBase + (off & 0x7FFFFFFF) * 8, Endian.big);
        }
        out[sha] = off;
      }
      return out;
    }
    // idx v1
    final n = bd.getUint32(255 * 4, Endian.big);
    final out = <String, int>{};
    for (var i = 0; i < n; i++) {
      final base = 256 * 4 + i * 24;
      final sha = d
          .sublist(base, base + 20)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      out[sha] = bd.getUint32(base + 20, Endian.big);
    }
    return out;
  }

  PackEntry _entryAt(int offset, Uint8List pack) {
    var i = offset;
    var c = pack[i++];
    final type = (c >> 4) & 7;
    var len = c & 15;
    var shift = 4;
    while (c & 0x80 != 0) {
      c = pack[i++];
      len |= (c & 0x7F) << shift;
      shift += 7;
    }
    int? baseOff;
    String? baseSha;
    if (type == 6) {
      c = pack[i++];
      var ofs = c & 0x7F;
      while (c & 0x80 != 0) {
        c = pack[i++];
        ofs = ((ofs + 1) << 7) | (c & 0x7F);
      }
      baseOff = offset - ofs;
    } else if (type == 7) {
      baseSha = pack
          .sublist(i, i + 20)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      i += 20;
    }
    final r = inflateZlib(pack, i);
    if (r.out.length != len)
      throw FormatException('pack entry at $offset has wrong size');
    return PackEntry(
      type,
      r.out,
      offset,
      offset + r.consumed,
      deltaBaseOffset: baseOff,
      deltaBaseSha: baseSha,
    );
  }

  Uint8List readObject(String sha) {
    final off = _idx[sha];
    if (off == null) throw StateError('object $sha not in pack $packName');
    return _readAtOffset(off, _packBytes());
  }

  String objectTypeOf(String sha) {
    final off = _idx[sha];
    if (off == null) throw StateError('object $sha not in pack');
    return _typeNames[_headerTypeAt(off, _packBytes())]!;
  }

  Uint8List _readAtOffset(int offset, Uint8List pack) {
    final cached = _resolved[offset];
    if (cached != null) return cached;
    var e = _entryAt(offset, pack);
    var data = e.data;
    var type = e.type;
    var guard = 0;
    while (type == 6 || type == 7) {
      if (++guard > 1000) throw const FormatException('delta chain too deep');
      Uint8List? baseData;
      int? baseType;
      if (type == 6) {
        baseData = _readAtOffset(e.deltaBaseOffset!, pack);
        baseType = _headerTypeAt(e.deltaBaseOffset!, pack);
      } else {
        final sha = e.deltaBaseSha!;
        baseData = _readObjectAnywhere(sha);
        if (baseData == null) throw FormatException('missing delta base $sha');
        final t = _typeOfAnywhere(sha);
        if (t == null) throw FormatException('missing delta base type $sha');
        baseType = t;
      }

      data = applyDelta(baseData, data);
      type = baseType;
    }
    _resolved[offset] = data;
    return data;
  }

  int _headerTypeAt(int offset, Uint8List pack) {
    var e = _entryAt(offset, pack);
    var t = e.type;
    var guard = 0;
    while (t == 6 || t == 7) {
      if (++guard > 1000) return 3;
      if (t == 6) {
        e = _entryAt(e.deltaBaseOffset!, pack);
        t = e.type;
      } else {
        return _typeOfAnywhere(e.deltaBaseSha!) ?? 3;
      }
    }
    return t;
  }

  Uint8List? _readObjectAnywhere(String sha) {
    final off = _idx[sha];
    if (off != null) return _readAtOffset(off, _packBytes());
    final o = _store?.readLoose(sha);
    if (o != null) return o.data;
    for (final p in _others) {
      if (p.hasObject(sha)) return p.readObject(sha);
    }
    return null;
  }

  int? _typeOfAnywhere(String sha) {
    const nums = {'commit': 1, 'tree': 2, 'blob': 3, 'tag': 4};
    final off = _idx[sha];
    if (off != null) return _headerTypeAt(off, _packBytes());
    final o = _store?.readLoose(sha);
    if (o != null) return nums[o.type];
    for (final p in _others) {
      if (p.hasObject(sha)) return p._headerTypeAt(p.idx[sha]!, p._packBytes());
    }
    return null;
  }
}

// -------------------------------------------------------------------- writer

class _RollingCrc {
  int _crc = 0xFFFFFFFF;
  void add(List<int> data) {
    var c = _crc;
    for (final b in data) {
      c ^= b;
      for (var i = 0; i < 8; i++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1);
      }
    }
    _crc = c;
  }

  int get value => (_crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

/// Builds pack files (v2, no deltas) + .idx v2.
class PackWriter {
  PackWriter(this.gitDir);

  final String gitDir;

  String get _packDir => '$gitDir/objects/pack';

  /// Writes [objects] into a fresh pack, returns the pack base name.
  String write(List<GitObject> objects) {
    final body = BytesBuilder(copy: false);
    final header = ByteData(12);
    header.setUint32(0, 0x5041434b, Endian.big);
    header.setUint32(4, 2, Endian.big);
    header.setUint32(8, objects.length, Endian.big);
    body.add(header.buffer.asUint8List());

    final offsets = <String, int>{};
    final crcs = <String, int>{};
    final shas = <String>[];
    const nums = {'commit': 1, 'tree': 2, 'blob': 3, 'tag': 4};
    for (final o in objects) {
      final sha = o.sha;
      shas.add(sha);
      final entryStart = body.length;
      final typeNum = nums[o.type]!;
      var size = o.data.length;
      var b = (typeNum << 4) | (size & 0xF);
      size >>= 4;
      final head = <int>[b | (size > 0 ? 0x80 : 0)];
      while (size > 0) {
        b = size & 0x7F;
        size >>= 7;
        head.add(b | (size > 0 ? 0x80 : 0));
      }
      body.add(head);
      final compressed = ZLibEncoder(level: 6).convert(o.data);
      body.add(compressed);
      offsets[sha] = entryStart;
      final rc = _RollingCrc();
      rc.add(head);
      rc.add(compressed);
      crcs[sha] = rc.value;
    }
    final bodyBytes = body.takeBytes();
    final packHash = crypto.sha1.convert(bodyBytes).toString();
    final packBytes = Uint8List.fromList([
      ...bodyBytes,
      ..._shaBytes(packHash),
    ]);
    final name = 'pack-$packHash';
    Directory(_packDir).createSync(recursive: true);
    File('$_packDir/$name.pack').writeAsBytesSync(packBytes, flush: true);
    _writeIdx(name, packHash, shas, offsets, crcs);
    return name;
  }

  void _writeIdx(
    String name,
    String packHash,
    List<String> shas,
    Map<String, int> offsets,
    Map<String, int> crcs,
  ) {
    shas.sort();
    final fb = BytesBuilder(copy: false);
    final head = ByteData(8 + 256 * 4);
    head.setUint32(0, 0xFF744F63, Endian.big);
    head.setUint32(4, 2, Endian.big);
    for (var i = 0; i < 256; i++) {
      var n = 0;
      for (final s in shas) {
        if (int.parse(s.substring(0, 2), radix: 16) <= i) n++;
      }
      head.setUint32(8 + i * 4, n, Endian.big);
    }
    fb.add(head.buffer.asUint8List());
    for (final s in shas) {
      fb.add(_shaBytes(s));
    }
    for (final s in shas) {
      final cb = ByteData(4)..setUint32(0, crcs[s] ?? 0, Endian.big);
      fb.add(cb.buffer.asUint8List());
    }
    var anyBig = false;
    final offs = <int>[];
    for (final s in shas) {
      final o = offsets[s]!;
      if (o >= 0x80000000) anyBig = true;
      offs.add(o);
    }
    for (final o in offs) {
      final ob = ByteData(4)
        ..setUint32(0, o >= 0x80000000 ? 0x80000000 : o, Endian.big);
      fb.add(ob.buffer.asUint8List());
    }
    if (anyBig) {
      for (final o in offs) {
        if (o >= 0x80000000) {
          final ob = ByteData(8)..setUint64(0, o, Endian.big);
          fb.add(ob.buffer.asUint8List());
        }
      }
    }
    fb.add(_shaBytes(packHash));
    final idxBody = fb.takeBytes();
    final idxHash = crypto.sha1.convert(idxBody).toString();
    File('$_packDir/$name.idx')
        .writeAsBytesSync([...idxBody, ..._shaBytes(idxHash)], flush: true);
  }

  static List<int> _shaBytes(String s) {
    final out = <int>[];
    for (var i = 0; i < s.length; i += 2) {
      out.add(int.parse(s.substring(i, i + 2), radix: 16));
    }
    return out;
  }
}

/// Takes a received pack buffer, resolves all entries (incl. deltas), writes
/// the original bytes + a matching .idx. [externalBase] resolves ref-delta
/// bases that live outside the pack (thin packs). Returns the pack name or
/// null for an empty pack.
String? indexPack(
  String gitDir,
  Uint8List packBytes, {
  Uint8List? Function(String sha)? externalBase,
  String? Function(String sha)? externalType,
}) {
  if (packBytes.length < 12) return null;
  if (packBytes[0] != 0x50 ||
      packBytes[1] != 0x41 ||
      packBytes[2] != 0x43 ||
      packBytes[3] != 0x4B) {
    throw const FormatException('not a PACK buffer');
  }
  final entries = scanPackEntries(packBytes);
  if (entries.isEmpty) return null;
  final byOffset = <int, PackEntry>{for (final e in entries) e.offset: e};
  final resolved = <int, (int, Uint8List)>{};
  final entryBySha = <String, PackEntry>{};

  String shaOf(PackEntry e, (int, Uint8List) r) {
    const names = {1: 'commit', 2: 'tree', 3: 'blob', 4: 'tag'};
    final h = ascii.encode('${names[r.$1]} ${r.$2.length}\x00');
    return crypto.sha1.convert(Uint8List.fromList([...h, ...r.$2])).toString();
  }

  (int, Uint8List) resolve(PackEntry e) {
    final r = resolved[e.offset];
    if (r != null) return r;
    var type = e.type;
    var data = e.data;
    if (type == 6 || type == 7) {
      PackEntry base;
      if (type == 6) {
        final b = byOffset[e.deltaBaseOffset!];
        if (b == null)
          throw FormatException('bad ofs-delta base ${e.deltaBaseOffset}');
        base = b;
      } else {
        var b = entryBySha[e.deltaBaseSha!];
        if (b == null) {
          // base may be an earlier entry not resolved yet
          for (final cand in entries) {
            final rr = resolve(cand);
            final s = shaOf(cand, rr);
            entryBySha.putIfAbsent(s, () => cand);
            if (s == e.deltaBaseSha) {
              b = cand;
              break;
            }
          }
        }
        if (b == null) {
          if (externalBase == null) {
            throw FormatException(
              'thin pack base ${e.deltaBaseSha} with no resolver',
            );
          }
          final bd = externalBase(e.deltaBaseSha!);
          if (bd == null)
            throw FormatException('missing thin base ${e.deltaBaseSha}');
          final t = externalType?.call(e.deltaBaseSha!);
          const nums = {'commit': 1, 'tree': 2, 'blob': 3, 'tag': 4};
          data = applyDelta(bd, data);
          type = nums[t ?? 'blob']!;
          final res = (type, data);
          resolved[e.offset] = res;
          return res;
        }
        base = b;
      }
      final br = resolve(base);
      data = applyDelta(br.$2, data);
      type = br.$1;
    }
    final res = (type, data);
    resolved[e.offset] = res;
    return res;
  }

  final offsets = <String, int>{};
  final crcs = <String, int>{};
  final shas = <String>[];
  for (final e in entries) {
    final r = resolve(e);
    final sha = shaOf(e, r);
    entryBySha.putIfAbsent(sha, () => e);
    offsets[sha] = e.offset;
    shas.add(sha);
    final rc = _RollingCrc()..add(packBytes.sublist(e.offset, e.compressedEnd));
    crcs[sha] = rc.value;
  }
  // The pack's own checksum covers everything except its 20-byte trailer.
  final body = packBytes.sublist(0, packBytes.length - 20);
  var packHash = crypto.sha1.convert(body).toString();
  final trailer = packBytes
      .sublist(packBytes.length - 20)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  if (trailer != packHash) {
    // Some servers append extra bytes after the trailer; scan back for it.
    packHash = trailer;
  }
  final name = 'pack-$packHash';
  final dir = Directory('$gitDir/objects/pack');
  dir.createSync(recursive: true);
  File('${dir.path}/$name.pack').writeAsBytesSync(packBytes, flush: true);
  PackWriter(gitDir)._writeIdx(name, packHash, shas, offsets, crcs);
  return name;
}
