import Accelerate
import Foundation

final class PianoPitchDetector {
    private let minimumLevel = 0.00035
    private let maximumNoiseFloor = 0.0012
    private let sampleRate: Int
    private let windowSize: Int
    private var pitchBuffer: [Float] = []
    private var noiseFloor = 0.00015
    private var previousLevel = 0.0
    private var trough = 0.0
    private var newAttack = false
    private var lastPitch: Int?
    private var candidate: Int?
    private var candidateFrames = 0
    private var cooldown = 0
    private var quietFrames = 0
    private var differenceBuffer: [Float]

    init(sampleRate: Int, windowSize: Int) {
        self.sampleRate = sampleRate
        self.windowSize = windowSize
        differenceBuffer = [Float](repeating: 0, count: windowSize - sampleRate / 26)
    }

    func appendSamples(_ samples: [Float], onPitch: (Int) -> Void) {
        pitchBuffer.append(contentsOf: samples)
        while pitchBuffer.count >= windowSize {
            let frame = Array(pitchBuffer.prefix(windowSize))
            let hop = windowSize / 8
            pitchBuffer.removeFirst(hop)
            let level = sqrt(frame.suffix(2 * hop).reduce(0.0) { $0 + Double($1 * $1) } / Double(2 * hop))
            if let midi = accept(frame, level: level) { onPitch(midi) }
        }
    }

    private func accept(_ frame: [Float], level: Double) -> Int? {
        let gate = max(minimumLevel, noiseFloor * 1.8)
        trough = min(trough, level)
        if level >= gate && level > previousLevel * 1.26 && level > trough * 1.5 { newAttack = true }
        previousLevel = level
        cooldown = max(0, cooldown - 1)
        if level < gate * 0.8 {
            quietFrames += 1
            if quietFrames == 3 {
                lastPitch = nil
                newAttack = false
            }
        } else {
            quietFrames = 0
        }
        let midi = level >= gate ? estimatePitch(frame) : nil
        if midi == nil {
            // Update from unpitched input, with a cap so a loud transient cannot disable soft notes.
            let background = min(level, maximumNoiseFloor)
            noiseFloor += (background - noiseFloor) * (background > noiseFloor ? 0.02 : 0.08)
        }
        if midi != candidate {
            candidate = midi
            candidateFrames = 1
            return nil
        }
        candidateFrames += 1
        guard let midi, candidateFrames >= 2, cooldown == 0, lastPitch != midi || newAttack else { return nil }
        lastPitch = midi
        newAttack = false
        trough = level
        cooldown = 4
        return midi
    }

    private func estimatePitch(_ samples: [Float]) -> Int? {
        let minimumLag = max(2, sampleRate / 4_400)
        let maximumLag = sampleRate / 26
        var differences = [Double](repeating: 1, count: maximumLag + 1)
        var cumulative = 0.0

        let length = vDSP_Length(windowSize - maximumLag)
        samples.withUnsafeBufferPointer { frame in
            guard let base = frame.baseAddress else { return }
            differenceBuffer.withUnsafeMutableBufferPointer { scratch in
                guard let buffer = scratch.baseAddress else { return }
                for lag in 1...maximumLag {
                    // Compare against the newest samples so an earlier note has less weight.
                    vDSP_vsub(base.advanced(by: maximumLag - lag), 1,
                              base.advanced(by: maximumLag), 1, buffer, 1, length)
                    var squaredSum: Float = 0
                    vDSP_svesq(buffer, 1, &squaredSum, length)
                    let sum = Double(squaredSum)
                    cumulative += sum
                    differences[lag] = cumulative > 0 ? sum * Double(lag) / cumulative : 1
                }
            }
        }

        var bestLag = minimumLag
        while bestLag < maximumLag, differences[bestLag] >= 0.19 { bestLag += 1 }
        guard bestLag < maximumLag else { return nil }
        while bestLag < maximumLag, differences[bestLag + 1] < differences[bestLag] { bestLag += 1 }

        let left = differences[bestLag - 1]
        let middle = differences[bestLag]
        let right = differences[min(bestLag + 1, maximumLag)]
        let curvature = 2 * (left - 2 * middle + right)
        let correction = bestLag < maximumLag && curvature > 0 ? (left - right) / curvature : 0
        let fractionalLag = Double(bestLag) + correction
        guard fractionalLag.isFinite, fractionalLag > 0 else { return nil }
        let frequency = Double(sampleRate) / fractionalLag
        let midiValue = 69 + 12 * log2(frequency / 440)
        let midi = Int(midiValue.rounded())
        return (21...108).contains(midi) && abs(Double(midi) - midiValue) <= 0.45 ? midi : nil
    }
}
