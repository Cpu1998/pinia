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
            // Use the standard input path for quiet notes and preserve speaker routing.
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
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
