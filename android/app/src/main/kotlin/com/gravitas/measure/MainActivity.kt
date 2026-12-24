package com.gravitas.measure

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var depthBridge: DepthARBridge? = null
    private val audioBridge = AudioDspBridge()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        depthBridge = DepthARBridge(this)
        MethodChannel(messenger, "com.gravitas.measure/ar_depth")
            .setMethodCallHandler(depthBridge)

        MethodChannel(messenger, "com.gravitas.measure/audio_dsp")
            .setMethodCallHandler(audioBridge)
    }

    override fun onDestroy() {
        depthBridge?.close()
        super.onDestroy()
    }
}
