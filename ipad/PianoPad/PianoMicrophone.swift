import Accelerate
import AVFoundation
import Foundation

final class PianoMicrophone {
    private let session = AVAudioSession.sharedInstance()
    private let engine = AVAudioEngine()

    private let sampleRate = 22_050
    private let windowSize = 4_096
    private let processingQueue = DispatchQueue(label: "com.zhangkeyou.pianopad.pitch", qos: .userInitiated)
    private var requestID = 0
    private var startedListening = false

    func startListening(
        onLevel: @escaping (Double) -> Void,
        onPitch: @escaping (Int) -> Void,
        onError: @escaping (String) -> Void,
        onStarted: @escaping () -> Void
    ) {
        requestID += 1
        let request = requestID
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self, self.requestID == request else { return }
                guard granted else {
                    onError("未开启麦克风权限 · 请在 iPad 设置中允许录音")
                    return
                }
                self.configureMicrophone(
                    onLevel: onLevel,
                    onPitch: onPitch,
                    onError: onError,
                    onStarted: onStarted
                )
            }
        }
    }

    func stopListening() {
        requestID += 1
        guard startedListening else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        startedListening = false
    }

    private func configureMicrophone(
        onLevel: @escaping (Double) -> Void,
        onPitch: @escaping (Int) -> Void,
        onError: @escaping (String) -> Void,
        onStarted: @escaping () -> Void
    ) {
        var installedTap = false
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
            let input = engine.inputNode
            let nativeFormat = input.outputFormat(forBus: 0)
            guard nativeFormat.channelCount > 0, nativeFormat.sampleRate > 0 else {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                onError("找不到麦克风输入，请检查 iPad 的录音权限")
                return
            }

            let targetFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: Double(sampleRate),
                channels: 1,
                interleaved: false
            )!
            guard let converter = AVAudioConverter(from: nativeFormat, to: targetFormat) else {
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                onError("无法初始化麦克风音频格式")
                return
            }

            let detector = PianoPitchDetector(sampleRate: sampleRate, windowSize: windowSize)
            var lastLevelTime: TimeInterval = 0
            input.installTap(onBus: 0, bufferSize: 2_048, format: nativeFormat) { [weak self] buffer, _ in
                guard let self else { return }
                let frameCapacity = AVAudioFrameCount(
                    Double(buffer.frameLength) * Double(self.sampleRate) / nativeFormat.sampleRate
                ) + 32
                guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCapacity) else {
                    return
                }
                var suppliedInput = false
                let status = converter.convert(to: converted, error: nil) { _, inputStatus in
                    if suppliedInput {
                        inputStatus.pointee = .noDataNow
                        return nil
                    }
                    suppliedInput = true
                    inputStatus.pointee = .haveData
                    return buffer
                }
                guard status != .error, let samples = converted.floatChannelData?[0] else { return }

                let count = Int(converted.frameLength)
                var squareSum = 0.0
                let frameSamples = Array(UnsafeBufferPointer(start: samples, count: count))
                for index in 0..<count {
                    let value = Double(frameSamples[index])
                    squareSum += value * value
                }
                let now = ProcessInfo.processInfo.systemUptime
                if now - lastLevelTime >= 0.12 {
                    lastLevelTime = now
                    let level = count > 0 ? sqrt(squareSum / Double(count)) : 0
                    DispatchQueue.main.async { onLevel(level) }
                }
                self.processingQueue.async {
                    detector.appendSamples(frameSamples, onPitch: { midi in
                        DispatchQueue.main.async { onPitch(midi) }
                    })
                }
            }

            installedTap = true
            engine.prepare()
            try engine.start()
            startedListening = true
            onStarted()
        } catch {
            if installedTap { engine.inputNode.removeTap(onBus: 0) }
            engine.stop()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            startedListening = false
            onError("麦克风无法启动 · \(error.localizedDescription)")
        }
    }
}

private final class PianoPitchDetector {
    private let sampleRate: Int
    private let windowSize: Int
    private var pitchBuffer: [Float] = []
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
            let level = sqrt(frame.suffix(hop).reduce(0.0) { $0 + Double($1 * $1) } / Double(hop))
            if let midi = accept(frame, level: level) { onPitch(midi) }
        }
    }

    private func accept(_ frame: [Float], level: Double) -> Int? {
        trough = min(trough, level)
        if level > 0.0035 && level > previousLevel * 1.28 && level > trough * 1.55 { newAttack = true }
        previousLevel = level
        cooldown = max(0, cooldown - 1)
        if level < 0.002 {
            quietFrames += 1
            if quietFrames == 3 {
                lastPitch = nil
                newAttack = false
            }
        } else {
            quietFrames = 0
        }
        let midi = level >= 0.0025 ? estimatePitch(frame) : nil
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
                    vDSP_vsub(base, 1, base.advanced(by: lag), 1, buffer, 1, length)
                    var squaredSum: Float = 0
                    vDSP_svesq(buffer, 1, &squaredSum, length)
                    let sum = Double(squaredSum)
                    cumulative += sum
                    differences[lag] = cumulative > 0 ? sum * Double(lag) / cumulative : 1
                }
            }
        }

        var bestLag = minimumLag
        while bestLag < maximumLag, differences[bestLag] >= 0.16 { bestLag += 1 }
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
        return (21...108).contains(midi) && abs(Double(midi) - midiValue) < 0.5 ? midi : nil
    }
}
