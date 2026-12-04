import SwiftUI

/// index.html의 PAL·paletteAt과 같은 시간대별 색. 새벽→낮→해질녘→저녁→밤으로 섞인다.
struct MeterPalette: Hashable {
    struct RGB: Hashable {
        var r: Double, g: Double, b: Double
        init(_ hex: UInt32) {
            r = Double((hex >> 16) & 0xFF) / 255
            g = Double((hex >> 8) & 0xFF) / 255
            b = Double(hex & 0xFF) / 255
        }
        init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
        func mix(_ o: RGB, _ t: Double) -> RGB {
            // 웹은 0~255 정수로 반올림해서 섞는다
            func m(_ a: Double, _ b: Double) -> Double { ((a * 255) + ((b * 255) - (a * 255)) * t).rounded() / 255 }
            return RGB(r: m(r, o.r), g: m(g, o.g), b: m(b, o.b))
        }
        var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
        var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    }

    var bg: RGB, ink: RGB, ink2: RGB, mid: RGB, light: RGB, line: RGB, hair: RGB, acc: RGB

    var isDark: Bool { bg.luminance < 0.4 }

    func mix(_ o: MeterPalette, _ t: Double) -> MeterPalette {
        MeterPalette(bg: bg.mix(o.bg, t), ink: ink.mix(o.ink, t), ink2: ink2.mix(o.ink2, t), mid: mid.mix(o.mid, t),
                     light: light.mix(o.light, t), line: line.mix(o.line, t), hair: hair.mix(o.hair, t), acc: acc.mix(o.acc, t))
    }

    static let dawn = MeterPalette(bg: RGB(0xF2EFE9), ink: RGB(0x161513), ink2: RGB(0x55524C), mid: RGB(0x68655E),
                                   light: RGB(0xBEBAB1), line: RGB(0x8A8780), hair: RGB(0xDCD7CD), acc: RGB(0xFF7A1A))
    static let day = MeterPalette(bg: RGB(0xEBEBE8), ink: RGB(0x141414), ink2: RGB(0x54544F), mid: RGB(0x686864),
                                  light: RGB(0xBDBDB8), line: RGB(0x848480), hair: RGB(0xD6D6D2), acc: RGB(0xFF5B1F))
    static let dusk = MeterPalette(bg: RGB(0xE9E4DD), ink: RGB(0x171513), ink2: RGB(0x57524C), mid: RGB(0x69635C),
                                   light: RGB(0xBFB8AE), line: RGB(0x847F78), hair: RGB(0xD8D1C6), acc: RGB(0xF2461C))
    static let eve = MeterPalette(bg: RGB(0xDCDBD8), ink: RGB(0x121212), ink2: RGB(0x4C4C48), mid: RGB(0x5E5E5A),
                                  light: RGB(0xB0B0AB), line: RGB(0x7A7A77), hair: RGB(0xC8C8C4), acc: RGB(0xE83A1E))
    static let night = MeterPalette(bg: RGB(0x151514), ink: RGB(0xECECE7), ink2: RGB(0xBDBDB7), mid: RGB(0x97978F),
                                    light: RGB(0x4C4C49), line: RGB(0x666662), hair: RGB(0x2D2D2B), acc: RGB(0xFF6A30))

    private static let keys: [(Int, MeterPalette)] = [
        (330, .dawn), (480, .dawn), (720, .day), (1020, .day), (1110, .dusk), (1200, .eve), (1260, .eve)
    ]

    static func at(_ date: Date, calendar: Calendar = .current) -> MeterPalette {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        if m < 330 || m >= 1260 { return .night }
        for i in 0..<(keys.count - 1) {
            let (m0, p0) = keys[i], (m1, p1) = keys[i + 1]
            if m >= m0 && m < m1 { return p0.mix(p1, Double(m - m0) / Double(m1 - m0)) }
        }
        return .eve
    }

    /// 시간대 이름 (웹의 phaseOf)
    static func phaseName(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return m < 330 || m >= 1260 ? "밤" : m < 660 ? "아침" : m < 1020 ? "낮" : "저녁"
    }

    /// 다음으로 색이 눈에 띄게 바뀌는 시각 (위젯 타임라인용, 30분 간격)
    static func nextChange(after date: Date, calendar: Calendar = .current) -> Date {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let step = 30 - m % 30
        let d = calendar.date(byAdding: .minute, value: step, to: date) ?? date.addingTimeInterval(1800)
        return calendar.dateInterval(of: .minute, for: d)?.start ?? d
    }
}

extension MeterPalette.RGB {
    /// "#RRGGBB" → RGB
    init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(v)
    }
}
