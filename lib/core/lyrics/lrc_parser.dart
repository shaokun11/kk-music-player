import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/enough_convert.dart';

class WordTiming {
  final Duration time;
  final String text;

  const WordTiming({required this.time, required this.text});
}

class LyricLine {
  final Duration time;
  final String text;
  final String? translation;
  final List<WordTiming> words;

  const LyricLine({
    required this.time,
    required this.text,
    this.translation,
    this.words = const [],
  });

  bool get isEmpty =>
      text.trim().isEmpty && (translation?.trim().isEmpty ?? true);
}

class ParsedLyrics {
  final List<LyricLine> lines;
  final String? title;
  final String? artist;
  final String? album;
  final String source;
  final bool isSynced;

  const ParsedLyrics({
    required this.lines,
    required this.source,
    this.title,
    this.artist,
    this.album,
    this.isSynced = true,
  });

  bool get isEmpty => lines.isEmpty;

  int indexAt(Duration position) {
    if (lines.isEmpty) return -1;
    var low = 0;
    var high = lines.length - 1;
    var result = -1;
    while (low <= high) {
      final mid = (low + high) ~/ 2;
      if (lines[mid].time.compareTo(position) <= 0) {
        result = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }
}

final _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final _metaTag = RegExp(
  r'\[(ti|ar|al|by|offset|re|ve):([^\]]*)\]',
  caseSensitive: false,
);
final _wordTag = RegExp(r'<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>');

ParsedLyrics parseLrc(String raw, {String source = 'file'}) {
  final entries = <_RawLine>[];
  String? title;
  String? artist;
  String? album;
  var offsetMs = 0;

  for (final rawLine in raw.split(RegExp(r'\r\n|\r|\n'))) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;

    for (final match in _metaTag.allMatches(line)) {
      final key = match.group(1)!.toLowerCase();
      final value = (match.group(2) ?? '').trim();
      switch (key) {
        case 'ti':
          title = value;
        case 'ar':
          artist = value;
        case 'al':
          album = value;
        case 'offset':
          offsetMs = int.tryParse(value.replaceAll('+', '')) ?? 0;
      }
    }
    line = line.replaceAll(_metaTag, '').trim();
    if (line.isEmpty) continue;

    final timeMatches = _timeTag.allMatches(line).toList();
    if (timeMatches.isEmpty) continue;

    final text = line.replaceAll(_timeTag, '').trim();
    final displayText = _stripWordTags(text);
    final words = _parseWords(text);
    if (displayText.isEmpty && words.isEmpty) continue;

    for (final match in timeMatches) {
      final minutes = int.parse(match.group(1)!);
      final seconds = int.parse(match.group(2)!);
      final fraction = match.group(3);
      var millis = 0;
      if (fraction != null) {
        millis = fraction.length == 1
            ? int.parse(fraction) * 100
            : int.parse(fraction.padRight(3, '0').substring(0, 3));
      }
      final time = Duration(
        minutes: minutes,
        seconds: seconds,
        milliseconds: millis + offsetMs,
      );
      entries.add(_RawLine(time, displayText, words));
    }
  }

  if (entries.isEmpty) {
    final plain = <LyricLine>[];
    for (final rawLine in raw.split(RegExp(r'\r\n|\r|\n'))) {
      final text = rawLine.trim();
      if (text.isEmpty) continue;
      if (_metaTag.hasMatch(text) && _timeTag.allMatches(text).isEmpty) {
        continue;
      }
      plain.add(LyricLine(time: Duration.zero, text: text));
    }
    return ParsedLyrics(
      lines: plain,
      source: source,
      title: title,
      artist: artist,
      album: album,
      isSynced: false,
    );
  }

  entries.sort((a, b) => a.time.compareTo(b.time));

  final lines = <LyricLine>[];
  for (final entry in entries) {
    if (lines.isNotEmpty && lines.last.time == entry.time) {
      final previous = lines.removeLast();
      if (previous.translation == null && previous.text != entry.text) {
        lines.add(
          LyricLine(
            time: previous.time,
            text: previous.text,
            translation: entry.text,
            words: previous.words,
          ),
        );
      } else {
        lines.add(previous);
        lines.add(
          LyricLine(time: entry.time, text: entry.text, words: entry.words),
        );
      }
      continue;
    }
    lines.add(
      LyricLine(time: entry.time, text: entry.text, words: entry.words),
    );
  }

  final cleaned = lines.where((line) => !line.isEmpty).toList();

  return ParsedLyrics(
    lines: cleaned,
    source: source,
    title: title,
    artist: artist,
    album: album,
    isSynced: cleaned.isNotEmpty,
  );
}

String _stripWordTags(String text) => text.replaceAll(_wordTag, '').trim();

List<WordTiming> _parseWords(String text) {
  if (!text.contains('<')) return const [];
  final matches = _wordTag.allMatches(text).toList();
  if (matches.isEmpty) return const [];
  final words = <WordTiming>[];
  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final end = i + 1 < matches.length ? matches[i + 1].start : text.length;
    final wordText = text.substring(match.end, end).trim();
    if (wordText.isEmpty) continue;
    final minutes = int.parse(match.group(1)!);
    final seconds = int.parse(match.group(2)!);
    final fraction = match.group(3);
    var millis = 0;
    if (fraction != null) {
      millis = fraction.length == 1
          ? int.parse(fraction) * 100
          : int.parse(fraction.padRight(3, '0').substring(0, 3));
    }
    words.add(
      WordTiming(
        time: Duration(
          minutes: minutes,
          seconds: seconds,
          milliseconds: millis,
        ),
        text: wordText,
      ),
    );
  }
  return words;
}

class _RawLine {
  final Duration time;
  final String text;
  final List<WordTiming> words;

  const _RawLine(this.time, this.text, this.words);
}

/// 歌词字节解码：UTF-8(BOM) → UTF-16LE/BE → GB18030 回退。
String decodeLyricBytes(Uint8List bytes) {
  if (bytes.isEmpty) return '';
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes, littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes, littleEndian: false);
  }
  try {
    return utf8.decode(bytes);
  } catch (_) {
    // fallthrough
  }
  try {
    return const GbkCodec(allowInvalid: true).decode(bytes);
  } catch (_) {
    // fallthrough
  }
  return latin1.decode(bytes, allowInvalid: true);
}

String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
  final codeUnits = <int>[];
  for (var i = 2; i + 1 < bytes.length; i += 2) {
    codeUnits.add(
      littleEndian
          ? bytes[i] | (bytes[i + 1] << 8)
          : (bytes[i] << 8) | bytes[i + 1],
    );
  }
  return String.fromCharCodes(codeUnits);
}

/// 从音频文件字节中提取内嵌歌词（ID3v2 USLT / FLAC VorbisComment）。
String? extractEmbeddedLyrics(Uint8List bytes) {
  if (bytes.length < 4) return null;
  if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
    return _extractId3Lyrics(bytes);
  }
  if (bytes[0] == 0x66 &&
      bytes[1] == 0x4C &&
      bytes[2] == 0x61 &&
      bytes[3] == 0x43) {
    return _extractFlacLyrics(bytes);
  }
  return null;
}

int _syncsafe(Uint8List bytes, int offset) =>
    ((bytes[offset] & 0x7F) << 21) |
    ((bytes[offset + 1] & 0x7F) << 14) |
    ((bytes[offset + 2] & 0x7F) << 7) |
    (bytes[offset + 3] & 0x7F);

String? _extractId3Lyrics(Uint8List bytes) {
  if (bytes.length < 10) return null;
  final version = bytes[3];
  final size = _syncsafe(bytes, 6);
  final end = _min(10 + size, bytes.length);
  var offset = 10;

  while (offset + 10 <= end) {
    final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    if (!RegExp(r'^[A-Z0-9]{4}$').hasMatch(id)) break;

    var frameSize = 0;
    if (version == 4) {
      frameSize = _syncsafe(bytes, offset + 4);
    } else {
      frameSize =
          (bytes[offset + 4] << 24) |
          (bytes[offset + 5] << 16) |
          (bytes[offset + 6] << 8) |
          bytes[offset + 7];
    }
    final flags = (bytes[offset + 8] << 8) | bytes[offset + 9];
    var dataStart = offset + 10;
    if (version == 4 && (flags & 0x40) != 0) dataStart += 4;
    if (frameSize <= 0 || dataStart + frameSize > bytes.length) break;

    if (id == 'USLT' || id == 'TXXX') {
      final data = bytes.sublist(dataStart, dataStart + frameSize);
      final text = id == 'USLT' ? _parseUslt(data) : _parseTxxx(data);
      if (text != null && text.trim().isNotEmpty) return text;
    }

    offset = dataStart + frameSize;
  }
  return null;
}

String? _parseTxxx(Uint8List data) {
  if (data.length < 2) return null;
  final encoding = data[0];
  final isWide = encoding == 1 || encoding == 2;
  var index = 1;
  if (isWide) {
    while (index + 1 < data.length &&
        !(data[index] == 0 && data[index + 1] == 0)) {
      index += 2;
    }
    index += 2;
  } else {
    while (index < data.length && data[index] != 0) {
      index += 1;
    }
    index += 1;
  }
  final descriptionEnd = index - (isWide ? 2 : 1);
  if (descriptionEnd <= 1 || index >= data.length) return null;
  final description = _decodeText(data.sublist(1, descriptionEnd), encoding);
  final upper = description.trim().toUpperCase();
  if (!upper.contains('LYRIC') && upper != 'USLT') return null;
  return _decodeText(data.sublist(index), encoding);
}

String? _parseUslt(Uint8List data) {
  if (data.length < 5) return null;
  final encoding = data[0];
  var index = 4; // 1 byte encoding + 3 bytes language
  if (encoding == 1 || encoding == 2) {
    while (index + 1 < data.length &&
        !(data[index] == 0 && data[index + 1] == 0)) {
      index += 2;
    }
    index += 2;
  } else {
    while (index < data.length && data[index] != 0) {
      index += 1;
    }
    index += 1;
  }
  if (index >= data.length) return null;
  final textBytes = data.sublist(index);
  return _decodeText(textBytes, encoding);
}

String _decodeText(Uint8List bytes, int encoding) {
  try {
    switch (encoding) {
      case 0:
        return latin1.decode(bytes, allowInvalid: true);
      case 1:
        if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
          return _decodeUtf16(bytes, littleEndian: true);
        }
        if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
          return _decodeUtf16(bytes, littleEndian: false);
        }
        return _decodeUtf16(bytes, littleEndian: true);
      case 2:
        return _decodeUtf16(bytes, littleEndian: false);
      default:
        return utf8.decode(bytes, allowMalformed: true);
    }
  } catch (_) {
    return utf8.decode(bytes, allowMalformed: true);
  }
}

String? _extractFlacLyrics(Uint8List bytes) {
  var offset = 4;
  while (offset + 4 <= bytes.length) {
    final header = bytes[offset];
    final isLast = (header & 0x80) != 0;
    final blockType = header & 0x7F;
    final length =
        (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
    offset += 4;
    final blockEnd = _min(offset + length, bytes.length);
    if (blockType == 4) {
      final text = _parseVorbisComments(bytes.sublist(offset, blockEnd));
      if (text != null && text.trim().isNotEmpty) return text;
    }
    offset = blockEnd;
    if (isLast) break;
  }
  return null;
}

String? _parseVorbisComments(Uint8List data) {
  if (data.length < 8) return null;
  final vendorLength = _readInt32LE(data, 0);
  var offset = 4 + vendorLength;
  if (offset + 4 > data.length) return null;
  final count = _readInt32LE(data, offset);
  offset += 4;

  for (var i = 0; i < count && offset + 4 <= data.length; i++) {
    final length = _readInt32LE(data, offset);
    offset += 4;
    if (length < 0 || offset + length > data.length) break;
    final entry = utf8.decode(
      data.sublist(offset, offset + length),
      allowMalformed: true,
    );
    offset += length;
    final separator = entry.indexOf('=');
    if (separator <= 0) continue;
    final key = entry.substring(0, separator).toUpperCase();
    final value = entry.substring(separator + 1);
    if (key == 'LYRICS' || key == 'UNSYNCEDLYRICS' || key == 'LYRIC') {
      return value;
    }
  }
  return null;
}

int _readInt32LE(Uint8List bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

int _min(int a, int b) => a < b ? a : b;
