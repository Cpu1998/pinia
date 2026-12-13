import Foundation

enum MIDIImport {
    static let maxBytes = 4 * 1024 * 1024

    enum Failure: LocalizedError {
        case invalid, unsupported, empty, tooLarge

        var errorDescription: String? {
            switch self {
            case .invalid: "MIDI 文件已损坏或格式不正确"
            case .unsupported: "请选择采用节拍计时的 0 或 1 型标准 MIDI 文件"
            case .empty: "这份 MIDI 没有可练习的旋律"
            case .tooLarge: "MIDI 文件过大，请选择 4 MB 以内的文件"
            }
        }
    }

    static func readFile(_ url: URL) throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: maxBytes + 1) ?? Data()
        guard data.count <= maxBytes else { throw Failure.tooLarge }
        return data
    }

    private static func directory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("Imported MIDI", isDirectory: true)
    }

    static func save(_ data: Data, title: String) throws {
        let folder = try directory()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let safeTitle = String(String.UnicodeScalarView(title.unicodeScalars.prefix(48)))
        try data.write(to: folder.appendingPathComponent("\(UUID().uuidString)-\(safeTitle).mid"), options: .atomic)
    }

    static func savedSongs() -> [PianoSong] {
        guard let folder = try? directory(),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [] }
        return files.sorted { $0.lastPathComponent < $1.lastPathComponent }.enumerated().compactMap { index, url in
            let title = String(url.deletingPathExtension().lastPathComponent.dropFirst(37))
            guard !title.isEmpty, let data = try? readFile(url) else { return nil }
            return try? parse(data, id: PianoSong.library.count + index, title: title)
        }
    }

    static func parse(_ data: Data, id: Int, title: String) throws -> PianoSong {
        guard data.count <= maxBytes else { throw Failure.tooLarge }
        var reader = Reader(data)
        guard try reader.number(4) == 0x4d546864 else { throw Failure.invalid }
        let headerSize = try reader.number(4)
        guard headerSize >= 6 else { throw Failure.invalid }
        let format = try reader.number(2)
        let trackCount = try reader.number(2)
        let division = try reader.number(2)
        guard format <= 1, division > 0, division < 0x8000 else { throw Failure.unsupported }
        guard trackCount > 0, trackCount <= 256, format != 0 || trackCount == 1 else { throw Failure.invalid }
        try reader.skip(headerSize - 6)

        var melody: [PlayedNote] = []
        var firstTempo: (tick: Int, micros: Int)?
        var firstMeter: (tick: Int, top: Int, bottom: Int)?
        for _ in 0..<trackCount {
            guard try reader.number(4) == 0x4d54726b else { throw Failure.invalid }
            let size = try reader.number(4)
            let previousLimit = reader.limit
            guard size <= reader.limit - reader.offset else { throw Failure.invalid }
            reader.limit = reader.offset + size
            let track = try readTrack(&reader)
            if track.notes.count > melody.count { melody = track.notes }
            if let tempo = track.tempo, firstTempo.map({ tempo.tick < $0.tick }) ?? true { firstTempo = tempo }
            if let meter = track.meter, firstMeter.map({ meter.tick < $0.tick }) ?? true { firstMeter = meter }
            reader.offset = reader.limit
            reader.limit = previousLimit
        }
        guard let first = melody.first else { throw Failure.empty }
        let meter = firstMeter?.top ?? 4
        let denominator = firstMeter?.bottom ?? 4
        let measureBeats = Double(meter) * 4 / Double(denominator)
        let low = melody.map(\.pitch).min() ?? 60
        let high = melody.map(\.pitch).max() ?? 83
        let offsets = [0, -12, 12, -24, 24, -36, 36, -48, 48, -60, 60, -72, 72]
        let shift = offsets.first { low + $0 >= 60 && high + $0 <= 83 } ?? 0
        let notes = melody.enumerated().map { index, played in
            let time = Double(played.start - first.start) / Double(division)
            let measure = Int(time / measureBeats)
            var pitch = played.pitch + shift
            while pitch < 60 { pitch += 12 }
            while pitch > 83 { pitch -= 12 }
            let duration = Double(played.end - played.start) / Double(division)
            return PianoNote(id: index, midi: pitch, finger: PianoPitch.suggestedFinger(pitch),
                             beats: duration, measure: measure, beat: time - Double(measure) * measureBeats)
        }
        guard let last = notes.last, last.measure < 10_000, notes.allSatisfy({ $0.beats < 10_000 })
        else { throw Failure.tooLarge }
        let tempo = firstTempo.map { Int((60_000_000 / Double($0.micros)).rounded()) } ?? 120
        return PianoSong(id: id, title: title, tempo: max(20, min(300, tempo)), meter: meter,
                         notes: notes, denominator: denominator)
    }

    private struct PlayedNote {
        let pitch: Int
        let start: Int
        let end: Int
    }

    private struct Track {
        var notes: [PlayedNote] = []
        var tempo: (tick: Int, micros: Int)?
        var meter: (tick: Int, top: Int, bottom: Int)?
    }

    private static func readTrack(_ reader: inout Reader) throws -> Track {
        var track = Track()
        var byStart: [Int: PlayedNote] = [:]
        var active: [Int: Int] = [:]
        var running = 0
        var tick = 0

        while reader.offset < reader.limit {
            tick += try reader.variable()
            guard tick <= 1_000_000_000 else { throw Failure.tooLarge }
            let first = try reader.number(1)
            let status = first < 128 ? running : first
            if first < 128 { reader.offset -= 1 }
            if status == 0xff {
                running = 0
                let type = try reader.number(1)
                let count = try reader.variable()
                guard count <= reader.limit - reader.offset else { throw Failure.invalid }
                let end = reader.offset + count
                if type == 0x2f {
                    guard count == 0 else { throw Failure.invalid }
                    break
                }
                if type == 0x51, count == 3, track.tempo == nil {
                    let micros = try reader.number(3)
                    if micros > 0 { track.tempo = (tick, micros) }
                }
                if type == 0x58, count == 4, track.meter == nil {
                    let numerator = try reader.number(1)
                    let power = try reader.number(1)
                    if (1...32).contains(numerator), power <= 4 { track.meter = (tick, numerator, 1 << power) }
                }
                reader.offset = end
            } else if status == 0xf0 || status == 0xf7 {
                running = 0
                let length = try reader.variable()
                try reader.skip(length)
            } else {
                guard (0x80...0xef).contains(status) else { throw Failure.invalid }
                running = status
                let command = status & 0xf0
                let pitch = try reader.channelByte()
                if command == 0xc0 || command == 0xd0 { continue }
                let velocity = try reader.channelByte()
                guard status & 0x0f != 9, command == 0x80 || command == 0x90 else { continue }
                let key = (status & 0x0f) * 128 + pitch
                if let start = active.removeValue(forKey: key), tick > start,
                   byStart[start].map({ $0.pitch <= pitch }) ?? true {
                    byStart[start] = PlayedNote(pitch: pitch, start: start, end: tick)
                    guard byStart.count <= 20_000 else { throw Failure.tooLarge }
                }
                if command == 0x90 && velocity > 0 { active[key] = tick }
            }
        }
        track.notes = byStart.values.sorted { $0.start < $1.start }
        return track
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0
        var limit: Int

        init(_ data: Data) {
            bytes = Array(data)
            limit = data.count
        }

        mutating func skip(_ count: Int) throws {
            guard count <= limit - offset else { throw Failure.invalid }
            offset += count
        }

        mutating func number(_ count: Int) throws -> Int {
            let start = offset
            try skip(count)
            return bytes[start..<offset].reduce(0) { ($0 << 8) | Int($1) }
        }

        mutating func channelByte() throws -> Int {
            let value = try number(1)
            guard value < 128 else { throw Failure.invalid }
            return value
        }

        mutating func variable() throws -> Int {
            var value = 0
            for _ in 0..<4 {
                let byte = try number(1)
                value = (value << 7) | (byte & 0x7f)
                if byte < 128 { return value }
            }
            throw Failure.invalid
        }
    }
}
