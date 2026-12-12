package com.rain.gomoku_tv

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin
import kotlin.random.Random

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.rain.gomoku_tv/keys"
    }

    private var methodChannel: MethodChannel? = null
    private var audioTrack: AudioTrack? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "playSound" -> {
                    val type = call.argument<String>("type") ?: "black"
                    playEffect(type)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /// 返回键不再在原生层拦截：由 Flutter 的 RawKeyboard 处理
    /// （对局中=悔棋，结束后=新局）。原生层不 finish Activity 即可。
    override fun onBackPressed() {
        // 故意留空：既不退出，也不通知 Flutter；
        // Flutter 侧通过 RawKeyboard 收到 goBack 事件自行处理
    }

    /// 用代码合成音效（无需外部音频文件）
    /// - black：低沉「嗒」，落黑子
    /// - white：清脆「叮」，落白子
    /// - win：欢快音效（胜利）
    private fun playEffect(type: String) {
        val sampleRate = 44100
        val durationMs = when (type) {
            "win" -> 900
            else -> 220
        }
        val total = sampleRate * durationMs / 1000
        val samples = FloatArray(total)

        when (type) {
            "black" -> {
                // 低频木质敲击 + 快速衰减
                for (i in 0 until total) {
                    val t = i.toFloat() / sampleRate
                    val env = exp(-t * 22f)
                    samples[i] = (sin(2f * PI.toFloat() * 180f * t) * 0.7f +
                            sin(2f * PI.toFloat() * 320f * t) * 0.3f) * env * 0.6f
                }
            }
            "white" -> {
                // 清脆高音 + 稍慢衰减
                for (i in 0 until total) {
                    val t = i.toFloat() / sampleRate
                    val env = exp(-t * 16f)
                    samples[i] = (sin(2f * PI.toFloat() * 660f * t) * 0.6f +
                            sin(2f * PI.toFloat() * 990f * t) * 0.4f) * env * 0.45f
                }
            }
            "win" -> {
                // 上行三连音 + 尾音，像小礼炮
                val freqs = floatArrayOf(523f, 659f, 784f, 1047f)
                for (i in 0 until total) {
                    val t = i.toFloat() / sampleRate
                    val seg = (t * 4f).toInt().coerceIn(0, 3)
                    val local = (t * 4f) - seg
                    val env = exp(-local * 3f) * 0.5f
                    samples[i] = sin(2f * PI.toFloat() * freqs[seg] * t) * env +
                            (Random.nextFloat() - 0.5f) * env * 0.15f
                }
            }
            else -> return
        }

        // 复用 AudioTrack，避免每次创建
        if (audioTrack == null) {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val fmt = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                .setSampleRate(sampleRate)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                .build()
            audioTrack = AudioTrack.Builder()
                .setAudioAttributes(attrs)
                .setAudioFormat(fmt)
                .setBufferSizeInBytes(total * 4)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        }
        audioTrack?.let { track ->
            if (track.state != AudioTrack.STATE_INITIALIZED) return
            if (track.playState != AudioTrack.PLAYSTATE_PLAYING) track.play()
            track.write(samples, 0, samples.size, AudioTrack.WRITE_BLOCKING)
        }
    }

    override fun onDestroy() {
        audioTrack?.release()
        audioTrack = null
        super.onDestroy()
    }
}
