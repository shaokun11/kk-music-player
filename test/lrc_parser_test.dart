import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/core/lyrics/lrc_parser.dart';

void main() {
  group('parseLrc', () {
    test('解析基本时间戳与歌词', () {
      final lyrics = parseLrc('[00:01.50]你好\n[00:03.20]世界');
      expect(lyrics.isSynced, isTrue);
      expect(lyrics.lines, hasLength(2));
      expect(lyrics.lines.first.time, const Duration(milliseconds: 1500));
      expect(lyrics.lines.first.text, '你好');
      expect(lyrics.lines.last.time, const Duration(milliseconds: 3200));
    });

    test('支持一行多时间戳', () {
      final lyrics = parseLrc('[00:10.00][00:20.00]副歌');
      expect(lyrics.lines, hasLength(2));
      expect(lyrics.lines[0].time, const Duration(seconds: 10));
      expect(lyrics.lines[1].time, const Duration(seconds: 20));
    });

    test('支持 offset 元数据', () {
      final lyrics = parseLrc('[offset:500]\n[00:10.00]歌词');
      expect(lyrics.lines.single.time, const Duration(milliseconds: 10500));
    });

    test('同时间戳的双语行合并为译文', () {
      final lyrics = parseLrc('[00:05.00]Hello\n[00:05.00]你好');
      expect(lyrics.lines, hasLength(1));
      expect(lyrics.lines.single.text, 'Hello');
      expect(lyrics.lines.single.translation, '你好');
    });

    test('解析增强型 LRC 的词级时间', () {
      final lyrics = parseLrc('[00:01.00]<00:01.00>你 <00:01.50>好');
      expect(lyrics.lines.single.words, hasLength(2));
      expect(lyrics.lines.single.words.first.text, '你');
      expect(lyrics.lines.single.text, '你 好');
    });

    test('无时间戳的纯歌词按非同步处理', () {
      final lyrics = parseLrc('第一行\n第二行', source: 'lrclib');
      expect(lyrics.isSynced, isFalse);
      expect(lyrics.lines, hasLength(2));
    });

    test('indexAt 返回当前行', () {
      final lyrics = parseLrc('[00:01.00]一\n[00:05.00]二\n[00:09.00]三');
      expect(lyrics.indexAt(Duration.zero), -1);
      expect(lyrics.indexAt(const Duration(seconds: 1)), 0);
      expect(lyrics.indexAt(const Duration(seconds: 6)), 1);
      expect(lyrics.indexAt(const Duration(seconds: 99)), 2);
    });
  });

  group('decodeLyricBytes', () {
    test('UTF-8 BOM', () {
      final bytes = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('你好'),
      ]);
      expect(decodeLyricBytes(bytes), '你好');
    });

    test('GBK 回退', () {
      final bytes = Uint8List.fromList([0xC4, 0xE3, 0xBA, 0xC3]); // 你好 in GBK
      expect(decodeLyricBytes(bytes), '你好');
    });

    test('UTF-16LE', () {
      final bytes = Uint8List.fromList([
        0xFF,
        0xFE,
        0x60,
        0x4F,
        0x7D,
        0x59,
      ]); // 你好
      expect(decodeLyricBytes(bytes), '你好');
    });
  });

  group('extractEmbeddedLyrics', () {
    test('非音频字节返回 null', () {
      expect(extractEmbeddedLyrics(Uint8List.fromList([1, 2, 3, 4])), isNull);
    });
  });
}
