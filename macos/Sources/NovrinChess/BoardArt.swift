import AppKit
import ChessCore

/// The boards, worked out in code. Nothing photographed.
@MainActor enum BoardArt {
    struct Look { let light, dark, frame, frameEdge, names: UInt32; let grain: Double }
    static func look(_ t: Settings.Table, isLight: Bool) -> Look {
        switch (t, isLight) {
        case (.walnut, true): Look(light: 0xEBCFA0, dark: 0xB07A4A, frame: 0x7A4A28, frameEdge: 0x5A3318, names: 0xF8E3C0, grain: 1)
        case (.walnut, false): Look(light: 0xC9A06C, dark: 0x7B4A2B, frame: 0x3E2213, frameEdge: 0x241209, names: 0xE4C08E, grain: 1)
        case (.meadow, true): Look(light: 0xF1F0D8, dark: 0x7FA262, frame: 0x4F7040, frameEdge: 0x3A5530, names: 0xF4F6DF, grain: 0.18)
        case (.meadow, false): Look(light: 0xC6CDA8, dark: 0x557A48, frame: 0x26402A, frameEdge: 0x16281A, names: 0xD5E0B8, grain: 0.18)
        case (.slate, true): Look(light: 0xE3E8EE, dark: 0x8397AD, frame: 0x54677E, frameEdge: 0x3C4C60, names: 0xF0F5FA, grain: 0.3)
        case (.slate, false): Look(light: 0xA9B7C6, dark: 0x54677D, frame: 0x242F3D, frameEdge: 0x141B25, names: 0xC6D4E2, grain: 0.3)
        }
    }
    /// Smooth noise from 0 to 1.
    private nonisolated static func noise(_ x: Double, _ y: Double, _ seed: UInt64) -> Double {
        func at(_ a: Int, _ b: Int) -> Double {
            var n = UInt64(bitPattern: Int64(a &* 73_856_093 ^ b &* 19_349_663)) ^ seed &* 0x9E37_79B9_7F4A_7C15
            n = (n ^ n >> 31) &* 0xBF58_476D_1CE4_E5B9
            return Double((n ^ n >> 29) & 0xFFFF) / 65_535
        }
        let a = Int(x.rounded(.down)), b = Int(y.rounded(.down)), u = x - Double(a), v = y - Double(b), s = u * u * (3 - 2 * u), t = v * v * (3 - 2 * v)
        return (at(a, b) * (1 - s) + at(a + 1, b) * s) * (1 - t) + (at(a, b + 1) * (1 - s) + at(a + 1, b + 1) * s) * t
    }
    /// The board without pieces. `side`: all of it, `frame`: its border, both in pixels; the squares fill the rest in whole pixels.
    static func make(_ t: Settings.Table, isLight: Bool, side: Int, frame: Int, hasNames: Bool, isTurned: Bool, scale: Double) -> CGImage {
        let c = PieceArt.canvas(side, side), l = look(t, isLight: isLight), cell = (side - 2 * frame) / 8
        func part(_ h: UInt32) -> (Double, Double, Double) { (Double(h >> 16 & 255), Double(h >> 8 & 255), Double(h & 255)) }
        nonisolated(unsafe) let data = c.data!.assumingMemoryBound(to: UInt8.self)
        let row = c.bytesPerRow, k = 100 / Double(max(1, cell))
        let light = part(l.light), dark = part(l.dark), border = part(l.frame), grain = l.grain
        DispatchQueue.concurrentPerform(iterations: side) { y in
            for x in 0..<side {
                let i = (x - frame) >= 0 ? (x - frame) / cell : -1, j = (y - frame) >= 0 ? (y - frame) / cell : -1
                let isInside = (0..<8).contains(i) && (0..<8).contains(j)
                let isDark = (i + j) & 1 == 1, base = isInside ? isDark ? dark : light : border
                // Each square is cut from another piece of wood or stone
                let seed: UInt64 = isInside ? UInt64(i * 8 + j + 11) : 5, u = Double(x) * k, v = Double(y) * k
                var d = 0.0
                switch t {
                case .walnut:
                    let isUp = isInside ? isDark : x < frame || x >= side - frame
                    let a = isUp ? v : u, b = isUp ? u : v, bend = noise(a / 90, b / 45, seed) * 26
                    let rings = sin((b + bend) * 0.32 + noise(a / 160, b / 14, seed) * 5)
                    d = rings * 0.045 + (noise(a / 34, b / 1.7, seed) - 0.5) * 0.12 + (noise(a / 130, b / 60, seed) - 0.5) * 0.14
                case .meadow: d = (noise(u / 3, v / 3, seed) - 0.5) * 0.12
                case .slate: d = (noise(u / 60, v / 36, seed) - 0.5) * 0.24 + (noise(u / 9, v / 7, seed) - 0.5) * 0.16 + (noise(u / 2, v / 2, seed) - 0.5) * 0.12
                }
                if t == .slate || t == .meadow { d *= grain * 1.6 }
                let f = 1 + d, o = y * row + x * 4
                data[o] = UInt8(max(0, min(255, base.0 * f))); data[o + 1] = UInt8(max(0, min(255, base.1 * f))); data[o + 2] = UInt8(max(0, min(255, base.2 * f))); data[o + 3] = 255
            }
        }
        c.translateBy(x: 0, y: Double(side))
        c.scaleBy(x: 1, y: -1)
        let inner = CGRect(x: frame, y: frame, width: cell * 8, height: cell * 8)
        // The squares lie a little lower than the frame
        c.setStrokeColor(.hex(l.frameEdge, 0.9)); c.setLineWidth(2 * scale); c.stroke(inner.insetBy(dx: -scale, dy: -scale))
        c.saveGState()
        c.clip(to: inner)
        c.setShadow(offset: CGSize(width: 1.5 * scale, height: -2 * scale), blur: 5 * scale, color: .hex(0x000000, 0.5))
        c.setStrokeColor(.hex(l.frameEdge)); c.setLineWidth(3 * scale); c.stroke(inner.insetBy(dx: -2 * scale, dy: -2 * scale))
        c.restoreGState()
        // Light falls on the edge from the upper left
        let all = CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: scale, dy: scale)
        c.setLineWidth(1.5 * scale)
        c.setStrokeColor(.hex(0xFFFFFF, 0.28)); c.move(to: CGPoint(x: all.minX, y: all.maxY)); c.addLine(to: all.origin); c.addLine(to: CGPoint(x: all.maxX, y: all.minY)); c.strokePath()
        c.setStrokeColor(.hex(0x000000, 0.35)); c.move(to: CGPoint(x: all.maxX, y: all.minY)); c.addLine(to: CGPoint(x: all.maxX, y: all.maxY)); c.addLine(to: CGPoint(x: all.minX, y: all.maxY)); c.strokePath()
        guard hasNames, Double(frame) > 11 * scale else { return c.makeImage()! }
        let old = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        let font = NSFont.systemFont(ofSize: min(Double(frame) * 0.6, 15 * scale), weight: .semibold)
        let words: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(cgColor: .hex(l.names))!]
        for n in 0..<8 {
            let file = String(UnicodeScalar(UInt8(97 + (isTurned ? 7 - n : n)))) as NSString, rank = "\(isTurned ? n + 1 : 8 - n)" as NSString, middle = Double(frame + n * cell) + Double(cell) / 2
            let a = file.size(withAttributes: words), b = rank.size(withAttributes: words)
            file.draw(at: CGPoint(x: middle - a.width / 2, y: Double(side) - Double(frame) / 2 - a.height / 2), withAttributes: words)
            rank.draw(at: CGPoint(x: Double(frame) / 2 - b.width / 2, y: middle - b.height / 2), withAttributes: words)
        }
        NSGraphicsContext.current = old
        return c.makeImage()!
    }
}
