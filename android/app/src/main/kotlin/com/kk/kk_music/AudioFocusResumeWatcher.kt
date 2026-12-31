package com.kk.kk_music

import android.content.Context
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 永久失焦后的续播观察器。
 *
 * 背景：Android 在派发永久失焦（AUDIOFOCUS_LOSS，微信语音 / 通话等以 GAIN 申请焦点时触发）
 * 时会把当前应用直接移出焦点栈，打断方结束后系统不会再回传 AUDIOFOCUS_GAIN，Dart 侧的
 * just_audio 内置续播逻辑因此失效。这里在打断期间监听其它应用的播放状态，发现打断方停止
 * 播放后通知 Dart 续播。
 *
 * - API 26+ 通过 AudioManager.AudioPlaybackCallback 感知播放状态变化。系统回调给应用的
 *   列表只包含"正在播放"的播放器（PlaybackActivityMonitor.anonymizeForPublicConsumption），
 *   因此列表非空即表示有应用（打断方）在播放，无需隐藏的 getPlayerState()。
 * - API 24/25 没有该回调，退化为轮询 isMusicActive / 通话模式。
 *
 * 进程内单例：后台播放时 Activity 可能已被销毁，但 Flutter 引擎与播放服务仍在运行。
 * 由 Dart 侧 arm / disarm；长时间没有恢复时自动放弃，避免监听器泄漏。
 */
class AudioFocusResumeWatcher private constructor(context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL = "kk_music/audio_focus"

        /// 刚暂停时自己的播放器状态可能尚未在系统中更新，先等一等再判断。
        private const val SETTLE_MS = 800L
        private const val CHECK_INTERVAL_MS = 400L

        /// 要求"无其它应用播放"持续一段时间，过滤打断方的短暂停顿（如导航播报间隙）。
        private const val IDLE_STABLE_MS = 600L

        /// 最长观察时间，超时后放弃自动续播。
        private const val MAX_WATCH_MS = 30 * 60_000L

        @Volatile
        private var instance: AudioFocusResumeWatcher? = null

        fun attach(messenger: BinaryMessenger, context: Context): AudioFocusResumeWatcher {
            val watcher = instance ?: AudioFocusResumeWatcher(context.applicationContext).also { instance = it }
            watcher.channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(watcher) }
            return watcher
        }
    }

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null

    private var armed = false
    private var armedAt = 0L
    private var idleSince = -1L

    /** 最近一次感知到的"是否有应用正在播放"；arm 时先假定有，等系统回调修正。 */
    private var someonePlaying = true

    // AudioPlaybackCallback 是 API 26 才有的类，低版本上不能实例化，否则会 NoClassDefFoundError
    private val playbackCallback: AudioManager.AudioPlaybackCallback? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            object : AudioManager.AudioPlaybackCallback() {
                override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>) {
                    // 系统只把"正在播放"的播放器放进公开列表，非空即有应用在播放
                    someonePlaying = configs.isNotEmpty()
                    handler.post { check(SystemClock.elapsedRealtime()) }
                }
            }
        } else {
            null
        }

    private val checkRunnable = Runnable { poll() }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "armResumeWatcher" -> {
                arm()
                result.success(true)
            }
            "disarmResumeWatcher" -> {
                disarm()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun arm() {
        if (armed) return
        armed = true
        armedAt = SystemClock.elapsedRealtime()
        idleSince = -1L
        someonePlaying = true
        playbackCallback?.let { audioManager.registerAudioPlaybackCallback(it, handler) }
        handler.postDelayed(checkRunnable, CHECK_INTERVAL_MS)
    }

    private fun disarm() {
        if (!armed) return
        armed = false
        handler.removeCallbacks(checkRunnable)
        playbackCallback?.let { audioManager.unregisterAudioPlaybackCallback(it) }
    }

    private fun poll() {
        if (!armed) return
        val now = SystemClock.elapsedRealtime()
        if (now - armedAt >= MAX_WATCH_MS) {
            disarm()
            return
        }
        // API 24/25 没有播放状态回调，只能轮询音乐流是否活跃以及是否处于通话中
        if (playbackCallback == null) {
            val mode = audioManager.mode
            someonePlaying = audioManager.isMusicActive ||
                mode == AudioManager.MODE_IN_CALL ||
                mode == AudioManager.MODE_IN_COMMUNICATION ||
                mode == AudioManager.MODE_RINGTONE
        }
        check(now)
        if (armed) handler.postDelayed(checkRunnable, CHECK_INTERVAL_MS)
    }

    private fun check(now: Long) {
        if (!armed || now - armedAt < SETTLE_MS) return
        if (someonePlaying) {
            idleSince = -1L
            return
        }
        if (idleSince < 0) {
            idleSince = now
            return
        }
        if (now - idleSince < IDLE_STABLE_MS) return
        disarm()
        notifyInterrupterStopped()
    }

    private fun notifyInterrupterStopped() {
        try {
            channel?.invokeMethod("onInterrupterStopped", null)
        } catch (_: Throwable) {
            // 引擎已销毁时忽略
        }
    }
}
