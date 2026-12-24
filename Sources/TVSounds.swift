import AVFAudio
import Foundation

/// Controller Mode's sounds: soft tones made here from a few notes, so there are no audio files to license or ship.
enum TVSound: CaseIterable {
    case move, tab, select, back, launch, open, close

    /// The sound for a command, or nil when nothing happened, such as a move at the edge of the grid.
    static func after(_ command: TVMode.Command, changed: Bool, launched: Bool) -> TVSound? {
        switch command {
        case .select: return launched ? .launch : .select
        case .up, .down, .left, .right: return changed ? .move : nil
        case .previousTab, .nextTab: return changed ? .tab : nil
        case .menu: return changed ? .select : nil
        case .back: return changed ? .back : nil
        case .stop: return nil   // plays Back only where a game is really stopped
        }
    }

    struct Note { let pitch, start, length, level: Double; var attack = 0.006 }

    var notes: [Note] {
        switch self {
        case .move: return [Note(pitch: 988, start: 0, length: 0.08, level: 0.16)]
        case .tab: return [Note(pitch: 587, start: 0, length: 0.14, level: 0.14), Note(pitch: 880, start: 0.02, length: 0.14, level: 0.12)]
        case .select: return [Note(pitch: 659, start: 0, length: 0.16, level: 0.18), Note(pitch: 988, start: 0.05, length: 0.24, level: 0.18)]
        case .back: return [Note(pitch: 784, start: 0, length: 0.14, level: 0.16), Note(pitch: 523, start: 0.05, length: 0.22, level: 0.18)]
        case .launch: return Self.chord([392, 587, 784, 1175], every: 0.08, length: 1.1, attack: 0.02)
        case .open: return Self.chord([294, 440, 587, 880], every: 0.1, length: 1.0, attack: 0.05)
        case .close: return Self.chord([880, 587, 440, 294], every: 0.07, length: 0.6, attack: 0.02)
        }
    }

    private static func chord(_ pitches: [Double], every: Double, length: Double, attack: Double) -> [Note] {
        pitches.enumerated().map { Note(pitch: $1, start: Double($0) * every, length: length, level: 0.12, attack: attack) }
    }

    static let rate = 44_100

    /// Samples from -1 to 1. Each note swells in, fades out and ends at silence, so nothing clicks.
    func samples() -> [Double] {
        let notes = notes, rate = Double(Self.rate)
        var out = [Double](repeating: 0, count: Int((notes.map { $0.start + $0.length }.max() ?? 0) * rate) + 1)
        for n in notes {
            let first = Int(n.start * rate)
            for i in 0..<Int(n.length * rate) {
                let t = Double(i) / rate, left = 1 - t / n.length
                let swell = t < n.attack ? 0.5 - 0.5 * cos(.pi * t / n.attack) : 1
                let phase = 2 * .pi * n.pitch * t
                let tone = sin(phase) + 0.18 * sin(2 * phase) * left + 0.05 * sin(3 * phase) * left * left
                out[first + i] += n.level * swell * left * left * exp(-2.5 * t / n.length) * tone
            }
        }
        return out
    }

    /// The samples as a 16-bit mono WAV file, which is what AVAudioPlayer reads.
    func wav() -> Data {
        var data = Data()
        func add<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        let pcm = samples().map { Int16(min(max($0, -1), 1) * 32_767) }
        data.append(contentsOf: Array("RIFF".utf8)); add(UInt32(36 + pcm.count * 2)); data.append(contentsOf: Array("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(Self.rate)); add(UInt32(Self.rate * 2)); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(UInt32(pcm.count * 2))
        pcm.forEach(add)
        return data
    }
}

/// Plays them off the main thread: waking the Mac's sound output can take a moment, and the interface must not wait.
final class TVSoundPlayer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "ferry.tv-sounds", qos: .userInteractive)
    private var players: [TVSound: [AVAudioPlayer]] = [:]   // only used on the queue
    private var turn = 0

    func play(_ sound: TVSound) {
        guard UserDefaults.standard.bool(forKey: TVMode.soundsKey) else { return }
        queue.async { [self] in
            if players[sound] == nil {
                let wav = sound.wav()
                players[sound] = (0..<3).compactMap { _ in try? AVAudioPlayer(data: wav) }   // a quick repeat doesn't cut off the last one
            }
            guard let all = players[sound], !all.isEmpty else { return }
            turn += 1
            let player = all[turn % all.count]
            player.currentTime = 0
            player.play()
        }
    }
}
