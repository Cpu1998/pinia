import Foundation

@main
struct PianoPitchDetectorTests {
    private static let sampleRate = 22_050

    static func main() {
        check("quiet notes with background noise", expected: [60, 64, 67], noise: 0.00042) { signal in
            signal.silence(0.4)
            signal.note(60, for: 0.35, amplitude: 0.0013)
            signal.silence(0.14)
            signal.note(64, for: 0.35, amplitude: 0.0011)
            signal.silence(0.14)
            signal.note(67, for: 0.35, amplitude: 0.0014)
        }
        check("quiet repetition of the same key", expected: [60, 60], noise: 0.00020) { signal in
            signal.silence(0.4)
            signal.note(60, for: 0.24, amplitude: 0.00085)
            signal.silence(0.03)
            signal.note(60, for: 0.24, amplitude: 0.00085)
        }
        check("sustained bass note advances once", expected: [21], noise: 0.00020) { signal in
            signal.silence(0.4)
            signal.note(21, for: 1.5, amplitude: 0.006)
        }
        check("loud broadband noise produces no notes", expected: [], noise: 0.008) { signal in
            signal.silence(1.4)
        }
    }

    private static func check(
        _ name: String, expected: [Int], noise: Double, build: (inout Signal) -> Void
    ) {
        var signal = Signal(noise: noise)
        build(&signal)
        signal.silence(0.4)
        let detector = PianoPitchDetector(sampleRate: sampleRate, windowSize: 4_096)
        var actual: [Int] = []
        for start in stride(from: 0, to: signal.samples.count, by: 947) {
            let end = min(start + 947, signal.samples.count)
            detector.appendSamples(Array(signal.samples[start..<end])) { actual.append($0) }
        }
        guard actual == expected else { fatalError("\(name) expected \(expected), got \(actual)") }
        print("PASS \(name)")
    }

    private struct Signal {
        let noise: Double
        var samples: [Float] = []
        private var seed: UInt32 = 39_017

        init(noise: Double) { self.noise = noise }

        mutating func silence(_ seconds: Double) {
            for _ in 0..<Int(seconds * Double(sampleRate)) { append(0) }
        }

        mutating func note(_ midi: Int, for seconds: Double, amplitude: Double) {
            let frequency = 440 * pow(2, Double(midi - 69) / 12)
            for index in 0..<Int(seconds * Double(sampleRate)) {
                let time = Double(index) / Double(sampleRate)
                let phase = 2 * Double.pi * frequency * time
                let envelope = min(time / 0.009, 1) * exp(-time * 5)
                let harmonics = sin(phase) + 0.3 * sin(phase * 2) + 0.12 * sin(phase * 3)
                append(amplitude * envelope * harmonics)
            }
        }

        private mutating func append(_ sample: Double) {
            seed = 1_664_525 &* seed &+ 1_013_904_223
            let background = (2 * Double(seed) / Double(UInt32.max) - 1) * noise
            samples.append(Float(sample + background))
        }
    }
}
