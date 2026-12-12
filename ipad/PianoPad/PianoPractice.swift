import AVFoundation
import Combine
import Foundation
import SwiftUI
import UIKit

extension Bundle {
    static var pianoResources: Bundle {
        #if SWIFT_PACKAGE
        return .module
        #else
        return .main
        #endif
    }
}

struct PianoNote: Identifiable {
    let id: Int
    let midi: Int
    let finger: Int
    let beats: Int
    let measure: Int
    let beat: Int
}

struct PianoSong: Identifiable {
    let id: Int
    let title: String
    let tempo: Int
    let meter: Int
    let notes: [PianoNote]

    static let library = [
        makeSong(
            id: 0,
            title: "小星星",
            tempo: 88,
            notation: "C1 C1 G5 G5 | A5 A5 G4:2 | F3 F3 E2 E2 | D1 D1 C1:2 | G5 G5 F4 F4 | E3 E3 D2:2 | G5 G5 F4 F4 | E3 E3 D2:2 | C1 C1 G5 G5 | A5 A5 G4:2 | F3 F3 E2 E2 | D1 D1 C1:2"
        ),
        makeSong(
            id: 1,
            title: "欢乐颂",
            tempo: 92,
            notation: "E3 E3 F4 G5 | G5 F4 E3 D2 | C1 C1 D2 E3 | E3 D2 D2:2 | E3 E3 F4 G5 | G5 F4 E3 D2 | C1 C1 D2 E3 | D2 C1 C1:2 | D2 D2 E3 C1 | D2 E3 F4 E3 | C1 D2 E3 F4 | E3 D2 C1 D2 | E3 E3 F4 G5 | G5 F4 E3 D2 | C1 C1 D2 E3 | D2 C1 C1:2"
        ),
        makeSong(
            id: 2,
            title: "玛丽有只小羊羔",
            tempo: 92,
            notation: "E3 D2 C1 D2 | E3 E3 E3:2 | D2 D2 D2:2 | E3 G5 G5:2 | E3 D2 C1 D2 | E3 E3 E3 E3 | D2 D2 E3 D2 | C1:4"
        )
    ]

    var measureCount: Int { (notes.last?.measure ?? 0) + 1 }

    static func makeSong(id: Int, title: String, tempo: Int, notation: String) -> PianoSong {
        var notes: [PianoNote] = []
        let pitches = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]

        for (measure, tokens) in notation.components(separatedBy: "|").enumerated() {
            var beat = 0
            for rawToken in tokens.split(whereSeparator: \.isWhitespace) {
                let tokenParts = rawToken.split(separator: ":")
                let token = tokenParts[0]
                guard token.count >= 2,
                      let semitone = pitches[String(token.prefix(1))],
                      let finger = Int(token.suffix(1)) else {
                    preconditionFailure("Invalid piano note \(rawToken)")
                }
                let duration = tokenParts.count > 1 ? Int(tokenParts[1]) ?? 1 : 1
                notes.append(PianoNote(
                    id: notes.count,
                    midi: 60 + semitone,
                    finger: finger,
                    beats: duration,
                    measure: measure,
                    beat: beat
                ))
                beat += duration
            }
            precondition(beat == 4, "A beginner score measure must contain four beats.")
        }
        return PianoSong(id: id, title: title, tempo: tempo, meter: 4, notes: notes)
    }
}

@MainActor
final class PianoPractice: ObservableObject {
    enum Mode {
        case follow
        case fingering
    }

    @Published private(set) var song = PianoSong.library[0]
    @Published private(set) var cursor = 0
    @Published private(set) var previewMIDI: Int?
    @Published private(set) var detectedMIDI: Int?
    @Published private(set) var correctNotes = 0
    @Published private(set) var mode = Mode.follow
    @Published private(set) var followsScore = true
    @Published private(set) var scorePage = 0
    @Published private(set) var feedback = "照着高亮音符试弹"
    @Published private(set) var feedbackTone = FeedbackTone.neutral
    @Published private(set) var microphoneLevel = 0.0
    @Published private(set) var isListening = false

    private let audio = PianoAudio()
    private var lastPitchFeedbackTime: TimeInterval = 0
    private var listeningStartedAt: TimeInterval = 0

    var currentNote: PianoNote { song.notes[cursor] }
    var displayedNote: PianoNote {
        guard let previewMIDI else { return currentNote }
        return PianoNote(
            id: -1,
            midi: previewMIDI,
            finger: PianoPitch.suggestedFinger(previewMIDI),
            beats: 1,
            measure: currentNote.measure,
            beat: currentNote.beat
        )
    }
    var displayedMIDI: Int { previewMIDI ?? currentNote.midi }
    var completed: Bool { correctNotes == song.notes.count }

    func selectSong(_ selected: PianoSong) {
        stopListening()
        song = selected
        cursor = 0
        correctNotes = 0
        scorePage = 0
        lastPitchFeedbackTime = 0
        detectedMIDI = nil
        previewMIDI = nil
        feedback = "照着高亮音符试弹"
        feedbackTone = .neutral
    }

    func setMode(_ next: Mode) {
        if mode == next { return }
        stopListening()
        mode = next
        previewMIDI = nil
        feedback = next == .follow ? "照着高亮音符试弹" : "试听琴键并查看右手指法"
        feedbackTone = .neutral
    }

    func toggleFollowScore() {
        followsScore.toggle()
        if followsScore { scorePage = currentNote.measure / 2 * 2 }
    }

    func moveScorePage(_ delta: Int) {
        let maximumPage = max(0, ((song.measureCount - 1) / 2) * 2)
        scorePage = min(maximumPage, max(0, scorePage + delta * 2))
    }
    func seek(to index: Int) {
        guard song.notes.indices.contains(index) else { return }
        cursor = index
        previewMIDI = nil
        if followsScore { scorePage = song.notes[index].measure / 2 * 2 }
        detectedMIDI = nil
        feedback = "跳到 \(PianoPitch.name(song.notes[index].midi))"
        feedbackTone = .neutral
    }

    func playKey(_ midi: Int) {
        audio.play(midi)
        if mode == .follow {
            evaluate(midi)
        } else {
            previewMIDI = midi
            feedback = "琴键 \(PianoPitch.name(midi)) · 右手 \(currentFingerName(for: midi))"
            feedbackTone = .neutral
        }
    }

    func startListening() {
        guard !isListening else { return }
        if mode != .follow { setMode(.follow) }

        audio.startListening(
            onLevel: { [weak self] level in
                guard let self else { return }
                self.microphoneLevel = level
                self.updateListeningHint(level: level)
            },
            onPitch: { [weak self] midi in
                guard let self else { return }
                self.detectedMIDI = midi
                self.evaluate(midi)
            },
            onError: { [weak self] message in
                guard let self else { return }
                self.isListening = false
                self.feedback = message
                self.feedbackTone = .error
            }
        ) { [weak self] in
            guard let self else { return }
            self.microphoneLevel = 0
            self.listeningStartedAt = ProcessInfo.processInfo.systemUptime
            self.lastPitchFeedbackTime = self.listeningStartedAt
            self.isListening = true
            self.feedback = "麦克风已开启 · 请单独弹一个琴键"
            self.feedbackTone = .listening
        }
    }

    func stopListening() {
        audio.stopListening()
        isListening = false
        microphoneLevel = 0
    }

    private func updateListeningHint(level: Double) {
        guard isListening else { return }
        guard ProcessInfo.processInfo.systemUptime - lastPitchFeedbackTime > 1.2 else { return }
        if level < 0.003 {
            feedback = "麦克风正在听 · 尚未收到明显声音"
            feedbackTone = .listening
        } else if level < 0.02 {
            feedback = "收到较轻的声音 · 请靠近钢琴再弹一个键"
            feedbackTone = .listening
        } else {
            feedback = "已收到钢琴声音，但未识别出音高 · 请单独慢弹一个键"
            feedbackTone = .listening
        }
    }

    private func evaluate(_ midi: Int) {
        detectedMIDI = midi
        lastPitchFeedbackTime = ProcessInfo.processInfo.systemUptime
        let expected = currentNote.midi
        guard midi == expected else {
            feedback = "听到 \(PianoPitch.name(midi)) · 谱面是 \(PianoPitch.name(expected))"
            feedbackTone = .error
            return
        }

        previewMIDI = nil
        if correctNotes >= song.notes.count { return }
        correctNotes += 1
        if cursor + 1 < song.notes.count {
            cursor += 1
            if followsScore { scorePage = currentNote.measure / 2 * 2 }
            feedback = "正确 ✓   \(PianoPitch.name(midi))   下一音 \(PianoPitch.name(currentNote.midi))"
            feedbackTone = .correct
        } else {
            feedback = "本曲完成 · 弹对 \(correctNotes) 个音"
            feedbackTone = .correct
        }
    }

    private func currentFingerName(for midi: Int) -> String {
        if midi == currentNote.midi {
            return PianoPitch.fingerName(currentNote.finger)
        }
        return PianoPitch.fingerName(PianoPitch.suggestedFinger(midi))
    }
}

enum FeedbackTone {
    case neutral
    case listening
    case correct
    case error

    var color: Color {
        switch self {
        case .neutral: Color(hex: 0x52675F)
        case .listening: Color(hex: 0x17664F)
        case .correct: Color(hex: 0x17664F)
        case .error: Color(hex: 0xA63C30)
        }
    }
}

enum PianoPitch {
    private static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    static func name(_ midi: Int) -> String {
        "\(names[(midi % 12 + 12) % 12])\(midi / 12 - 1)"
    }

    static func isBlack(_ midi: Int) -> Bool {
        names[(midi % 12 + 12) % 12].contains("♯")
    }

    static func staffStep(_ midi: Int) -> Int {
        let staffPositions = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
        return ((midi / 12 - 5) * 7) + staffPositions[(midi % 12 + 12) % 12]
    }

    static func suggestedFinger(_ midi: Int) -> Int {
        [60: 1, 62: 2, 64: 3, 65: 4, 67: 5][midi] ?? min(5, max(1, midi - 59))
    }

    static func fingerName(_ finger: Int) -> String {
        ["", "拇指", "食指", "中指", "无名指", "小指"][min(5, max(1, finger))]
    }
}

final class PianoAudio {
    private let session = AVAudioSession.sharedInstance()
    private let engine = AVAudioEngine()
    private var players: [Int: AVAudioPlayer] = [:]
    private let sampleRate = 22_050
    private let windowSize = 2_048
    private let processingQueue = DispatchQueue(label: "com.zhangkeyou.pianopad.pitch", qos: .userInitiated)
    private var pitchBuffer: [Float] = []
    private var lastPitch = -1
    private var lastPitchTime: TimeInterval = 0
    private var lastLevelTime: TimeInterval = 0
    private var startedListening = false

    init() {
        for midi in 60...83 {
            guard let url = Bundle.pianoResources.url(forResource: "piano_\(midi)", withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            player.prepareToPlay()
            players[midi] = player
        }
    }

    func play(_ midi: Int) {
        guard let player = players[midi] else { return }
        if player.isPlaying { player.currentTime = 0 }
        player.play()
    }

    func startListening(
        onLevel: @escaping (Double) -> Void,
        onPitch: @escaping (Int) -> Void,
        onError: @escaping (String) -> Void,
        onStarted: @escaping () -> Void
    ) {
        requestMicrophone { [weak self] granted in
            guard let self else { return }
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

    func stopListening() {
        guard startedListening else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        startedListening = false
        pitchBuffer.removeAll(keepingCapacity: true)
    }

    private func requestMicrophone(_ completion: @escaping (Bool) -> Void) {
        session.requestRecordPermission { granted in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    private func configureMicrophone(
        onLevel: @escaping (Double) -> Void,
        onPitch: @escaping (Int) -> Void,
        onError: @escaping (String) -> Void,
        onStarted: @escaping () -> Void
    ) {
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
            let input = engine.inputNode
            let nativeFormat = input.outputFormat(forBus: 0)
            guard nativeFormat.channelCount > 0 else {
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
                onError("无法初始化麦克风音频格式")
                return
            }

            input.installTap(onBus: 0, bufferSize: 4_096, format: nativeFormat) { [weak self] buffer, _ in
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
                let level = count > 0 ? sqrt(squareSum / Double(count)) : 0

                DispatchQueue.main.async { onLevel(level) }
                self.processingQueue.async {
                    self.appendSamples(frameSamples, onPitch: { midi in
                        DispatchQueue.main.async { onPitch(midi) }
                    })
                }
            }

            engine.prepare()
            try engine.start()
            startedListening = true
            DispatchQueue.main.async(execute: onStarted)
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            startedListening = false
            onError("麦克风无法启动 · \(error.localizedDescription)")
        }
    }

    private func appendSamples(_ samples: [Float], onPitch: @escaping (Int) -> Void) {
        pitchBuffer.append(contentsOf: samples)
        while pitchBuffer.count >= windowSize {
            let frame = Array(pitchBuffer.prefix(windowSize))
            let level = sqrt(frame.reduce(0.0) { $0 + Double($1 * $1) } / Double(windowSize))
            if level > 0.004, let midi = estimatePitch(frame) {
                let now = ProcessInfo.processInfo.systemUptime
                let isNewNote = midi != lastPitch
                let canRepeat = now - lastPitchTime > 0.42
                if isNewNote || canRepeat {
                    lastPitch = midi
                    lastPitchTime = now
                    onPitch(midi)
                }
            } else if level < 0.002 {
                lastPitch = -1
            }
            pitchBuffer.removeFirst(windowSize / 2)
        }
    }

    private func estimatePitch(_ samples: [Float]) -> Int? {
        let minimumLag = sampleRate / 1_050
        let maximumLag = sampleRate / 250
        var differences = [Double](repeating: 1, count: maximumLag + 1)
        var cumulative = 0.0

        for lag in 1...maximumLag {
            var sum = 0.0
            for index in 0..<(windowSize - maximumLag) {
                let delta = Double(samples[index] - samples[index + lag])
                sum += delta * delta
            }
            cumulative += sum
            differences[lag] = cumulative > 0 ? sum * Double(lag) / cumulative : 1
        }

        var bestLag = minimumLag
        while bestLag < maximumLag, differences[bestLag] >= 0.16 { bestLag += 1 }
        guard bestLag < maximumLag else { return nil }
        while bestLag < maximumLag, differences[bestLag + 1] < differences[bestLag] { bestLag += 1 }

        let fractionalLag = bestLag > minimumLag && bestLag < maximumLag
            ? Double(bestLag)
                + (differences[bestLag - 1] - differences[bestLag + 1])
                / (2 * (differences[bestLag - 1] - 2 * differences[bestLag] + differences[bestLag + 1]))
            : Double(bestLag)
        guard fractionalLag > 0 else { return nil }
        let frequency = Double(sampleRate) / fractionalLag
        let midiValue = 69 + 12 * log2(frequency / 440)
        let midi = Int(midiValue.rounded())
        return (60...83).contains(midi) && abs(Double(midi) - midiValue) < 0.5 ? midi : nil
    }
}

