import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var arDepthBridge: ARKitDepthBridge?
  private let audioDspBridge = AudioDspBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let messenger = controller.binaryMessenger

      let depthBridge = ARKitDepthBridge()
      self.arDepthBridge = depthBridge
      let depthChannel = FlutterMethodChannel(
        name: "com.gravitas.measure/ar_depth",
        binaryMessenger: messenger
      )
      depthChannel.setMethodCallHandler(depthBridge.handle)

      let audioChannel = FlutterMethodChannel(
        name: "com.gravitas.measure/audio_dsp",
        binaryMessenger: messenger
      )
      audioChannel.setMethodCallHandler(audioDspBridge.handle)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
