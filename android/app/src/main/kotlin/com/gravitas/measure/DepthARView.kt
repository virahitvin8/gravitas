package com.gravitas.measure

import android.app.Activity
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Session
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteOrder

/**
 * Native ARCore Raw Depth bridge:
 * Exposes 16-bit depth (mm), 8-bit confidence map, and camera intrinsics (fx, fy, cx, cy).
 */
class DepthARBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var session: Session? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkCapabilities" -> checkCapabilities(result)
            "captureDepthFrame" -> captureDepthFrame(result)
            else -> result.notImplemented()
        }
    }

    private fun checkCapabilities(result: MethodChannel.Result) {
        val availability = ArCoreApk.getInstance().checkAvailability(activity)
        val arSupported = availability.isSupported
        var hasHardwareDepth = false
        if (arSupported) {
            try {
                val s = ensureSession()
                hasHardwareDepth = s.isDepthModeSupported(Config.DepthMode.RAW_DEPTH_ONLY)
            } catch (_: Throwable) {
                hasHardwareDepth = false
            }
        }
        result.success(
            mapOf(
                "arSupported" to arSupported,
                "hasHardwareDepth" to hasHardwareDepth,
                "backend" to "arcore",
            )
        )
    }

    private fun ensureSession(): Session {
        session?.let { return it }
        val created = Session(activity)
        val config = Config(created).apply {
            depthMode = if (created.isDepthModeSupported(Config.DepthMode.RAW_DEPTH_ONLY)) {
                Config.DepthMode.RAW_DEPTH_ONLY
            } else {
                Config.DepthMode.DISABLED
            }
            focusMode = Config.FocusMode.AUTO
        }
        created.configure(config)
        created.resume()
        session = created
        return created
    }

    private fun captureDepthFrame(result: MethodChannel.Result) {
        try {
            val s = ensureSession()
            val frame = s.update()
            val depthImg = frame.acquireRawDepthImage16Bits()
            val confImg = frame.acquireRawDepthConfidenceImage()
            val intrinsics = frame.camera.imageIntrinsics

            val depthW = depthImg.width
            val depthH = depthImg.height
            val depthBuf = depthImg.planes[0].buffer.order(ByteOrder.LITTLE_ENDIAN)
            val depthBytes = ByteArray(depthBuf.remaining())
            depthBuf.get(depthBytes)

            val confBuf = confImg.planes[0].buffer
            val confBytes = ByteArray(confBuf.remaining())
            confBuf.get(confBytes)

            val dims = intrinsics.imageDimensions
            val focal = intrinsics.focalLength
            val principal = intrinsics.principalPoint

            depthImg.close()
            confImg.close()

            result.success(
                mapOf(
                    "depthWidth" to depthW,
                    "depthHeight" to depthH,
                    "depthMm" to depthBytes,
                    "confidence" to confBytes,
                    "hasHardwareDepth" to true,
                    "intrinsics" to mapOf(
                        "fx" to focal[0].toDouble(),
                        "fy" to focal[1].toDouble(),
                        "cx" to principal[0].toDouble(),
                        "cy" to principal[1].toDouble(),
                        "width" to dims[0],
                        "height" to dims[1],
                    ),
                )
            )
        } catch (t: Throwable) {
            result.error("AR_DEPTH_ERR", t.message, null)
        }
    }

    fun close() {
        session?.close()
        session = null
    }
}
