import ARKit
import Flutter
import Foundation

/// Native ARKit SceneDepth / LiDAR bridge for iOS 16+.
/// Converts CVPixelBuffer float32 depth (meters) to 16-bit mm and 8-bit confidence.
final class ARKitDepthBridge: NSObject {
  private var session: ARSession?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "checkCapabilities":
      let arSupported = ARWorldTrackingConfiguration.isSupported
      let hasLidar = ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
      result([
        "arSupported": arSupported,
        "hasHardwareDepth": hasLidar,
        "backend": "arkit",
      ])
    case "captureDepthFrame":
      captureDepthFrame(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func ensureSession() -> ARSession {
    if let existing = session { return existing }
    let s = ARSession()
    let config = ARWorldTrackingConfiguration()
    if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
      config.frameSemantics.insert(.smoothedSceneDepth)
    } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
      config.frameSemantics.insert(.sceneDepth)
    }
    s.run(config)
    session = s
    return s
  }

  private func captureDepthFrame(result: @escaping FlutterResult) {
    let s = ensureSession()
    guard let frame = s.currentFrame,
          let sceneDepth = frame.smoothedSceneDepth ?? frame.sceneDepth else {
      result(FlutterError(code: "ARKIT_NO_DEPTH", message: "LiDAR sceneDepth unavailable", details: nil))
      return
    }

    let depthBuf = sceneDepth.depthMap
    let confBuf = sceneDepth.confidenceMap

    CVPixelBufferLockBaseAddress(depthBuf, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(depthBuf, .readOnly) }

    let width = CVPixelBufferGetWidth(depthBuf)
    let height = CVPixelBufferGetHeight(depthBuf)
    let count = width * height

    var depthMm = Data(count: count * 2)
    var confOut = Data(count: count)

    if let depthBase = CVPixelBufferGetBaseAddress(depthBuf) {
      let floatPtr = depthBase.assumingMemoryBound(to: Float32.self)
      depthMm.withUnsafeMutableBytes { rawOut in
        let u16Ptr = rawOut.bindMemory(to: UInt16.self)
        for i in 0..<count {
          let meters = floatPtr[i]
          let mm = meters.isFinite && meters > 0 ? min(65535, Int((meters * 1000.0).rounded())) : 0
          u16Ptr[i] = UInt16(mm)
        }
      }
    }

    if let cb = confBuf {
      CVPixelBufferLockBaseAddress(cb, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(cb, .readOnly) }
      if let confBase = CVPixelBufferGetBaseAddress(cb) {
        let u8Ptr = confBase.assumingMemoryBound(to: UInt8.self)
        confOut.withUnsafeMutableBytes { rawConf in
          let dst = rawConf.bindMemory(to: UInt8.self)
          for i in 0..<count {
            // Map ARConfidenceLevel (0,1,2) -> (0, 128, 255)
            let lvl = u8Ptr[i]
            dst[i] = lvl >= 2 ? 255 : (lvl == 1 ? 128 : 0)
          }
        }
      }
    }

    let intr = frame.camera.intrinsics
    let res = frame.camera.imageResolution
    result([
      "depthWidth": width,
      "depthHeight": height,
      "depthMm": FlutterStandardTypedData(bytes: depthMm),
      "confidence": FlutterStandardTypedData(bytes: confOut),
      "hasHardwareDepth": true,
      "intrinsics": [
        "fx": Double(intr.columns.0.x),
        "fy": Double(intr.columns.1.y),
        "cx": Double(intr.columns.2.x),
        "cy": Double(intr.columns.2.y),
        "width": Int(res.width),
        "height": Int(res.height),
      ],
    ])
  }
}
