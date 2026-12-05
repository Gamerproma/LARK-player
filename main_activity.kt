package com.mimusica.mi_musica

import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.Looper
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Actividad principal de Play Music. Hereda de AudioServiceActivity (necesaria
 * para la notificación de música) y agrega el analizador de espectro del visualizador.
 */
class MainActivity : AudioServiceActivity() {
    private var visualizer: Visualizer? = null
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "playmusic/viz/fft").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                }

                override fun onCancel(arguments: Any?) {
                    sink = null
                }
            }
        )

        MethodChannel(messenger, "playmusic/viz").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val session = call.argument<Int>("session") ?: 0
                    result.success(startVisualizer(session))
                }
                "stop" -> {
                    stopVisualizer()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startVisualizer(session: Int): Boolean {
        return try {
            stopVisualizer()
            val v = Visualizer(session)
            v.enabled = false
            val range = Visualizer.getCaptureSizeRange()
            v.captureSize = range[1]
            v.setDataCaptureListener(
                object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(
                        vis: Visualizer?, waveform: ByteArray?, samplingRate: Int
                    ) {
                    }

                    override fun onFftDataCapture(
                        vis: Visualizer?, fft: ByteArray?, samplingRate: Int
                    ) {
                        val data = fft ?: return
                        val copy = data.copyOf()
                        main.post {
                            sink?.success(mapOf("fft" to copy, "rate" to samplingRate))
                        }
                    }
                },
                Visualizer.getMaxCaptureRate(),
                false,
                true
            )
            v.enabled = true
            visualizer = v
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun stopVisualizer() {
        try {
            visualizer?.enabled = false
            visualizer?.release()
        } catch (e: Exception) {
        }
        visualizer = null
    }

    override fun onDestroy() {
        stopVisualizer()
        super.onDestroy()
    }
}
