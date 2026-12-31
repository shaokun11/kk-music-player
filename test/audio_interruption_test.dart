import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/core/audio/audio_interruption.dart';

/// 可模拟"音频会话激活失败"的播放器：just_audio 在这种情况下会把 playing 置回 false。
class _FakePlayer implements InterruptiblePlayer {
  _FakePlayer({this.playFailsOnce = false});

  final bool playFailsOnce;

  @override
  bool playing = true;
  int playCount = 0;
  int pauseCount = 0;

  @override
  Future<void> play() async {
    playCount++;
    playing = true;
    if (playFailsOnce && playCount == 1) {
      await Future<void>.delayed(Duration.zero);
      playing = false;
    }
  }

  @override
  Future<void> pause() async {
    pauseCount++;
    playing = false;
  }
}

final _beginPause = AudioInterruptionEvent(true, AudioInterruptionType.pause);
final _endPause = AudioInterruptionEvent(false, AudioInterruptionType.pause);
final _beginUnknown = AudioInterruptionEvent(
  true,
  AudioInterruptionType.unknown,
);
final _beginDuck = AudioInterruptionEvent(true, AudioInterruptionType.duck);
final _endDuck = AudioInterruptionEvent(false, AudioInterruptionType.duck);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AudioInterruptionController.channelName);
  late _FakePlayer player;
  late StreamController<AudioInterruptionEvent> interruptions;
  late StreamController<void> noisy;
  late List<String> nativeCalls;
  late AudioInterruptionController controller;

  Future<void> settle([int turns = 4]) async {
    for (var i = 0; i < turns; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// 模拟原生层观察到打断方停止播放。
  Future<void> interrupterStopped() async {
    final delivered = Completer<void>();
    ServicesBinding.instance.channelBuffers.push(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onInterrupterStopped'),
      ),
      (_) => delivered.complete(),
    );
    await delivered.future;
    await settle();
  }

  setUp(() async {
    player = _FakePlayer();
    interruptions = StreamController<AudioInterruptionEvent>.broadcast();
    noisy = StreamController<void>.broadcast();
    nativeCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          nativeCalls.add(call.method);
          return true;
        });
    controller = AudioInterruptionController.custom(
      player,
      interruptions.stream,
      noisy.stream,
      channel: channel,
    );
    await controller.start();
  });

  tearDown(() async {
    await controller.dispose();
    await interruptions.close();
    await noisy.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('临时失焦', () {
    test('暂停后收到恢复事件即续播，不依赖原生层', () async {
      interruptions.add(_beginPause);
      await settle();
      expect(player.playing, isFalse);
      expect(player.pauseCount, 1);
      expect(nativeCalls, isEmpty);

      interruptions.add(_endPause);
      await settle();
      expect(player.playing, isTrue);
      expect(player.playCount, 1);
    });

    test('打断开始时未在播放则不做任何事', () async {
      player.playing = false;
      interruptions.add(_beginPause);
      await settle();
      expect(player.pauseCount, 0);
      expect(nativeCalls, isEmpty);

      interruptions.add(_endPause);
      await settle();
      expect(player.playing, isFalse);
      expect(player.playCount, 0);
    });
  });

  group('永久失焦', () {
    test('暂停并请原生层观察，打断方停止后续播', () async {
      interruptions.add(_beginUnknown);
      await settle();
      expect(player.playing, isFalse);
      expect(nativeCalls, ['armResumeWatcher']);

      await interrupterStopped();
      expect(player.playing, isTrue);
      expect(player.playCount, 1);
      expect(nativeCalls, contains('disarmResumeWatcher'));
    });

    test('用户手动暂停后不再自动续播', () async {
      interruptions.add(_beginUnknown);
      await settle();
      await controller.onUserAction();
      expect(nativeCalls, ['armResumeWatcher', 'disarmResumeWatcher']);

      await interrupterStopped();
      expect(player.playing, isFalse);
      expect(player.playCount, 0);
    });

    test('首次激活失败时稍后重试一次', () async {
      final flaky = _FakePlayer(playFailsOnce: true);
      final retryController = AudioInterruptionController.custom(
        flaky,
        interruptions.stream,
        noisy.stream,
        channel: channel,
      );
      addTearDown(retryController.dispose);
      await retryController.start();
      interruptions.add(_beginUnknown);
      await settle();
      expect(nativeCalls, contains('armResumeWatcher'));

      await interrupterStopped();
      // _tryPlay 轮询 6 × 50ms 后判定失败，再等 400ms 重试
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(flaky.playing, isTrue);
      expect(flaky.playCount, 2);
    });
  });

  group('其它打断类型', () {
    test('duck 不暂停、不续播', () async {
      interruptions.add(_beginDuck);
      await settle();
      expect(player.playing, isTrue);
      expect(player.pauseCount, 0);

      interruptions.add(_endDuck);
      await settle();
      expect(player.playCount, 0);
    });

    test('拔出耳机：暂停且之后的原生通知也不会续播', () async {
      noisy.add(null);
      await settle();
      expect(player.playing, isFalse);

      await interrupterStopped();
      interruptions.add(_endPause);
      await settle();
      expect(player.playing, isFalse);
      expect(player.playCount, 0);
    });

    test('打断结束事件类型未知时不续播', () async {
      interruptions.add(_beginPause);
      await settle();
      interruptions.add(
        AudioInterruptionEvent(false, AudioInterruptionType.unknown),
      );
      await settle();
      expect(player.playing, isFalse);
      expect(player.playCount, 0);
    });
  });
}
