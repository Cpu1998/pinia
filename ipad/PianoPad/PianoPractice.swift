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
    let beats: Double
    let measure: Int
    let beat: Double
}

struct PianoSong: Identifiable {
    let id: Int
    let title: String
    let tempo: Int
    let meter: Int
    let notes: [PianoNote]
    var denominator = 4
    var measureBeats: Double { Double(meter) * 4 / Double(denominator) }
    func start(of note: PianoNote) -> Double { Double(note.measure) * measureBeats + note.beat }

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
                    beats: Double(duration),
                    measure: measure,
                    beat: Double(beat)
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
    @Published private(set) var importedSongs: [PianoSong] = MIDIImport.savedSongs()
    @Published private(set) var cursor = 0
    @Published private(set) var previewMIDI: Int?
    @Published private(set) var detectedMIDI: Int?
    @Published private(set) var correctNotes = 0
    @Published private(set) var mode = Mode.follow
    @Published private(set) var followsScore = true
    @Published private(set) var scorePage = 0
    @Published private(set) var measuresPerPage = 2
    @Published private(set) var feedback = "按高亮琴键开始跟弹"
    @Published private(set) var feedbackTone = FeedbackTone.neutral
    @Published private(set) var microphoneLevel = 0.0
    @Published private(set) var isListening = false
    @Published private(set) var isRequestingMicrophone = false
    @Published private(set) var isDemonstrating = false
    @Published private(set) var demoBPM: Int = PianoSong.library[0].tempo
    @Published private(set) var lastNoteWasCorrect = false

    private let audio = PianoAudio()
    private var demoTask: Task<Void, Never>?
    private var demoStartedAt: TimeInterval = 0
    private var demoStartBeat = 0.0
    private var fallStartedAt = ProcessInfo.processInfo.systemUptime
    private var fallStartBeat = -1.0
    private var microphoneRequest = 0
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
    var completed: Bool { songFinished }
    var progress: Int { completed ? song.notes.count : cursor }
    private var songFinished = false

    func waterfallBeat() -> Double {
        let now = ProcessInfo.processInfo.systemUptime
        if isDemonstrating {
            return demoStartBeat + (now - demoStartedAt) * Double(demoBPM) / 60
        }
        let target = song.start(of: currentNote)
        guard mode == .follow, !completed, fallStartBeat < target else { return target }
        let distance = target - fallStartBeat
        let duration = min(0.85, distance * 60 / Double(song.tempo))
        let elapsed = max(0, now - fallStartedAt)
        if elapsed >= duration { return target }
        return fallStartBeat + distance * elapsed / duration
    }

    private func startWaterfall(from beat: Double? = nil) {
        fallStartBeat = beat ?? (song.start(of: currentNote) - 1)
        fallStartedAt = ProcessInfo.processInfo.systemUptime
    }

    func selectSong(_ selected: PianoSong) {
        stopActivities()
        song = selected
        demoBPM = selected.tempo
        reset()
    }

    func importSong(from url: URL) throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try MIDIImport.readFile(url)
        let title = url.deletingPathExtension().lastPathComponent
        let id = (importedSongs.last?.id ?? PianoSong.library.count - 1) + 1
        let imported = try MIDIImport.parse(data, id: id, title: title)
        try MIDIImport.save(data, title: title)
        importedSongs.append(imported)
        selectSong(imported)
    }

    func reset() {
        stopDemo()
        songFinished = false
        cursor = 0
        startWaterfall()
        correctNotes = 0
        scorePage = 0
        lastPitchFeedbackTime = 0
        detectedMIDI = nil
        previewMIDI = nil
        feedback = isListening ? "正在监听 · 请单独弹一个琴键" : "按高亮琴键开始跟弹"
        feedbackTone = .neutral
    }

    func setMode(_ next: Mode) {
        if mode == next { return }
        stopActivities()
        mode = next
        if next == .follow { startWaterfall() }
        previewMIDI = nil
        feedback = next == .follow ? "照着高亮音符试弹" : "试听琴键并查看右手指法"
        feedbackTone = .neutral
    }

    func toggleFollowScore() {
        followsScore.toggle()
        followCurrentMeasure()
    }

    func setMeasuresPerPage(_ count: Int) {
        guard measuresPerPage != count else { return }
        measuresPerPage = count
        if followsScore { followCurrentMeasure() }
        else { scorePage = scorePage / count * count }
    }

    private func followCurrentMeasure() {
        if followsScore { scorePage = currentNote.measure / measuresPerPage * measuresPerPage }
    }

    func moveScorePage(_ delta: Int) {
        let maximumPage = (song.measureCount - 1) / measuresPerPage * measuresPerPage
        scorePage = min(maximumPage, max(0, scorePage + delta * measuresPerPage))
        followsScore = false
    }
    func seek(to index: Int) {
        guard song.notes.indices.contains(index) else { return }
        stopDemo()
        songFinished = false
        cursor = index
        startWaterfall()
        previewMIDI = nil
        followCurrentMeasure()
        detectedMIDI = nil
        if !isListening && !isRequestingMicrophone { audio.play(currentNote.midi) }
        feedback = "跳到 \(PianoPitch.name(song.notes[index].midi))"
        feedbackTone = .neutral
    }

    func playKey(_ midi: Int) {
        guard !isListening, !isRequestingMicrophone, !isDemonstrating else { return }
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
        guard !isListening, !isRequestingMicrophone else { return }
        stopDemo()
        if mode != .follow { setMode(.follow) }
        if completed { reset() }
        detectedMIDI = nil
        previewMIDI = nil
        audio.stopPlayback()
        microphoneRequest += 1
        let request = microphoneRequest
        isRequestingMicrophone = true

        audio.startListening(
            onLevel: { [weak self] level in
                guard let self, self.isListening, self.microphoneRequest == request else { return }
                self.microphoneLevel = level
                self.updateListeningHint(level: level)
            },
            onPitch: { [weak self] midi in
                guard let self, self.isListening, self.microphoneRequest == request else { return }
                self.evaluate(midi)
            },
            onError: { [weak self] message in
                guard let self, self.microphoneRequest == request else { return }
                self.isRequestingMicrophone = false
                self.isListening = false
                self.feedback = message
                self.feedbackTone = .error
            }
        ) { [weak self] in
            guard let self, self.microphoneRequest == request else { return }
            self.isRequestingMicrophone = false
            self.microphoneLevel = 0
            self.listeningStartedAt = ProcessInfo.processInfo.systemUptime
            self.lastPitchFeedbackTime = self.listeningStartedAt
            self.isListening = true
            self.startWaterfall()
            self.feedback = "麦克风已开启 · 请单独弹一个琴键"
            self.feedbackTone = .listening
        }
    }

    func stopListening(showFeedback: Bool = false) {
        microphoneRequest += 1
        audio.stopListening()
        isRequestingMicrophone = false
        isListening = false
        microphoneLevel = 0
        if showFeedback {
            feedback = "已停止真琴跟弹"
            feedbackTone = .neutral
        }
    }

    func stopActivities() {
        stopListening()
        stopDemo()
        audio.stopPlayback()
    }

    func suspend() {
        let wasActive = isListening || isDemonstrating || isRequestingMicrophone
        stopActivities()
        if wasActive {
            feedback = "练习已暂停"
            feedbackTone = .neutral
        }
    }

    func setDemoBPM(_ bpm: Int) {
        let wasPlaying = isDemonstrating
        stopDemo()
        demoBPM = bpm
        if wasPlaying { startDemo() }
    }

    func startDemo() {
        guard !isDemonstrating else { return }
        stopListening()
        if mode != .follow { setMode(.follow) }
        if completed { reset() }
        detectedMIDI = nil
        previewMIDI = nil
        isDemonstrating = true
        demoStartBeat = song.start(of: currentNote)
        demoStartedAt = ProcessInfo.processInfo.systemUptime
        feedback = "播放示范中"
        feedbackTone = .neutral
        demoTask = Task { [weak self] in
            guard let self else { return }
            let startIndex = self.cursor
            for index in startIndex..<self.song.notes.count {
                guard !Task.isCancelled else { return }
                self.cursor = index
                let note = self.currentNote
                self.followCurrentMeasure()
                self.audio.play(note.midi)
                let endBeat = self.song.start(of: note) + note.beats
                let nextBeat = index + 1 < self.song.notes.count
                    ? self.song.start(of: self.song.notes[index + 1]) : endBeat
                do { try await self.sleepUntilDemoBeat(min(endBeat, nextBeat)) } catch { return }
                self.audio.stopPlayback()
                if nextBeat > endBeat {
                    do { try await self.sleepUntilDemoBeat(nextBeat) } catch { return }
                }
            }
            self.songFinished = true
            self.stopDemo()
            self.feedback = "示范结束"
        }
    }

    private func sleepUntilDemoBeat(_ beat: Double) async throws {
        let delay = (beat - waterfallBeat()) * 60 / Double(demoBPM)
        try await Task.sleep(for: .seconds(max(0, delay)))
    }

    func stopDemo(showFeedback: Bool = false) {
        guard isDemonstrating else { return }
        demoTask?.cancel()
        demoTask = nil
        audio.stopPlayback()
        isDemonstrating = false
        if !completed { startWaterfall() }
        if showFeedback { feedback = "示范已暂停，可以继续跟弹" }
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
        guard !completed else { return }
        detectedMIDI = midi
        lastPitchFeedbackTime = ProcessInfo.processInfo.systemUptime
        let expected = currentNote.midi
        guard midi == expected else {
            lastNoteWasCorrect = false
            feedback = "听到 \(PianoPitch.name(midi)) · 谱面是 \(PianoPitch.name(expected))"
            feedbackTone = .error
            return
        }

        previewMIDI = nil
        lastNoteWasCorrect = true
        correctNotes += 1
        if cursor + 1 < song.notes.count {
            let previousBeat = waterfallBeat()
            cursor += 1
            startWaterfall(from: previousBeat)
            followCurrentMeasure()
            feedback = "正确 ✓   \(PianoPitch.name(midi))   下一音 \(PianoPitch.name(currentNote.midi))"
            feedbackTone = .correct
        } else {
            songFinished = true
            stopListening()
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
    private var requestID = 0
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

    func stopPlayback() {
        for player in players.values where player.isPlaying {
            player.stop()
            player.currentTime = 0
        }
    }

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

    init(sampleRate: Int, windowSize: Int) {
        self.sampleRate = sampleRate
        self.windowSize = windowSize
    }

    func appendSamples(_ samples: [Float], onPitch: (Int) -> Void) {
        pitchBuffer.append(contentsOf: samples)
        while pitchBuffer.count >= windowSize {
            let frame = Array(pitchBuffer.prefix(windowSize))
            let hop = windowSize / 4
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
        return (60...83).contains(midi) && abs(Double(midi) - midiValue) < 0.5 ? midi : nil
    }
}

