import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kk_music/app/app.dart';
import 'package:kk_music/core/audio/audio_handler.dart';
import 'package:kk_music/core/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());

  final prefs = await SharedPreferences.getInstance();

  // 关闭 just_audio 内置的打断处理，改由 AudioInterruptionController 接管，
  // 以支持微信语音 / 通话这类永久失焦结束后的自动续播。
  final handler = KkAudioHandler(AudioPlayer(handleInterruptions: false));
  await AudioService.init(
    builder: () => handler,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.kk.kk_music.playback',
      androidNotificationChannelName: 'kk音乐盒',
      androidNotificationChannelDescription: 'kk音乐盒正在播放',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      preloadArtwork: false,
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        audioHandlerProvider.overrideWithValue(handler),
      ],
      child: const KkMusicApp(),
    ),
  );
}
