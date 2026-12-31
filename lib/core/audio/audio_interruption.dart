import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

/// 续播逻辑操作播放器所需的最小接口，便于在不依赖平台通道的情况下测试打断逻辑。
abstract class InterruptiblePlayer {
  bool get playing;
  Future<void> play();
  Future<void> pause();
}

class _JustAudioPlayer implements InterruptiblePlayer {
  _JustAudioPlayer(this._player);

  final AudioPlayer _player;

  @override
  bool get playing => _player.playing;

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();
}

/// 接管音频打断处理（播放器需以 `AudioPlayer(handleInterruptions: false)` 创建）。
///
/// 为什么不用 just_audio 内置逻辑：内置逻辑只在收到"打断结束"事件时续播，这在临时失焦
/// （来电、导航播报等申请 TRANSIENT 焦点）下没问题，但微信语音 / 通话等以 GAIN 申请焦点的
/// 应用会让我们收到**永久失焦**（AUDIOFOCUS_LOSS）。系统在派发永久失焦时会直接把当前应用
/// 移出焦点栈，audio_session 收到后也会放弃焦点请求，于是打断方结束后系统不会再回传
/// AUDIOFOCUS_GAIN，内置的续播永远不会触发。
///
/// 处理策略：
/// - 临时失焦：暂停，收到恢复事件后续播，与内置逻辑一致。
/// - 永久失焦：暂停后通知原生层（Android 端 `AudioFocusResumeWatcher`）观察其它应用的
///   播放状态；只有**确认打断方真的播放过声音且已经停止**才回调续播。像打开微信 / 地图
///   这种只抢焦点不出声的情况，音乐保持暂停（否则在没有焦点的情况下续播会被系统淡出，
///   表现为"在播放却无声"）。
/// - 拔出耳机（becoming noisy）：暂停且不续播。
/// - 用户手动播放 / 暂停 / 停止（[onUserAction]）：取消待续播状态。
///
/// 续播前会真实地重新申请一次音频焦点：Android 15+ 禁止后台且无前台服务的应用申请焦点，
/// 没有焦点的后台播放会被系统静音；拿不到焦点就保持暂停，绝不"在播放却无声"。
/// 配合 [keepForegroundWhilePaused] 在 15+ 上暂停期间保持前台服务，续播才能有声。
class AudioInterruptionController {
  static const channelName = 'kk_music/audio_focus';

  /// 以 just_audio 播放器构造，打断事件来自 audio_session。
  AudioInterruptionController(AudioPlayer player, {MethodChannel? channel})
    : this.custom(_JustAudioPlayer(player), null, null, channel: channel);

  /// 直接指定播放器与事件源，供测试或自定义会话使用；事件源为 null 时取自 audio_session。
  @visibleForTesting
  AudioInterruptionController.custom(
    this._player,
    this._interruptionEvents,
    this._becomingNoisyEvents, {
    MethodChannel? channel,
    Future<bool> Function()? ensureFocus,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _ensureFocusOverride = ensureFocus;

  final InterruptiblePlayer _player;
  final Stream<AudioInterruptionEvent>? _interruptionEvents;
  final Stream<void>? _becomingNoisyEvents;
  final MethodChannel _channel;
  final Future<bool> Function()? _ensureFocusOverride;

  AudioSession? _session;

  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _noisySub;

  /// 因打断而暂停、等待恢复时为 true。
  bool _wantsResume = false;
  bool _watcherArmed = false;

  /// 最近一次同步给原生层的播放状态。
  bool _lastReportedPlaying = false;

  /// 用户每次主动操作都会递增，用于让进行中的续播重试作废。
  int _userActionEpoch = 0;

  /// 开始监听打断事件。需在 audio_session 配置完成后调用。
  Future<void> start() async {
    _channel.setMethodCallHandler(_onNativeCall);
    if (_interruptionSub != null) return;
    Stream<AudioInterruptionEvent> interruptions;
    Stream<void> noisy;
    final events = _interruptionEvents;
    final noisyEvents = _becomingNoisyEvents;
    if (events != null && noisyEvents != null) {
      interruptions = events;
      noisy = noisyEvents;
    } else {
      final session = await AudioSession.instance;
      _session = session;
      interruptions = session.interruptionEventStream;
      noisy = session.becomingNoisyEventStream;
    }
    _interruptionSub = interruptions.listen(_onInterruption);
    _noisySub = noisy.listen((_) => _onBecomingNoisy());
  }

  Future<void> dispose() async {
    await _interruptionSub?.cancel();
    await _noisySub?.cancel();
    _interruptionSub = null;
    _noisySub = null;
    await _disarm();
  }

  Future<void> _onInterruption(AudioInterruptionEvent event) async {
    if (event.begin) {
      switch (event.type) {
        case AudioInterruptionType.pause:
        case AudioInterruptionType.unknown:
          if (!_player.playing) return;
          _wantsResume = true;
          await _player.pause();
          // 永久失焦后系统不会再回传恢复事件，改由原生层观察打断方何时停止播放。
          if (event.type == AudioInterruptionType.unknown && _wantsResume) {
            await _arm();
          }
        case AudioInterruptionType.duck:
          // 音乐应用不响应 duck：系统会自动压低音量，打断结束后恢复。
          _wantsResume = false;
      }
      return;
    }
    switch (event.type) {
      case AudioInterruptionType.pause:
        await _resume();
      case AudioInterruptionType.duck:
      case AudioInterruptionType.unknown:
        _wantsResume = false;
        await _disarm();
    }
  }

  Future<void> _onBecomingNoisy() async {
    _wantsResume = false;
    await _disarm();
    if (_player.playing) await _player.pause();
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    if (call.method == 'onInterrupterStopped') {
      _watcherArmed = false;
      // heard 为 false 表示打断方从未出声（只是抢了焦点），不续播
      if (call.arguments == true) {
        await _resume();
      } else {
        _wantsResume = false;
      }
    }
    return null;
  }

  /// 把自己的播放状态同步给原生层，用于在系统回调里把自己的播放器排除在外。
  void setPlaying(bool playing) {
    if (playing == _lastReportedPlaying) return;
    _lastReportedPlaying = playing;
    unawaited(
      _channel.invokeMethod<void>('setPlaying', playing).catchError((Object _) {
        // ignore: 原生层不可用时忽略
      }),
    );
  }

  /// 用户主动播放 / 暂停 / 停止后调用：取消待续播状态，避免之后又自动续播。
  Future<void> onUserAction() async {
    _wantsResume = false;
    _userActionEpoch++;
    await _disarm();
  }

  Future<void> _resume() async {
    if (!_wantsResume) return;
    _wantsResume = false;
    await _disarm();
    if (_player.playing) return;
    final epoch = _userActionEpoch;
    if (await _tryPlay() || epoch != _userActionEpoch) return;
    // 首次激活失败（just_audio 会把 playing 置回 false）：Android 15+ 禁止后台且无前台
    // 服务的应用申请音频焦点，而没有焦点的后台播放会被系统静音。放弃旧请求后真实地
    // 重新申请一次，确认拿到焦点再播放，否则保持暂停。
    final granted = await _ensureFocus();
    if (!granted || epoch != _userActionEpoch) return;
    await _tryPlay();
  }

  /// 放弃可能已失败的旧焦点请求后重新申请，返回是否真正拿到音频焦点。
  Future<bool> _ensureFocus() async {
    final override = _ensureFocusOverride;
    if (override != null) return override();
    final session = _session;
    if (session == null) return true;
    try {
      await session.setActive(false);
      return await session.setActive(true);
    } catch (_) {
      return false;
    }
  }

  /// 尝试续播并返回是否已开始播放。just_audio 在音频会话激活失败时 play() 不会返回，
  /// 因此不等待其完成，而是在短暂等待后根据 playing 状态判断结果。
  Future<bool> _tryPlay() async {
    unawaited(
      _player.play().then(
        (_) {},
        onError: (Object _) {
          // ignore: 续播失败不影响使用
        },
      ),
    );
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!_player.playing) return false;
    }
    return true;
  }

  Future<void> _arm() async {
    if (_watcherArmed) return;
    _watcherArmed = true;
    try {
      await _channel.invokeMethod<bool>('armResumeWatcher');
    } catch (_) {
      // 原生层不可用（非 Android 或引擎已销毁）时只能依赖系统的恢复事件
      _watcherArmed = false;
    }
  }

  Future<void> _disarm() async {
    if (!_watcherArmed) return;
    _watcherArmed = false;
    try {
      await _channel.invokeMethod<void>('disarmResumeWatcher');
    } catch (_) {
      // ignore: 原生层不可用时忽略
    }
  }
}

/// 暂停期间是否需要保持前台服务。
///
/// Android 15+ 禁止后台且无前台服务的应用申请音频焦点，而 audio_service 在暂停时会退出
/// 前台服务，之后就再也无法从后台恢复——打断（来电 / 微信语音）结束后的自动续播会因此
/// 拿不到焦点、被系统静音。因此在 15+ 上暂停时保持前台服务（代价是暂停期间持有唤醒锁）；
/// 更低版本没有这个限制，保持"暂停即退出前台服务"以省电。
Future<bool> keepForegroundWhilePaused() async {
  if (!Platform.isAndroid) return false;
  try {
    final sdk = await const MethodChannel(
      AudioInterruptionController.channelName,
    ).invokeMethod<int>('getSdkInt');
    return sdk != null && sdk >= 35;
  } catch (_) {
    return false;
  }
}
