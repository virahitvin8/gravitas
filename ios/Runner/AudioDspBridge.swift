import AVFoundation
import Flutter
import Foundation

/// Native AVAudioEngine 48 kHz PCM capture & chirp playback bridge for iOS 16+.
final class AudioDspBridge: NSObject {
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "recordPcm":
      let durationMs = (args?["durationMs"] as? Int) ?? 3000
      let sampleRate = Double((args?["sampleRate"] as? Int) ?? 48000)
      recordPcm(durationMs: durationMs, sampleRate: sampleRate, result: result)
    case "emitChirpAndRecord":
      let chirp = (args?["chirp"] as? [Double]) ?? []
      let sampleRate = Double((args?["sampleRate"] as? Int) ?? 48000)
      let recordMs = (args?["recordMs"] as? Int) ?? 400
      emitChirpAndRecord(chirp: chirp, sampleRate: sampleRate, recordMs: recordMs, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func recordPcm(durationMs: Int, sampleRate: Double, result: @escaping FlutterResult) {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let targetSamples = Int((sampleRate * Double(durationMs)) / 1000.0)
    var captured: [Double] = []
    captured.reserveCapacity(targetSamples)

    let format = input.outputFormat(forBus: 0)
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
      guard let ch = buffer.floatChannelData?[0] else { return }
      let count = Int(buffer.frameLength)
      for i in 0..<count where captured.count < targetSamples {
        captured.append(Double(ch[i]))
      }
    }

    do {
      try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .measurement)
      try AVAudioSession.sharedInstance().setActive(true)
      try engine.start()
      DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(durationMs + 40)) {
        input.removeTap(onBus: 0)
        engine.stop()
        DispatchQueue.main.async { result(captured) }
      }
    } catch {
      result(FlutterError(code: "AUDIO_ERR", message: error.localizedDescription, details: nil))
    }
  }

  private func emitChirpAndRecord(chirp: [Double], sampleRate: Double, recordMs: Int, result: @escaping FlutterResult) {
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    engine.attach(player)

    guard let outFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
          let pcmBuf = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: AVAudioFrameCount(chirp.count)) else {
      result(FlutterError(code: "CHIRP_BUF_ERR", message: "Buffer alloc failed", details: nil))
      return
    }
    pcmBuf.frameLength = AVAudioFrameCount(chirp.count)
    if let ptr = pcmBuf.floatChannelData?[0] {
      for i in 0..<chirp.count { ptr[i] = Float(chirp[i]) }
    }
    engine.connect(player, to: engine.mainMixerNode, format: outFormat)

    let input = engine.inputNode
    let targetSamples = Int((sampleRate * Double(recordMs)) / 1000.0)
    var captured: [Double] = []
    captured.reserveCapacity(targetSamples)
    let inFormat = input.outputFormat(forBus: 0)
    input.installTap(onBus: 0, bufferSize: 512, format: inFormat) { buffer, _ in
      guard let ch = buffer.floatChannelData?[0] else { return }
      for i in 0..<Int(buffer.frameLength) where captured.count < targetSamples {
        captured.append(Double(ch[i]))
      }
    }

    do {
      try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .measurement)
      try AVAudioSession.sharedInstance().setActive(true)
      try engine.start()
      player.scheduleBuffer(pcmBuf, at: nil, options: .interrupts, completionHandler: nil)
      player.play()
      DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(recordMs + 40)) {
        input.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        DispatchQueue.main.async { result(captured) }
      }
    } catch {
      result(FlutterError(code: "SONAR_ERR", message: error.localizedDescription, details: nil))
    }
  }
}
