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
 * just_audio 内置续播逻辑因此失效。这里在打断期间观察其它应用的播放状态，**确认打断方确实
 * 播放过声音且已经停止**后，通知 Dart 续播；只是抢了焦点却没出声的应用（打开微信 / 地图）
 * 不会触发续播，音乐保持暂停。
 *
 * 观察手段：
 * - API 26+ 常驻监听 AudioManager.AudioPlaybackCallback。系统回调给应用的列表只包含"正在
 *   播放"的播放器（PlaybackActivityMonitor.anonymizeForPublicConsumption），结合 Dart 同步的
 *   "自己是否在播放"状态，可推断出是否有其它应用在播放，并且能记录到失焦之前（永久失焦可能
 *   被系统淡出延迟 2 秒才派发，短语音在那之前就播完了）。
 * - 轮询 isMusicActive / 通话模式作为"此刻是否有人在播放"的主探测，不依赖回调是否触发。
 *
 * 进程内单例：后台播放时 Activity 可能已被销毁，但 Flutter 引擎与播放服务仍在运行。
 * 由 Dart 侧 setPlaying / arm / disarm；长时间没有恢复时自动放弃，避免监听器泄漏。
 */
class AudioFocusResumeWatcher private constructor(context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL = "kk_music/audio_focus"

        /// 刚暂停时系统里自己的播放器可能仍为 started，先等一等再判断。
        private const val SETTLE_MS = 800L
        private const val CHECK_INTERVAL_MS = 400L

        /// 要求"无其它应用播放"持续一段时间，过滤打断方的短暂停顿（如导航播报间隙）。
        private const val IDLE_STABLE_MS = 600L

        /// 失焦前这段时间内若有其它应用播放过，视为打断方出过声（永久失焦可能被淡出延迟 2 秒）。
        private const val HEARD_WINDOW_MS = 2500L

        /// 系统淡出后要 2 秒才解除静音，更早续播会无声。
        private const val MIN_RESUME_DELAY_MS = 2000L

        /// 自己的播放状态切换后，系统记录有短暂滞后，这段时间内不根据回调列表判断。
        private const val TRANSITION_IGNORE_MS = 500L

        /// 最长观察时间，超时后放弃自动续播。
        private const val MAX_WATCH_MS = 30 * 60_000L

        @Volatile
        private var instance: AudioFocusResumeWatcher? = null

        fun attach(messenger: BinaryMessenger, context: Context): AudioFocusResumeWatcher {
            val watcher = instance ?: AudioFocusResumeWatcher(context.applicationContext).also { instance = it }
            watcher.channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(watcher) }
            watcher.registerCallback()
            return watcher
        }
    }

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null

    /** Dart 侧同步的"自己是否正在播放"。 */
    private var weArePlaying = false
    private var ignoreOthersUntil = 0L

    /** 最近一次观察到"其它应用在播放"的时间（含失焦之前），用于判断打断方是否出过声。 */
    private var lastOthersPlayingAt = 0L

    /** 最近一次回调列表里是否有其它应用在播放。 */
    private var othersPlayingNow = false

    private var armed = false
    private var armedAt = 0L
    private var idleSince = -1L
    private var heard = false
    private var callbackRegistered = false

    // AudioPlaybackCallback 是 API 26 才有的类，低版本上不能实例化，否则会 NoClassDefFoundError
    private val playbackCallback: AudioManager.AudioPlaybackCallback? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            object : AudioManager.AudioPlaybackCallback() {
                override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>) {
                    handler.post { onPlaybackConfigs(configs) }
                }
            }
        } else {
            null
        }

    private val checkRunnable = Runnable { poll() }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getSdkInt" -> result.success(Build.VERSION.SDK_INT)
            "setPlaying" -> {
                setPlaying(call.arguments == true)
                result.success(null)
            }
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

    private fun registerCallback() {
        val callback = playbackCallback ?: return
        if (callbackRegistered) return
        callbackRegistered = true
        audioManager.registerAudioPlaybackCallback(callback, handler)
    }

    private fun setPlaying(playing: Boolean) {
        weArePlaying = playing
        ignoreOthersUntil = SystemClock.elapsedRealtime() + TRANSITION_IGNORE_MS
        // 刚切换状态，之前的列表观察可能已不准
        othersPlayingNow = false
    }

    private fun onPlaybackConfigs(configs: List<AudioPlaybackConfiguration>) {
        if (!weArePlaying && !armed) return
        val now = SystemClock.elapsedRealtime()
        if (now >= ignoreOthersUntil) {
            // 自己在播放时列表里会有自己的一条，其余才算其它应用
            val others = configs.size - (if (weArePlaying) 1 else 0)
            othersPlayingNow = others > 0
            if (othersPlayingNow) lastOthersPlayingAt = now
        }
        check(now)
    }

    private fun arm() {
        if (armed) return
        armed = true
        val now = SystemClock.elapsedRealtime()
        armedAt = now
        idleSince = -1L
        // 永久失焦可能被系统淡出延迟 2 秒才派发，打断方若在那之前就播完了声音，
        // 只能靠失焦前的观察记录来判断它是否出过声
        heard = now - lastOthersPlayingAt <= HEARD_WINDOW_MS
        handler.postDelayed(checkRunnable, CHECK_INTERVAL_MS)
    }

    private fun disarm() {
        if (!armed) return
        armed = false
        handler.removeCallbacks(checkRunnable)
    }

    private fun poll() {
        if (!armed) return
        val now = SystemClock.elapsedRealtime()
        if (now - armedAt >= MAX_WATCH_MS) {
            disarm()
            return
        }
        check(now)
        if (armed) handler.postDelayed(checkRunnable, CHECK_INTERVAL_MS)
    }

    private fun check(now: Long) {
        if (!armed || now - armedAt < SETTLE_MS) return
        val others = othersPlaying(now)
        if (others) {
            heard = true
            idleSince = -1L
            return
        }
        if (idleSince < 0) {
            idleSince = now
            return
        }
        if (now - idleSince < IDLE_STABLE_MS || now - armedAt < MIN_RESUME_DELAY_MS) return
        val resume = heard
        disarm()
        notifyInterrupterStopped(resume)
    }

    /** 此刻是否有其它应用在播放。 */
    private fun othersPlaying(now: Long): Boolean {
        if (now >= ignoreOthersUntil && othersPlayingNow) return true
        // 自己已暂停时，音乐流活跃或处于通话中即说明有其它应用在播放
        if (weArePlaying) return false
        val mode = audioManager.mode
        if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION ||
            mode == AudioManager.MODE_RINGTONE
        ) {
            return true
        }
        return audioManager.isMusicActive
    }

    private fun notifyInterrupterStopped(resume: Boolean) {
        try {
            channel?.invokeMethod("onInterrupterStopped", resume)
        } catch (_: Throwable) {
            // 引擎已销毁时忽略
        }
    }
}
