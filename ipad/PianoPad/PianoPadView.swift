import AVFoundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum PianoStyle {
    static let paper = Color(hex: 0xF5F3EB)
    static let card = Color(hex: 0xFFFDF6)
    static let ink = Color(hex: 0x182D27)
    static let muted = Color(hex: 0x52675F)
    static let line = Color(hex: 0xDCDed1)
    static let forest = Color(hex: 0x173C32)
    static let green = Color(hex: 0x17664F)
    static let mint = Color(hex: 0xDCEEE3)
    static let light = Color(hex: 0xBBEBCF)
    static let red = Color(hex: 0xA63C30)
}

struct PianoPadView: View {
    @ObservedObject var practice: PianoPractice
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsHand = false
    @State private var showsImporter = false
    @State private var importError: String?

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 660
            let height = geometry.size.height
            let scoreHeight = min(268, max(110, height * 0.28))
            let keyHeight = min(220, max(73, height * (compact ? 0.17 : 0.22)))

            VStack(spacing: 0) {
                toolbar(compact: compact)
                    .frame(height: height < 450 ? 48 : 62)

                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        scoreBar
                        Divider()
                        ScoreNotation(practice: practice)
                            .clipped()
                    }
                    .frame(height: scoreHeight)
                    .background(PianoStyle.card)

                    let pausesWaterfall = scenePhase != .active || practice.completed || practice.mode == .fingering
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: pausesWaterfall)) { _ in
                        NoteWaterfall(practice: practice, beat: practice.waterfallBeat())
                    }

                    KeyboardView(practice: practice)
                        .frame(height: keyHeight)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(PianoStyle.line).allowsHitTesting(false))

                statusBar
                    .frame(height: height < 450 ? 34 : 45)
            }
            .padding(.horizontal, compact ? 9 : 20)
            .onChange(of: compact, initial: true) { _, compact in
                practice.setMeasuresPerPage(compact ? 2 : 4)
            }
        }
        .background(PianoStyle.paper.ignoresSafeArea())
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .tint(PianoStyle.green)
        .fileImporter(isPresented: $showsImporter,
                      allowedContentTypes: [UTType(filenameExtension: "mid") ?? .data,
                                            UTType(filenameExtension: "midi") ?? .data]) { result in
            do { try practice.importSong(from: result.get()) }
            catch { importError = error.localizedDescription }
        }
        .alert("无法导入琴谱", isPresented: Binding(
            get: { importError != nil }, set: { if !$0 { importError = nil } }
        )) {
            Button("好", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { practice.suspend() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                practice.suspend()
            }
        }
    }

    private func toolbar(compact: Bool) -> some View {
        HStack(spacing: compact ? 6 : 12) {
            if !compact {
                Label("琴间", systemImage: "waveform")
                    .font(.headline.bold())
                Divider().frame(height: 28)
            }

            Menu {
                Button {
                    showsImporter = true
                } label: {
                    Label("导入 MIDI 琴谱", systemImage: "square.and.arrow.down")
                }
                Divider()
                ForEach(PianoSong.library + practice.importedSongs) { song in
                    Button {
                        practice.selectSong(song)
                    } label: {
                        if practice.song.id == song.id { Label(song.title, systemImage: "checkmark") }
                        else { Text(song.title) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(practice.song.title)
                        .font(.system(size: compact ? 17 : 24, weight: .bold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
                .frame(minHeight: 44)
            }
            .accessibilityLabel("练习曲目，\(practice.song.title)")

            Spacer(minLength: 0)

            Menu {
                ForEach([0.6, 0.8, 1.0, 1.2], id: \.self) { speed in
                    let bpm = Int((Double(practice.song.tempo) * speed).rounded())
                    Button {
                        practice.setDemoBPM(bpm)
                    } label: {
                        if bpm == practice.demoBPM { Label("\(bpm) BPM", systemImage: "checkmark") }
                        else { Text("\(bpm) BPM") }
                    }
                }
                Divider()
                Button(practice.followsScore ? "关闭自动翻谱" : "开启自动翻谱") {
                    practice.toggleFollowScore()
                }
                Button(practice.mode == .fingering ? "切回跟弹模式" : "查看右手指法") {
                    practice.setMode(practice.mode == .fingering ? .follow : .fingering)
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 38, height: 44)
            }
            .accessibilityLabel("示范速度和练习设置")

            Button {
                practice.reset()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .frame(width: 38, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重新开始")

            Button {
                if practice.isDemonstrating { practice.stopDemo(showFeedback: true) }
                else { practice.startDemo() }
            } label: {
                Label(practice.isDemonstrating ? "暂停示范" : "播放示范",
                      systemImage: practice.isDemonstrating ? "pause.fill" : "play.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, compact ? 7 : 11)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)

            Button {
                if practice.isListening { practice.stopListening(showFeedback: true) }
                else { practice.startListening() }
            } label: {
                Label(practice.isListening ? "停止真琴" : "真琴跟弹",
                      systemImage: practice.isListening ? "stop.fill" : "mic.fill")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, compact ? 8 : 14)
                    .frame(minHeight: 44)
                    .foregroundStyle(.white)
                    .background(practice.isListening ? PianoStyle.red : PianoStyle.forest,
                                in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .disabled(practice.isRequestingMicrophone)
            .accessibilityHint("使用 iPad 麦克风逐音识别真实钢琴")
        }
        .foregroundStyle(PianoStyle.ink)
    }

    private var scoreBar: some View {
        HStack(spacing: 4) {
            Text("五线谱").font(.subheadline.weight(.semibold))
            Spacer()
            Button {
                practice.moveScorePage(-1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 34, height: 32)
            }
            .disabled(practice.scorePage == 0)
            .accessibilityLabel("上一页")
            Text("\(practice.scorePage + 1)–\(min(practice.scorePage + practice.measuresPerPage, practice.song.measureCount)) / \(practice.song.measureCount) 小节")
                .font(.caption.monospacedDigit())
                .foregroundStyle(PianoStyle.muted)
            Button {
                practice.moveScorePage(1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 34, height: 32)
            }
            .disabled(practice.scorePage + practice.measuresPerPage >= practice.song.measureCount)
            .accessibilityLabel("下一页")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            if !practice.completed {
                if practice.mode == .fingering {
                    Button {
                        showsHand.toggle()
                    } label: {
                        handImage.frame(width: 35, height: 32)
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showsHand) {
                        VStack {
                            handImage.frame(width: 120, height: 138)
                            Text(PianoPitch.fingerName(practice.displayedNote.finger)).font(.headline)
                        }
                        .padding()
                    }
                }
                Text("\(PianoPitch.name(practice.displayedNote.midi)) · \(practice.displayedNote.finger) 指")
                    .font(.caption.monospaced().weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(PianoStyle.mint, in: RoundedRectangle(cornerRadius: 5))
            }
            Text(practice.feedback)
                .font(.caption)
                .foregroundStyle(practice.feedbackTone.color)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 0)
            if practice.isListening {
                MicrophoneMeter(level: practice.microphoneLevel)
                    .frame(width: 66, height: 7)
                    .accessibilityLabel("麦克风输入音量")
            }
            Text("\(practice.progress) / \(practice.song.notes.count) 音")
                .font(.caption.monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(PianoStyle.muted)
    }

    private var handImage: some View {
        Group {
            if let url = Bundle.pianoResources.url(forResource: "hand_finger_\(practice.displayedNote.finger)", withExtension: "png"),
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "hand.point.up.left")
            }
        }
        .accessibilityLabel("右手 \(practice.displayedNote.finger) 指的手型示意")
    }
}

private struct NoteWaterfall: View {
    @ObservedObject var practice: PianoPractice
    let beat: Double

    var body: some View {
        let active = practice.completed ? nil : practice.currentNote
        let isDemonstrating = practice.isDemonstrating
        let mode = practice.isListening ? "真琴跟弹" : isDemonstrating ? "示范播放" :
            practice.mode == .fingering ? "指法模式" : "跟弹模式"
        let song = practice.song
        let notes = song.notes[(isDemonstrating ? max(0, practice.cursor - 1) : practice.cursor)...]

        Canvas { context, size in
            let laneWidth = size.width / 14
            let beatHeight = max(11, (size.height - 31) / 5.2)
            let activeLane = active.map {
                CGFloat(PianoPitch.staffStep($0.midi)) + (PianoPitch.isBlack($0.midi) ? 0.5 : 0)
            }
            if let activeLane {
                let lane = CGRect(x: activeLane * laneWidth, y: 0, width: laneWidth, height: size.height)
                context.fill(Path(lane), with: .linearGradient(
                    Gradient(colors: [.clear, PianoStyle.light.opacity(0.20)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
                ))
            }
            var grid = Path()
            for lane in 1..<14 {
                let x = CGFloat(lane) * laneWidth
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: size.height, through: 0, by: -max(16, beatHeight)) {
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(grid, with: .color(.white.opacity(0.12)), lineWidth: 0.75)

            if active != nil {
                for note in notes {
                    let noteBeat = song.start(of: note)
                    let bottom = size.height - CGFloat(noteBeat - beat) * beatHeight
                    let blockHeight = max(8, CGFloat(note.beats) * beatHeight - 4)
                    if bottom <= 0 { break }
                    if bottom - blockHeight >= size.height { continue }
                    let x = (CGFloat(PianoPitch.staffStep(note.midi)) + (PianoPitch.isBlack(note.midi) ? 0.5 : 0)) * laneWidth
                    let inset: CGFloat = PianoPitch.isBlack(note.midi) ? 0.22 : 0.16
                    let block = CGRect(x: x + laneWidth * inset, y: bottom - blockHeight,
                                       width: laneWidth * (1 - 2 * inset), height: blockHeight)
                    let color = note.id == active?.id ? Color(hex: 0xD7EFCB) : Color(hex: 0x8EC9A1)
                    context.fill(Path(roundedRect: block, cornerRadius: 6), with: .color(color))
                    if block.height >= 13 && block.width >= 19 {
                        let label = Text(PianoPitch.name(note.midi))
                            .font(.system(size: min(11, block.width / 2.6), weight: .bold, design: .monospaced))
                            .foregroundColor(PianoStyle.ink)
                        context.draw(label, at: CGPoint(x: block.midX, y: block.midY))
                    }
                }
            }
            let strike = CGRect(x: 0, y: max(0, size.height - 1), width: size.width, height: 1)
            context.fill(Path(strike), with: .color(PianoStyle.light.opacity(0.5)))
            if let activeLane {
                let marker = CGRect(x: activeLane * laneWidth, y: max(0, size.height - 3), width: laneWidth, height: 3)
                context.fill(Path(marker), with: .color(PianoStyle.light))
            }
        }
        .background(Color(hex: 0x172F27))
        .clipped()
        .overlay(alignment: .top) {
            HStack {
                Text("音符瀑布").font(.subheadline.weight(.semibold))
                Spacer()
                Label(mode, systemImage: "circle.fill")
                    .font(.caption2)
            }
            .foregroundStyle(Color(hex: 0xE4F0E1))
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .allowsHitTesting(false)
        }
    }
}

private struct ScoreNotation: View {
    @ObservedObject var practice: PianoPractice

    private var firstMeasure: Int {
        practice.scorePage
    }

    private var lastVisibleMeasure: Int {
        min(firstMeasure + practice.measuresPerPage - 1, practice.song.measureCount - 1)
    }

    private var visibleNotes: [PianoNote] {
        practice.song.notes.filter {
            (firstMeasure...lastVisibleMeasure).contains($0.measure)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let measureWidth = max(1, width - 80) / CGFloat(lastVisibleMeasure - firstMeasure + 1)
            let lineGap = min(13, max(4, (height - 10) / 11))
            let top = (height - 2.5 * lineGap) / 2
            let bottom = top + 4 * lineGap

            ZStack {
                PianoStyle.card
                ForEach(0..<5, id: \.self) { line in
                    Path { path in
                        let y = top + CGFloat(line) * lineGap
                        path.move(to: CGPoint(x: 8, y: y))
                        path.addLine(to: CGPoint(x: width - 8, y: y))
                    }
                    .stroke(PianoStyle.muted, lineWidth: 1.1)
                }

                Text("𝄞")
                    .font(.system(size: lineGap * 5.1, weight: .regular, design: .serif))
                    .foregroundStyle(PianoStyle.ink)
                    .position(x: 30, y: top + lineGap * 2.1)

                Text("\(practice.song.meter)\n\(practice.song.denominator)")
                    .font(.system(size: lineGap * 1.12, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(PianoStyle.ink)
                    .position(x: 57, y: top + lineGap * 2.1)

                Path { path in
                    for measure in firstMeasure...lastVisibleMeasure {
                        let x = 72 + CGFloat(measure - firstMeasure + 1) * measureWidth
                        path.move(to: CGPoint(x: x, y: top))
                        path.addLine(to: CGPoint(x: x, y: bottom))
                    }
                }
                .stroke(PianoStyle.muted, lineWidth: 1)

                ForEach(visibleNotes) { note in
                    noteButton(note, top: top, bottom: bottom, gap: lineGap, measureWidth: measureWidth)
                }
            }
        }
        .accessibilityLabel("五线谱，当前音 \(PianoPitch.name(practice.currentNote.midi))")
    }

    private func noteButton(
        _ note: PianoNote,
        top: CGFloat,
        bottom: CGFloat,
        gap: CGFloat,
        measureWidth: CGFloat
    ) -> some View {
        let beatsPerMeasure = CGFloat(practice.song.measureBeats)
        let x = 72 + CGFloat(note.measure - firstMeasure) * measureWidth
            + (0.06 + 0.88 * CGFloat(note.beat) / beatsPerMeasure) * measureWidth
        let step = PianoPitch.staffStep(note.midi)
        let y = bottom + CGFloat(2 - step) * gap / 2
        let isCurrent = note.id == practice.cursor && !practice.completed
        let ink = isCurrent ? PianoStyle.green : PianoStyle.ink
        let head = gap * 1.23
        let buttonWidth = min(36, measureWidth / beatsPerMeasure)
        let boxTop = max(0, top - gap * 4.8)
        let boxBottom = bottom + gap * 2.8
        let headY = y - boxTop
        let pointsDown = step >= 6
        let direction: CGFloat = pointsDown ? 1 : -1
        let stemX = buttonWidth / 2 - direction * head * 0.44
        let stemEnd = headY + direction * 2.6 * gap

        return Button {
            practice.seek(to: note.id)
        } label: {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 6).fill(isCurrent ? PianoStyle.mint : .clear)
                if step == 0 {
                    Rectangle().fill(ink).frame(width: head * 1.55, height: 1)
                        .position(x: buttonWidth / 2, y: headY)
                }
                if step >= 12 {
                    Rectangle().fill(ink).frame(width: head * 1.55, height: 1)
                        .position(x: buttonWidth / 2, y: top - gap - boxTop)
                }
                if note.beats < 4 {
                    Rectangle().fill(ink).frame(width: 1.4, height: 2.6 * gap)
                        .position(x: stemX, y: (headY + stemEnd) / 2)
                }
                if note.beats < 0.76 {
                    Path { path in
                        path.move(to: CGPoint(x: stemX, y: stemEnd))
                        path.addQuadCurve(to: CGPoint(x: stemX + gap * 0.55, y: stemEnd - direction * gap),
                                          control: CGPoint(x: stemX + gap * 0.73, y: stemEnd - direction * gap * 0.45))
                    }
                    .stroke(ink, lineWidth: 1.3)
                }
                if PianoPitch.isBlack(note.midi) {
                    Text("♯").font(.system(size: gap * 0.95)).foregroundStyle(ink)
                        .position(x: buttonWidth / 2 - head, y: headY)
                }
                Ellipse()
                    .fill(note.beats < 1.75 ? ink : (isCurrent ? PianoStyle.mint : PianoStyle.card))
                    .overlay(Ellipse().strokeBorder(ink, lineWidth: note.beats >= 1.75 ? 1.4 : 0))
                    .frame(width: head, height: gap * 0.79)
                    .rotationEffect(.degrees(-17))
                    .position(x: buttonWidth / 2, y: headY)
                Text("\(note.finger)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ink)
                    .position(x: buttonWidth / 2, y: bottom + gap * 2 - boxTop)
            }
            .frame(width: buttonWidth, height: boxBottom - boxTop)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(x: x, y: (boxTop + boxBottom) / 2)
        .accessibilityLabel("\(PianoPitch.name(note.midi))，右手 \(note.finger) 指，第 \(note.id + 1) 个音")
        .accessibilityHint("双击跳转到此音符")
    }
}

private struct KeyboardView: View {
    @ObservedObject var practice: PianoPractice

    private let firstMIDI = 60
    private let whitePitches = [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19, 21, 23]
    private let blackPitches = [1, 3, 6, 8, 10, 13, 15, 18, 20, 22]
    private let blackBoundary = [1: 1, 3: 2, 6: 4, 8: 5, 10: 6]

    var body: some View {
        GeometryReader { geometry in
            let whiteWidth = geometry.size.width / 14
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(whitePitches, id: \.self) { pitch in
                        key(pitch, width: whiteWidth, height: geometry.size.height, black: false)
                    }
                }
                ForEach(blackPitches, id: \.self) { pitch in
                    let position = (pitch >= 12 ? 7 : 0) + (blackBoundary[pitch % 12] ?? 0)
                    key(pitch, width: whiteWidth * 0.64, height: geometry.size.height * 0.59, black: true)
                        .offset(x: CGFloat(position) * whiteWidth - whiteWidth * 0.32)
                        .zIndex(1)
                }
            }
            .background(PianoStyle.forest)
        }
        .disabled(practice.isListening || practice.isRequestingMicrophone || practice.isDemonstrating)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("C4 到 B5，两组八度琴键")
    }

    private func key(_ pitch: Int, width: CGFloat, height: CGFloat, black: Bool) -> some View {
        let midi = firstMIDI + pitch
        let current = !practice.completed && midi == practice.currentNote.midi
        let detected = midi == practice.detectedMIDI
        let preview = midi == practice.previewMIDI
        let fill: Color = preview ? PianoStyle.green
            : detected && !practice.lastNoteWasCorrect ? Color(hex: 0xF3BCAE)
            : current ? PianoStyle.light
            : detected ? Color(hex: 0x9BD9B2)
            : black ? Color(hex: 0x253F36) : PianoStyle.card

        return Button {
            practice.playKey(midi)
        } label: {
            VStack {
                Spacer(minLength: 0)
                if !black {
                    Text(PianoPitch.name(midi))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(PianoStyle.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.bottom, 9)
                }
            }
            .frame(width: width, height: height)
            .background(fill, in: UnevenRoundedRectangle(
                topLeadingRadius: 6,
                bottomLeadingRadius: 3,
                bottomTrailingRadius: 3,
                topTrailingRadius: 6
            ))
            .overlay(alignment: .bottom) {
                if !black {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(PianoStyle.forest.opacity(0.10))
                        .frame(height: 5)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(PianoStyle.ink.opacity(0.18), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(PianoPitch.name(midi)) 琴键")
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

private struct MicrophoneMeter: View {
    let level: Double
    private let segments = 12

    private var activeSegments: Int {
        let amplitude: Double = max(level, 0.0001)
        let decibels: Double = 20.0 * log10(amplitude)
        let fraction: Double = (decibels + 54.0) / 42.0
        let clampedFraction: Double = min(1.0, max(0.0, fraction))
        return Int(clampedFraction * Double(segments))
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<segments, id: \.self) { index in
                Capsule()
                    .fill(index < activeSegments ? (level > 0.7 ? PianoStyle.red : PianoStyle.green) : PianoStyle.line)
            }
        }
        .animation(.easeOut(duration: 0.12), value: activeSegments)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255,
            opacity: 1
        )
    }
}

