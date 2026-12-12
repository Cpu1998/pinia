import SwiftUI
import UIKit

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
    private var selectedSongID: Int { practice.song.id }

    var body: some View {
        NavigationSplitView {
            songSidebar
                .navigationSplitViewColumnWidth(min: 250, ideal: 290, max: 340)
        } detail: {
            workspace
                .background(PianoStyle.paper)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(PianoStyle.green)
    }

    private var songSidebar: some View {
        List(PianoSong.library) { song in
            Button {
                practice.selectSong(song)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "music.note")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(selectedSongID == song.id ? PianoStyle.card : PianoStyle.green)
                        .frame(width: 42, height: 42)
                        .background(
                            selectedSongID == song.id ? PianoStyle.green : PianoStyle.mint,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                    VStack(alignment: .leading, spacing: 4) {
                        Text(song.title)
                            .font(.headline)
                            .foregroundStyle(PianoStyle.ink)
                        Text("\(song.measureCount) 小节 · \(song.tempo) BPM")
                            .font(.subheadline)
                            .foregroundStyle(PianoStyle.muted)
                    }
                    Spacer(minLength: 0)
                    if selectedSongID == song.id {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(PianoStyle.green)
                    }
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(PianoStyle.paper)
        .navigationTitle("琴间")
        .navigationBarTitleDisplayMode(.large)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            sidebarFooter
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("一台 iPad 就能开始练习", systemImage: "ipad.gen2")
                .font(.headline)
                .foregroundStyle(PianoStyle.ink)
            Text("触屏钢琴 · 读谱跟弹 · 真实钢琴听音")
                .font(.subheadline)
                .foregroundStyle(PianoStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PianoStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(14)
    }

    private var workspace: some View {
        GeometryReader { geometry in
            ScrollView(.vertical) {
                Group {
                    if geometry.size.width < 850 {
                        VStack(alignment: .leading, spacing: 20) {
                            scorePanel
                            instrumentPanel
                        }
                    } else {
                        HStack(alignment: .top, spacing: 20) {
                            scorePanel
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            instrumentPanel
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                }
                .frame(maxWidth: 1_260, alignment: .top)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .top)
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
            .scrollIndicators(.visible)
        }
    }

    private var scorePanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(practice.song.title)
                        .font(.system(size: 29, weight: .bold, design: .rounded))
                        .foregroundStyle(PianoStyle.ink)
                    Text("右手入门 · \(practice.song.meter)/4 拍 · ♩ \(practice.song.tempo) BPM")
                        .font(.subheadline)
                        .foregroundStyle(PianoStyle.muted)
                }
                Spacer(minLength: 8)
                Menu {
                    Button("重新开始", systemImage: "arrow.counterclockwise") { practice.selectSong(practice.song) }
                    Button("上一页", systemImage: "chevron.left") { practice.moveScorePage(-1) }
                        .disabled(practice.scorePage == 0)
                    Button("下一页", systemImage: "chevron.right") { practice.moveScorePage(1) }
                        .disabled(practice.scorePage + 2 >= practice.song.measureCount)
                    Button("翻谱 \(practice.followsScore ? "关闭" : "开启")", systemImage: "book.pages") {
                        practice.toggleFollowScore()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title2)
                        .foregroundStyle(PianoStyle.green)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("更多练习设置")
            }

            modePicker

            HStack(spacing: 12) {
                Circle()
                    .fill(practice.feedbackTone.color)
                    .frame(width: 9, height: 9)
                Text(practice.feedback)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(practice.feedbackTone.color)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.numericText())
                if practice.isListening {
                    MicrophoneMeter(level: practice.microphoneLevel)
                        .frame(width: 120, height: 16)
                        .accessibilityLabel("麦克风输入音量 \(Int(practice.microphoneLevel * 100))%")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(PianoStyle.mint.opacity(0.68), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .combine)

            ScoreNotation(practice: practice)
                .frame(height: min(geometryScoreHeight, 250))

            HStack(alignment: .firstTextBaseline) {
                Text("第 \(practice.cursor + 1) 个音")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PianoStyle.ink)
                Text(PianoPitch.name(practice.currentNote.midi))
                    .font(.title3.monospaced().weight(.bold))
                    .foregroundStyle(PianoStyle.green)
                Spacer()
                Text("\(practice.correctNotes) / \(practice.song.notes.count) 音")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(PianoStyle.muted)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PianoStyle.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(PianoStyle.line, lineWidth: 1))
    }

    private var geometryScoreHeight: CGFloat {
        #if os(iOS)
        210
        #else
        190
        #endif
    }

    private var modePicker: some View {
        HStack(spacing: 8) {
            modeButton(title: "读谱跟弹", systemImage: "music.note.list", selected: practice.mode == .follow) {
                practice.setMode(.follow)
            }
            modeButton(title: "看指法", systemImage: "hand.point.up.left", selected: practice.mode == .fingering) {
                practice.setMode(.fingering)
            }
            Spacer(minLength: 0)
            Text(practice.followsScore ? "自动翻谱" : "手动翻谱")
                .font(.caption.weight(.semibold))
                .foregroundStyle(PianoStyle.muted)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(PianoStyle.paper, in: Capsule())
        }
    }

    private func modeButton(
        title: String,
        systemImage: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? .white : PianoStyle.ink)
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                .background(selected ? PianoStyle.forest : PianoStyle.paper,
                            in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var instrumentPanel: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("C4 — B5")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(PianoStyle.ink)
                    Text("两个八度 · 24 枚琴键")
                        .font(.subheadline)
                        .foregroundStyle(PianoStyle.muted)
                }
                Spacer()
                Button {
                    if practice.isListening {
                        practice.stopListening()
                    } else {
                        practice.startListening()
                    }
                } label: {
                    Label(
                        practice.isListening ? "停止监听" : "检测真琴",
                        systemImage: practice.isListening ? "stop.fill" : "waveform"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .background(practice.isListening ? PianoStyle.red : PianoStyle.forest,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("使用 iPad 麦克风逐音检测真实钢琴弹奏")
            }

            KeyboardView(practice: practice)
                .frame(height: 210)

            HStack(spacing: 16) {
                handImage
                    .frame(width: 116, height: 135)
                    .background(PianoStyle.paper, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 7) {
                    Text("右手 · \(practice.displayedNote.finger) 指")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(PianoStyle.ink)
                    Text(PianoPitch.fingerName(practice.displayedNote.finger))
                        .font(.headline)
                        .foregroundStyle(PianoStyle.green)
                    Text(PianoPitch.name(practice.displayedNote.midi))
                        .font(.subheadline.monospaced().weight(.medium))
                        .foregroundStyle(PianoStyle.muted)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(PianoStyle.paper, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            if practice.isListening {
                HStack(spacing: 9) {
                    Image(systemName: "mic.fill")
                        .foregroundStyle(PianoStyle.green)
                    Text(listeningHint)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(PianoStyle.muted)
                    Spacer(minLength: 0)
                    MicrophoneMeter(level: practice.microphoneLevel)
                        .frame(width: 90, height: 13)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("点按琴谱音符可跳转 · 弹奏琴键可试听")
                    .font(.subheadline)
                    .foregroundStyle(PianoStyle.muted)
                    .padding(.horizontal, 4)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PianoStyle.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(PianoStyle.line, lineWidth: 1))
    }

    private var listeningHint: String {
        if practice.microphoneLevel < 0.003 {
            return "正在监听 · 尚未收到明显声音"
        }
        if practice.microphoneLevel < 0.02 {
            return "收到较轻声音 · 靠近钢琴再弹一个键"
        }
        return "已收到声音 · 正在识别音高"
    }

    private var handImage: some View {
        Group {
            if let uiImage = UIImage(
                contentsOfFile: Bundle.pianoResources.url(forResource: "hand_finger_\(practice.displayedNote.finger)",
                                               withExtension: "png")?.path ?? ""
            ) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .padding(4)
            } else {
                Image(systemName: "hand.point.up.left.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(PianoStyle.green)
                    .padding(22)
            }
        }
        .accessibilityLabel("右手 \(practice.displayedNote.finger) 指的手型示意")
    }
}

private struct ScoreNotation: View {
    @ObservedObject var practice: PianoPractice

    private var firstMeasure: Int {
        practice.scorePage
    }

    private var visibleNotes: [PianoNote] {
        practice.song.notes.filter {
            (firstMeasure...min(firstMeasure + 1, practice.song.measureCount - 1)).contains($0.measure)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let measureWidth = (width - 80) / CGFloat(max(1, min(2, practice.song.measureCount - firstMeasure)))
            let top = height * 0.29
            let lineGap = height * 0.075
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

                Text("4\n4")
                    .font(.system(size: lineGap * 1.12, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(PianoStyle.ink)
                    .position(x: 57, y: top + lineGap * 2.1)

                let lastVisibleMeasure = min(firstMeasure + 1, practice.song.measureCount - 1)
                Path { path in
                    for measure in firstMeasure...lastVisibleMeasure {
                        let x = 72 + CGFloat(measure - firstMeasure + 1) * measureWidth
                        path.move(to: CGPoint(x: x, y: top))
                        path.addLine(to: CGPoint(x: x, y: bottom))
                    }
                }
                .stroke(PianoStyle.muted, lineWidth: 1)

                ForEach(visibleNotes) { note in
                    noteButton(note, width: width, height: height, top: top, bottom: bottom, measureWidth: measureWidth)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PianoStyle.line, lineWidth: 1))
        }
        .accessibilityLabel("五线谱，当前音 \(PianoPitch.name(practice.currentNote.midi))")
    }

    private func noteButton(
        _ note: PianoNote,
        width: CGFloat,
        height: CGFloat,
        top: CGFloat,
        bottom: CGFloat,
        measureWidth: CGFloat
    ) -> some View {
        let beatsPerMeasure = CGFloat(practice.song.meter)
        let x = 72 + CGFloat(note.measure - firstMeasure) * measureWidth
            + (CGFloat(note.beat) + 0.45) / beatsPerMeasure * measureWidth
        let step = PianoPitch.staffStep(note.midi)
        let y = bottom + CGFloat(2 - step) * (height * 0.075 / 2)
        let isCurrent = note.id == practice.cursor && practice.previewMIDI == nil

        return Button {
            practice.seek(to: note.id)
        } label: {
            VStack(spacing: 1) {
                Text("\(note.finger)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                ZStack {
                    if PianoPitch.staffStep(note.midi) == 0 {
                        Rectangle()
                            .fill(isCurrent ? PianoStyle.green : PianoStyle.ink)
                            .frame(width: 20, height: 1)
                    }
                    Rectangle()
                        .fill(isCurrent ? PianoStyle.green : PianoStyle.ink)
                        .frame(width: 1.5, height: 27)
                        .offset(x: 6, y: -12)
                    Ellipse()
                        .fill(isCurrent ? PianoStyle.green : PianoStyle.ink)
                        .frame(width: 14, height: note.beats > 1 ? 9 : 10)
                        .rotationEffect(.degrees(-17))
                }
                .frame(height: 32)
            }
            .foregroundStyle(isCurrent ? PianoStyle.green : PianoStyle.ink)
            .frame(width: 30, height: height * 0.8)
            .background(isCurrent ? PianoStyle.mint : Color.clear,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(x: min(width - 18, max(18, x)), y: min(height - 8, max(8, y - 17)))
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
            .background(PianoStyle.forest, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("C4 到 B5，两组八度琴键")
    }

    private func key(_ pitch: Int, width: CGFloat, height: CGFloat, black: Bool) -> some View {
        let midi = firstMIDI + pitch
        let current = midi == practice.currentNote.midi
        let detected = midi == practice.detectedMIDI
        let preview = midi == practice.previewMIDI
        let fill: Color = preview ? PianoStyle.green
            : detected ? Color(hex: 0xF3BCAE)
            : current ? PianoStyle.light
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
        Int(min(1, max(0, (20 * log10(max(level, 0.0001)) + 54) / 42)) * Double(segments))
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

