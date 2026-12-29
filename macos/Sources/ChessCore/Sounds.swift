import Foundation

/// The app's sounds, worked out from sine waves and noise. Nothing recorded.
public enum Sound: String, CaseIterable, Sendable {
    case move, take, check, castle, no, right, end

    public static let rate = 44_100
    /// Between -1 and 1.
    public var wave: [Float] {
        var out: [Double] = [], dice = Dice(42)
        func add(at start: Double, _ seconds: Double, _ f: (Double) -> Double) {
            let from = Int(start * Double(Self.rate)), count = Int(seconds * Double(Self.rate))
            if out.count < from + count { out += Array(repeating: 0, count: from + count - out.count) }
            for i in 0..<count {
                let t = Double(i) / Double(Self.rate)
                // The last hundredth of a second fades to nothing
                out[from + i] += f(t) * min(1, Double(count - i) / 441)
            }
        }
        /// Two hard things that touch.
        func click(at t0: Double, _ pitch: Double, _ loud: Double) {
            var low = 0.0
            add(at: t0, 0.09) { t in
                let noise = Double(dice.below(20_001)) / 10_000 - 1
                low += 0.45 * (noise - low)
                let body = sin(2 * .pi * pitch * t) * exp(-t * 95) + 0.6 * sin(2 * .pi * pitch * 2.41 * t) * exp(-t * 150) + 0.3 * sin(2 * .pi * pitch * 0.52 * t) * exp(-t * 60)
                return loud * min(1, t * 2_500) * (0.55 * body + 0.35 * low * exp(-t * 420))
            }
        }
        /// A soft wooden bell.
        func bell(at t0: Double, _ pitch: Double, _ loud: Double, _ long: Double) {
            add(at: t0, long) { t in loud * min(1, t * 300) * exp(-t * 5 / long) * (sin(2 * .pi * pitch * t) + 0.22 * exp(-t * 9) * sin(2 * .pi * pitch * 3.93 * t)) }
        }
        // Wood on wood: lower and softer than a hard tile
        switch self {
        case .move: click(at: 0, 520, 0.42)
        case .take: click(at: 0, 610, 0.34); click(at: 0.06, 440, 0.44)
        case .check: click(at: 0, 520, 0.4); bell(at: 0.04, 659.26, 0.12, 0.6)
        case .castle: click(at: 0, 500, 0.4); click(at: 0.13, 560, 0.36)
        case .no: click(at: 0, 260, 0.3)
        case .right: bell(at: 0, 659.26, 0.12, 0.6); bell(at: 0.1, 987.77, 0.1, 0.8)
        case .end: for (n, p) in [392, 523.25, 659.26, 783.99].enumerated() { bell(at: Double(n) * 0.17, p, 0.14, 1.5) }
        }
        return out.map(Float.init)
    }
    /// The same as a WAV file, one channel, 16 bits.
    public var file: Data {
        let samples = wave.map { Int16(max(-1, min(1, $0)) * 32_767) }
        var d = Data()
        func number<T: FixedWidthInteger>(_ n: T) { withUnsafeBytes(of: n.littleEndian) { d.append(contentsOf: $0) } }
        d.append(Data("RIFF".utf8)); number(UInt32(36 + samples.count * 2)); d.append(Data("WAVEfmt ".utf8))
        number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(Self.rate)); number(UInt32(Self.rate * 2)); number(UInt16(2)); number(UInt16(16))
        d.append(Data("data".utf8)); number(UInt32(samples.count * 2))
        for s in samples { number(s) }
        return d
    }
}
