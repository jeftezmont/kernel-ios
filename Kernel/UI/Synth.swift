import AVFoundation

// Port of src/audio/synth.ts: a tiny procedural synth. Every sound key is one oscillator whose
// pitch slides exponentially from `a` to `b` Hz over `d` seconds, with a 7 ms attack and an
// exponential decay. Same keys as the web (`game.sound`), plus ":hot" for the Overclock pitch.

enum OscType { case sine, square, sawtooth, triangle }

/// VFX_TUNING.tones (src/data/catalog.ts) merged with the synth's own tones, as in synth.ts.
private let TONES: [String: (Double, Double, Double, OscType)] = [
  "throw": (820, 235, 0.15, .triangle),
  "ricochet": (1320, 2090, 0.055, .sine),
  "slash": (890, 105, 0.12, .sawtooth),
  "shot": (160, 37, 0.15, .square),
  "rail": (1350, 145, 0.22, .sawtooth),
  "charge": (220, 980, 0.15, .triangle),
  "hit": (540, 155, 0.045, .triangle),
  "kill": (112, 37, 0.17, .sine),
  "blink": (180, 1100, 0.2, .sawtooth),
  "emp": (460, 32, 0.6, .sine),
  "hurt": (180, 40, 0.28, .sawtooth),
  "pickup": (660, 990, 0.13, .sine),
  "warn": (330, 650, 0.3, .triangle),
  "alarm": (350, 110, 0.5, .square),
  "unlock": (410, 820, 0.24, .triangle),
]
/// VFX_TUNING.pitchOverclock
private let PITCH_OVERCLOCK = 1.10

/// Voice mixer shared with the audio render thread.
nonisolated final class SynthVoices: @unchecked Sendable {
  struct Voice {
    var a: Double, b: Double, d: Double, type: OscType, volume: Double
    var t: Double = 0
    var phase: Double = 0
  }
  private var voices: [Voice] = []
  private let lock = NSLock()

  func add(_ v: Voice) {
    lock.lock()
    if voices.count > 48 { voices.removeFirst(voices.count - 48) }
    voices.append(v)
    lock.unlock()
  }

  func render(frames: Int, sampleRate: Double, into buffer: UnsafeMutablePointer<Float>) {
    let dt = 1 / sampleRate
    lock.lock()
    defer { lock.unlock() }
    for i in 0..<frames { buffer[i] = 0 }
    if voices.isEmpty { return }
    for vi in voices.indices {
      var v = voices[vi]
      for i in 0..<frames {
        if v.t > v.d + 0.01 { break }
        // exponentialRampToValueAtTime(b, t + d)
        let k = min(1, v.t / v.d)
        let f = v.a * pow(v.b / v.a, k)
        // gain: 0.0001 → volume in 7 ms, then → 0.0001 at d (both exponential)
        let g: Double
        if v.t < 0.007 {
          g = 0.0001 * pow(v.volume / 0.0001, v.t / 0.007)
        } else if v.t < v.d {
          g = v.volume * pow(0.0001 / v.volume, (v.t - 0.007) / max(0.0001, v.d - 0.007))
        } else { g = 0 }
        v.phase += f * dt
        v.phase -= floor(v.phase)
        let s: Double
        switch v.type {
        case .sine: s = sin(v.phase * 2 * .pi)
        case .square: s = v.phase < 0.5 ? 1 : -1
        case .sawtooth: s = 2 * v.phase - 1
        case .triangle: s = 1 - 4 * abs(v.phase - 0.5)
        }
        buffer[i] += Float(s * g)
        v.t += dt
      }
      voices[vi] = v
    }
    voices.removeAll { $0.t > $0.d + 0.01 }
  }

  nonisolated static func makeNode(_ voices: SynthVoices, sampleRate: Double) -> AVAudioSourceNode {
    let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    return AVAudioSourceNode(format: format) { _, _, frameCount, abl -> OSStatus in
      let list = UnsafeMutableAudioBufferListPointer(abl)
      guard let data = list.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
      voices.render(frames: Int(frameCount), sampleRate: sampleRate, into: data)
      for extra in list.dropFirst() {
        if let d = extra.mData?.assumingMemoryBound(to: Float.self) {
          for i in 0..<Int(frameCount) { d[i] = data[i] }
        }
      }
      return noErr
    }
  }
}

final class Synth {
  private var engine: AVAudioEngine?
  private let voices = SynthVoices()
  var muted = false
  var beat: Double = 0

  /// synth.start(): lazily create the engine (first user gesture on the web).
  func start() {
    if let engine {
      if !engine.isRunning { try? engine.start() }
      return
    }
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.ambient, options: [.mixWithOthers])
    try? session.setActive(true)
    let engine = AVAudioEngine()
    let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
    let sampleRate = rate > 0 ? rate : 44_100
    let node = SynthVoices.makeNode(voices, sampleRate: sampleRate)
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
    engine.mainMixerNode.outputVolume = 1
    do { try engine.start() } catch { return }
    self.engine = engine
  }

  func play(_ key: String, volume: Double = 0.055) {
    guard engine != nil, !muted else { return }
    let hot = key.hasSuffix(":hot")
    let base = hot ? String(key.dropLast(4)) : key
    let (a, b, d, w) = TONES[base] ?? (55, 39, 0.26, .sine)
    let pitch = hot ? PITCH_OVERCLOCK : 1
    voices.add(.init(a: a * pitch, b: b * pitch, d: d, type: w, volume: volume))
  }

  func tick(_ dt: Double, heat: Double) {
    beat -= dt
    if beat <= 0 {
      beat = 0.82 - heat * 0.003
      play("bass", volume: 0.035)
    }
  }

  func suspend() { engine?.pause() }
}
