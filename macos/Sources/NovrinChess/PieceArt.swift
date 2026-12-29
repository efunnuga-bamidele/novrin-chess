import AppKit
import ChessCore
import NovrinUI
import SwiftUI

// SwiftUI and Swift have types of the same names
typealias Settings = ChessCore.Settings
typealias Position = ChessCore.Position

extension CGColor {
    static func hex(_ h: UInt32, _ alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: alpha)
    }
}

/// All pieces, drawn in code on a field of 100 × 100 with y going down.
@MainActor enum PieceArt {
    private static var kept: [String: CGImage] = [:]
    /// One piece for a square of so many pixels.
    static func image(_ p: Piece, _ style: Settings.Style, pixels: Int) -> CGImage {
        let key = "\(style) \(p.side) \(p.kind) \(pixels)"
        if let k = kept[key] { return k }
        if kept.count > 240 { kept = [:] }
        let c = canvas(pixels, pixels), k = Double(pixels) / 100
        c.translateBy(x: 0, y: Double(pixels))
        c.scaleBy(x: k, y: -k)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        switch style {
        case .carved: carved(p, c, k)
        case .classic: classic(p, c)
        case .simple: simple(p, c)
        }
        let i = c.makeImage()!
        kept[key] = i
        return i
    }
    static func canvas(_ w: Int, _ h: Int) -> CGContext {
        CGContext(data: nil, width: max(1, w), height: max(1, h), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    private static func path(_ svg: String) -> CGPath {
        guard let p = SVGPath.parse(svg) else { preconditionFailure("not a path: \(svg)") }
        return p.cgPath
    }
    private static func ball(_ x: Double, _ y: Double, _ r: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil) }
    private static func gradient(_ stops: [(CGColor, Double)]) -> CGGradient { CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.0) as CFArray, locations: stops.map { CGFloat($0.1) })! }

    // MARK: Carved: turned on a lathe, with light from the upper left

    /// Half the width at some heights; the shape is the same on both sides. A point with `true` is a corner.
    private static func turned(_ points: [(Double, Double, Bool)]) -> CGPath {
        let p = CGMutablePath()
        func side(_ sign: Double, _ all: [(Double, Double, Bool)], isFirst: Bool) {
            let q = all.map { CGPoint(x: 50 + sign * $0.1, y: $0.0) }
            if isFirst { p.move(to: q[0]) } else { p.addLine(to: q[0]) }
            for i in 0..<(q.count - 1) {
                let a = all[i].2 ? q[i] : q[max(0, i - 1)], d = all[i + 1].2 ? q[i + 1] : q[min(q.count - 1, i + 2)], b = q[i], c = q[i + 1]
                if all[i].2, all[i + 1].2 { p.addLine(to: c); continue }
                p.addCurve(to: c, control1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6), control2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
            }
        }
        side(1, points, isFirst: true)
        side(-1, points.reversed(), isFirst: false)
        p.closeSubpath()
        return p
    }
    /// The foot that all share: `w` is half its width.
    private static func foot(_ w: Double, from y: Double) -> [(Double, Double, Bool)] {
        [(y, w * 0.62, false), (y + 3.5, w * 0.8, true), (y + 7, w * 0.84, true), (y + 8, w * 0.8, true), (y + 11.5, w * 0.98, false), (y + 15, w, false), (y + 18, w, true)]
    }
    static let horse = "M31 74C31 64 41 60 45.5 50C40 53.5 36 55.5 32 57.5C27.5 60 22.5 57.5 21 53C19.5 48.5 22.5 45.5 25.5 41.5C29 36.5 29.5 30 35.5 24.5L35 14.5L44 20C61 20.5 74 34 74 55C74 63 72 69 71 74Z"
    private struct Turned { var parts: [CGPath], rings: [(Double, Double)], cuts: [CGPath] = [], lines: [CGPath] = [] }
    private static let shapes: [Kind: Turned] = [
        .pawn: Turned(parts: [turned([(43, 8, true), (45, 7.5, false), (56, 7.5, false), (66, 10.5, false)] + foot(23, from: 72)), turned([(39.5, 8, true), (40.5, 12.5, false), (43, 13, false), (45.5, 8, true)]), ball(50, 30, 11.5)], rings: [(79, 18), (80, 18.4)]),
        .rook: Turned(parts: [turned([(36, 14.5, true), (40, 12.5, false), (54, 13, false), (66, 16, false)] + foot(26, from: 72)), turned([(17, 20.5, true), (31, 20.5, true), (36, 16, false), (38.5, 14, true)])], rings: [(79, 20.8), (80, 21), (31, 20.5)],
                      cuts: [CGPath(rect: CGRect(x: 40.5, y: 14, width: 5, height: 9.5), transform: nil), CGPath(rect: CGRect(x: 54.5, y: 14, width: 5, height: 9.5), transform: nil)]),
        .bishop: Turned(parts: [turned([(44, 8, true), (48, 7.5, false), (56, 8, false), (66, 11.5, false)] + foot(24.5, from: 72)), turned([(41, 9, true), (42.5, 15, false), (45, 15.5, false), (48, 8, true)]), turned([(15, 1.5, true), (20, 7, false), (30, 12, false), (38, 10.5, false), (42.5, 8.5, true)]), ball(50, 12.5, 4)], rings: [(79, 19.5), (80, 19.8)],
                        lines: [path("M53 19L59 30")]),
        .queen: Turned(parts: [turned([(44, 9, true), (49, 8, false), (57, 8.5, false), (66, 12.5, false)] + foot(26.5, from: 72)), turned([(43, 10, true), (44.5, 16, false), (47, 16.5, false), (50, 9, true)]), turned([(39, 9, true), (40, 13, false), (42, 13.5, false), (44, 9, true)]),
                              path("M35 21L31 16.5L40.5 40H59.5L69 16.5L65 21L59.5 14.5L55 20L50 13.5L45 20L40.5 14.5Z"), ball(50, 10, 4.2)], rings: [(79, 21.2), (80, 21.5), (37, 10)]),
        .king: Turned(parts: [turned([(44, 9.5, true), (49, 8.5, false), (57, 9, false), (66, 13, false)] + foot(27, from: 72)), turned([(43, 10, true), (44.5, 16.5, false), (47, 17, false), (50, 9.5, true)]), turned([(39, 9.5, true), (40, 13.5, false), (42, 14, false), (44, 9.5, true)]),
                             turned([(17.5, 3, true), (19.5, 11, false), (23, 15.5, false), (28, 14.5, false), (40, 10, true)]), path("M47.8 18V13.2H43.2V8.8H47.8V3.8H52.2V8.8H56.8V13.2H52.2V18Z")], rings: [(79, 21.6), (80, 22), (37, 10.6)]),
        .knight: Turned(parts: [turned(foot(25.5, from: 72)), path(horse)], rings: [(79, 20.4), (80, 20.7)], lines: [path("M50 23.5C62 27 67 40 66.5 56"), path("M46 30C56 34 60 44 59 58"), path("M24.5 53.5C28 53.5 30.5 52.5 33 50.5")]),
    ]

    private static func carved(_ p: Piece, _ c: CGContext, _ k: Double) {
        let isWhite = p.side == .white, s = shapes[p.kind]!
        let all = CGMutablePath()
        for q in s.parts { all.addPath(q) }
        // Its shadow on the board
        c.saveGState()
        c.setShadow(offset: CGSize(width: 3 * k, height: -2 * k), blur: 5 * k, color: .hex(0x000000, 0.55))
        c.setFillColor(.hex(0x1A0E06, 0.9))
        c.fillEllipse(in: CGRect(x: 26, y: 82, width: 48, height: 8.5))
        c.restoreGState()
        let tones: [(CGColor, Double)] = isWhite ? [(.hex(0xD8C093), 0), (.hex(0xFFF6DF), 0.27), (.hex(0xF6E4BD), 0.5), (.hex(0xCDAE78), 0.8), (.hex(0x9C7A48), 1)]
            : [(.hex(0x4A2A1C), 0), (.hex(0x9A6244), 0.25), (.hex(0x5E3524), 0.48), (.hex(0x33190F), 0.78), (.hex(0x1C0C07), 1)]
        let edge: CGColor = isWhite ? .hex(0x5A3F1C) : .hex(0x120703), groove: CGColor = isWhite ? .hex(0x7A5826, 0.75) : .hex(0x0C0402, 0.85), light: CGColor = isWhite ? .hex(0xFFFFFF, 0.75) : .hex(0xE2AE88, 0.5)
        // A thin light rim, so dark wood stays clear on dark wood
        if !isWhite { c.addPath(all); c.setStrokeColor(.hex(0xF0CFA6, 0.5)); c.setLineWidth(4); c.strokePath() }
        for (n, q) in s.parts.enumerated() {
            let b = q.boundingBoxOfPath
            c.saveGState()
            c.addPath(q)
            c.clip()
            c.drawLinearGradient(gradient(tones), start: CGPoint(x: b.minX, y: b.minY), end: CGPoint(x: b.maxX, y: b.minY + b.height * 0.12), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            // Darker below, where less light comes
            c.drawLinearGradient(gradient([(.hex(0x000000, 0), 0), (.hex(0x000000, isWhite ? 0.16 : 0.28), 1)]), start: CGPoint(x: 0, y: b.minY + b.height * 0.35), end: CGPoint(x: 0, y: b.maxY), options: [])
            // A soft gleam
            let w = max(3, b.width * 0.2), h = max(5, b.height * 0.42), x = b.minX + b.width * 0.29, y = b.minY + b.height * (p.kind == .knight && n == 1 ? 0.45 : 0.36)
            c.saveGState()
            c.translateBy(x: x, y: y)
            c.scaleBy(x: w / h, y: 1)
            c.drawRadialGradient(gradient([(light, 0), (light.copy(alpha: 0)!, 1)]), startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: h, options: [])
            c.restoreGState()
            c.restoreGState()
            c.addPath(q)
            c.setStrokeColor(edge.copy(alpha: 0.85)!)
            c.setLineWidth(1.5)
            c.strokePath()
        }
        for q in s.cuts {
            c.addPath(q)
            c.setFillColor(isWhite ? .hex(0x6B4A20) : .hex(0x0E0503))
            c.fillPath()
        }
        c.saveGState()
        c.addPath(all)
        c.clip(using: .winding)
        for (y, w) in s.rings {
            c.setStrokeColor(groove)
            c.setLineWidth(1)
            c.move(to: CGPoint(x: 50 - w, y: y)); c.addQuadCurve(to: CGPoint(x: 50 + w, y: y), control: CGPoint(x: 50, y: y + 2.4))
            c.strokePath()
        }
        c.restoreGState()
        for q in s.lines {
            c.addPath(q); c.setStrokeColor(groove); c.setLineWidth(p.kind == .bishop ? 2.6 : 1.7); c.strokePath()
        }
        if p.kind == .knight {
            c.addPath(ball(38, 33, 2.4)); c.setFillColor(isWhite ? .hex(0x3A2408) : .hex(0xF0C9A4)); c.fillPath()
            c.addPath(ball(25.3, 49, 1.3)); c.setFillColor(groove); c.fillPath()
        }
    }

    // MARK: Classic: lines as in a chess book

    private static let base = "M24 81.5C24 78.5 26 77 29 77H71C74 77 76 78.5 76 81.5V88H24Z"
    private static let book: [Kind: (body: [String], lines: [String])] = [
        .pawn: (["M50 22A12 12 0 0 1 58.6 42.4C61.5 43.6 63 45.6 62.5 48H57C58.5 60 65 66 70 77H30C35 66 41.5 60 43 48H37.5C37 45.6 38.5 43.6 41.4 42.4A12 12 0 0 1 50 22Z", base], []),
        .rook: (["M27 17H38V24H45V17H55V24H62V17H73V34L65 41V67L70 77H30L35 67V41L27 34Z", base], ["M31 34H69", "M36 42H64", "M36 66H64"]),
        .knight: (["M30 77C29 65 42 60 46 49C40 53 36 55.5 31.5 58C26 61 20 57.5 18.5 52C17 46.5 21 43.5 24 39C28 33 28 27 34.5 21.5L33.5 10L43.5 17.5C63 18 77 34 76.5 58C76.3 66 74 71 73 77Z", base], ["M50 22C64 27 70 42 69 66", "M22 53C26 53.5 29 52 32 49.5"]),
        .bishop: (["M50 6.5A5 5 0 0 1 53.2 15.3C61 21 66.5 29 66.5 37C66.5 44 63 48.5 59.5 51.5L64 57.5H58C59.5 66 65 70 70 77H30C35 70 40.5 66 42 57.5H36L40.5 51.5C37 48.5 33.5 44 33.5 37C33.5 29 39 21 46.8 15.3A5 5 0 0 1 50 6.5Z", base], ["M50 25V41", "M42 33H58", "M41 51.5H59", "M42 57.5H58"]),
        .queen: (["M17 24L30 46L33.5 17L43.5 43L50 13L56.5 43L66.5 17L70 46L83 24L73 61C71.5 66 71.5 71 73 77H27C28.5 71 28.5 66 27 61Z", base], ["M27.5 61.5C42 57 58 57 72.5 61.5", "M28.5 69C42 65.5 58 65.5 71.5 69"]),
        .king: (["M47 25V17.5H40.5V11.5H47V5H53V11.5H59.5V17.5H53V25Z", "M50 24C57 24 60 30 58.5 37C64 32 78 30 82 40C86 50 77 58 73 62V77H27V62C23 58 14 50 18 40C22 30 36 32 41.5 37C40 30 43 24 50 24Z", base], ["M50 60V44C49 38 38 34 29 38C21.5 42 24.5 51 32 58", "M50 44C51 38 62 34 71 38C78.5 42 75.5 51 68 58", "M27.5 62C42 57.5 58 57.5 72.5 62", "M28 69.5C42 66 58 66 72 69.5"]),
    ]
    private static func classic(_ p: Piece, _ c: CGContext) {
        let isWhite = p.side == .white, s = book[p.kind]!
        let ink: CGColor = .hex(0x17130F), fill: CGColor = isWhite ? .hex(0xFFFEFA) : .hex(0x2A2623), line: CGColor = isWhite ? ink : .hex(0xF5F0E6)
        let bodies = s.body.map(path) + (p.kind == .queen ? [ball(17, 21.5, 4.2), ball(33.5, 14.5, 4.2), ball(50, 10.5, 4.2), ball(66.5, 14.5, 4.2), ball(83, 21.5, 4.2)] : [])
        // A light rim keeps black pieces clear on dark squares
        for b in bodies { c.addPath(b); c.setStrokeColor(isWhite ? .hex(0x17130F, 0.25) : .hex(0xFFFFFF, 0.55)); c.setLineWidth(isWhite ? 6 : 6); c.strokePath() }
        for b in bodies { c.addPath(b); c.setFillColor(fill); c.setStrokeColor(ink); c.setLineWidth(3.6); c.drawPath(using: .fillStroke) }
        for l in s.lines { c.addPath(path(l)); c.setStrokeColor(line); c.setLineWidth(2.7); c.strokePath() }
        c.addPath(path("M29 82.5H71")); c.setStrokeColor(line); c.setLineWidth(isWhite ? 0 : 2.4); if !isWhite { c.strokePath() } else { c.beginPath() }
        if p.kind == .knight { c.addPath(ball(37, 32, 2.8)); c.setFillColor(line); c.fillPath() }
    }

    // MARK: Simple: bold flat shapes

    private static let plain: [Kind: [String]] = [
        .pawn: ["M50 27a14.5 14.5 0 1 1 -.1 0Z", "M50 52C63 52 70 64 72 82H28C30 64 37 52 50 52Z"],
        .rook: ["M27 20H39V30H45V20H55V30H61V20H73V44H67V62H74V82H26V62H33V44H27Z"],
        .knight: ["M30 82V66L46 48L30 55L19 47L33 24V11L46 18H52C68 20 75 36 75 54V82Z"],
        .bishop: ["M50 11C65 25 71 36 71 46C71 55 66 61 60 64H40C34 61 29 55 29 46C29 36 35 25 50 11Z", "M33 68H67L73 82H27Z"],
        .queen: ["M18 22L33 42L50 14L67 42L82 22L74 64H26Z", "M27 68H73V82H27Z"],
        .king: ["M44 9H56V19H66V30H56V38H44V30H34V19H44Z", "M22 40H78L72 64H28Z", "M27 68H73V82H27Z"],
    ]
    private static func simple(_ p: Piece, _ c: CGContext) {
        let isWhite = p.side == .white, bodies = plain[p.kind]!.map(path)
        let fill: CGColor = isWhite ? .hex(0xFFFFFF) : .hex(0x20242E), edge: CGColor = isWhite ? .hex(0x20242E) : .hex(0xFFFFFF, 0.92)
        c.translateBy(x: 0, y: 3)
        for b in bodies { c.addPath(b); c.setStrokeColor(edge); c.setLineWidth(8.5); c.strokePath() }
        for b in bodies { c.addPath(b); c.setFillColor(fill); c.setStrokeColor(fill); c.setLineWidth(2.2); c.drawPath(using: .fillStroke) }
        c.setStrokeColor(edge)
        c.setFillColor(edge)
        switch p.kind {
        case .bishop: c.setLineWidth(5); c.addPath(path("M52 30L60 45")); c.strokePath()
        case .knight: c.addPath(ball(42, 32, 3.8)); c.fillPath()
        default: break
        }
    }
}
