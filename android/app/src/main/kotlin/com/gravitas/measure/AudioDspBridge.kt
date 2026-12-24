package com.gravitas.measure

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import kotlin.math.roundToInt

/**
 * Native 48 kHz PCM AudioRecord + AudioTrack duplex bridge for sub-millisecond
 * acoustic drop detection and matched-filter sonar ranging.
 */
class AudioDspBridge : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "recordPcm" -> {
                val durationMs = call.argument<Int>("durationMs") ?: 3000
                val sampleRate = call.argument<Int>("sampleRate") ?: 48000
                recordPcm(durationMs, sampleRate, result)
            }
            "emitChirpAndRecord" -> {
                val chirp = call.argument<List<Double>>("chirp") ?: emptyList()
                val sampleRate = call.argument<Int>("sampleRate") ?: 48000
                val recordMs = call.argument<Int>("recordMs") ?: 400
                emitChirpAndRecord(chirp, sampleRate, recordMs, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun recordPcm(durationMs: Int, sampleRate: Int, result: MethodChannel.Result) {
        thread {
            try {
                val totalSamples = (sampleRate * (durationMs / 1000.0)).roundToInt()
                val minBuf = AudioRecord.getMinBufferSize(
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT
                )
                val recorder = AudioRecord(
                    MediaRecorder.AudioSource.UNPROCESSED,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    maxOf(minBuf, totalSamples * 2)
                )
                val buffer = ShortArray(totalSamples)
                recorder.startRecording()
                var offset = 0
                while (offset < totalSamples) {
                    val read = recorder.read(buffer, offset, totalSamples - offset)
                    if (read <= 0) break
                    offset += read
                }
                recorder.stop()
                recorder.release()

                val out = ArrayList<Double>(offset)
                for (i in 0 until offset) {
                    out.add(buffer[i] / 32768.0)
                }
                result.success(out)
            } catch (t: Throwable) {
                result.error("AUDIO_RECORD_ERR", t.message, null)
            }
        }
    }

    private fun emitChirpAndRecord(
        chirp: List<Double>,
        sampleRate: Int,
        recordMs: Int,
        result: MethodChannel.Result
    ) {
        thread {
            try {
                val totalSamples = (sampleRate * (recordMs / 1000.0)).roundToInt()
                val minRec = AudioRecord.getMinBufferSize(
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT
                )
                val recorder = AudioRecord(
                    MediaRecorder.AudioSource.UNPROCESSED,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    maxOf(minRec, totalSamples * 2)
                )

                val chirpPcm = ShortArray(chirp.size) { i ->
                    (chirp[i].coerceIn(-1.0, 1.0) * 32767.0).roundToInt().toShort()
                }
                val track = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setSampleRate(sampleRate)
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setBufferSizeInBytes(chirpPcm.size * 2)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build()

                track.write(chirpPcm, 0, chirpPcm.size)
                recorder.startRecording()
                track.play()

                val recBuf = ShortArray(totalSamples)
                var offset = 0
                while (offset < totalSamples) {
                    val read = recorder.read(recBuf, offset, totalSamples - offset)
                    if (read <= 0) break
                    offset += read
                }

                track.stop()
                track.release()
                recorder.stop()
                recorder.release()

                val out = ArrayList<Double>(offset)
                for (i in 0 until offset) {
                    out.add(recBuf[i] / 32768.0)
                }
                result.success(out)
            } catch (t: Throwable) {
                result.error("SONAR_ERR", t.message, null)
            }
        }
    }
}
