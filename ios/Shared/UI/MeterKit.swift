import SwiftUI

// 위젯·라이브 액티비티·앱 미리보기가 함께 쓰는 그리기 부품.
// 글꼴과 색, 픽셀 숫자, 다이얼은 index.html과 같은 규칙을 따른다.

enum MeterFont {
    enum Weight { case regular, medium }
    /// IBM Plex Mono (숫자·라벨)
    static func mono(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
        .custom(weight == .medium ? "IBMPlexMono-Medm" : "IBMPlexMono", fixedSize: size)
    }
    /// IBM Plex Sans KR Medium (일정 제목)
    static func sans(_ size: CGFloat) -> Font {
        .custom("IBMPlexSansKR-Medm", fixedSize: size)
    }
}

/// 실제로 칠할 색. 잠금화면처럼 시스템이 단색으로 칠하는 곳에서는 primary/secondary로 바꾼다.
struct MeterInk {
    var bg: Color, ink: Color, ink2: Color, mid: Color, light: Color, line: Color, hair: Color, acc: Color
    var monochrome: Bool
    var dark: Bool

    init(_ p: MeterPalette) {
        bg = p.bg.color; ink = p.ink.color; ink2 = p.ink2.color; mid = p.mid.color
        light = p.light.color; line = p.line.color; hair = p.hair.color; acc = p.acc.color
        monochrome = false; dark = p.isDark
    }

    private init(vibrant: Bool) {
        bg = .clear; ink = .primary; ink2 = .primary.opacity(0.8); mid = .secondary
        light = .primary.opacity(0.35); line = .primary.opacity(0.5); hair = .primary.opacity(0.2); acc = .primary
        monochrome = vibrant; dark = true
    }

    static let vibrant = MeterInk(vibrant: true)

    /// 다이내믹 아일랜드(항상 검은 바탕)
    static let island: MeterInk = {
        var k = MeterInk(.night)
        k.bg = .black
        return k
    }()
}

// MARK: - 픽셀 숫자 (index.html의 PX, pixelSVG)

enum PixelGlyphs {
    static let map: [Character: [String]] = [
        "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
        "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
        "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
        "3": ["#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###."],
        "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
        "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
        "6": ["..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###."],
        "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
        "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
        "9": [".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##.."],
        ":": [".", ".", "#", ".", "#", ".", "."],
        ".": [".", ".", ".", ".", ".", ".", "#"]
    ]

    static func columns(_ s: String) -> Int {
        var n = 0
        for ch in s { if let g = map[ch] { n += g[0].count + 1 } }
        return max(1, n - 1)
    }
}

struct PixelText: View {
    var text: String
    var pixel: CGFloat
    var style: PixelStyle = .square
    /// nil이면 주변 글자색(foregroundStyle)을 따른다 — 잠금화면처럼 시스템이 색을 정하는 곳
    var color: Color?

    /// 폭에 맞춰 픽셀 크기를 고른다
    static func fit(_ text: String, width: CGFloat, max: CGFloat, min: CGFloat = 2) -> CGFloat {
        let p = floor(width / CGFloat(PixelGlyphs.columns(text)) * 2) / 2
        return Swift.max(min, Swift.min(max, p))
    }

    var body: some View {
        let cols = PixelGlyphs.columns(text)
        let chars = Array(text)
        let p = pixel
        let st = style
        let shading: GraphicsContext.Shading = color.map { .color($0) } ?? .foreground
        Canvas { ctx, _ in
            var x = 0
            for ch in chars {
                guard let g = PixelGlyphs.map[ch] else { continue }
                let w = g[0].count
                for (r, row) in g.enumerated() {
                    for (c, cell) in row.enumerated() where cell == "#" {
                        let X = CGFloat(x + c) * p, Y = CGFloat(r) * p
                        let path: Path
                        switch st {
                        case .square:
                            path = Path(CGRect(x: X, y: Y, width: p, height: p))
                        case .gap:
                            let i = p * 0.1
                            path = Path(CGRect(x: X + i, y: Y + i, width: p - 2 * i, height: p - 2 * i))
                        case .round:
                            let i = p * 0.06
                            path = Path(roundedRect: CGRect(x: X + i, y: Y + i, width: p - 2 * i, height: p - 2 * i), cornerRadius: p * 0.32)
                        case .dot:
                            let rr = p * 0.42
                            path = Path(ellipseIn: CGRect(x: X + p / 2 - rr, y: Y + p / 2 - rr, width: rr * 2, height: rr * 2))
                        }
                        ctx.fill(path, with: shading)
                    }
                }
                x += w + 1
            }
        }
        .frame(width: CGFloat(cols) * p, height: 7 * p)
        .accessibilityLabel(Text(text))
    }
}

// MARK: - 다이얼 (index.html의 drawDial을 작게 옮긴 것)

struct MeterDial: View {
    var date: Date
    var snap: MeterSnapshot?
    var ink: MeterInk
    /// 지금 표시(검은 점)의 x 위치
    var ix: CGFloat
    /// 다이얼 반지름 (원의 중심은 화면 왼쪽 밖)
    var radius: CGFloat
    /// 1분에 몇 도 (웹 기본 확대 단계는 0.2)
    var degPerMin: Double = 0.2
    /// 웹 화면 대비 크기 비율 (선 길이·간격)
    var scale: CGFloat = 0.6
    /// 정시 숫자 표시
    var hourLabels: Bool = false

    var body: some View {
        let d = date, s = snap, k = ink, x0 = ix, R = radius, dpm = degPerMin, f = scale, labels = hourLabels
        Canvas { ctx, size in
            MeterDial.render(&ctx, size: size, date: d, snap: s, ink: k, ix: x0, R: R, dpm: dpm, f: f, labels: labels)
        }
        .accessibilityHidden(true)
    }

    static func render(_ ctx: inout GraphicsContext, size: CGSize, date: Date, snap: MeterSnapshot?, ink: MeterInk,
                       ix: CGFloat, R: CGFloat, dpm: Double, f: CGFloat, labels: Bool) {
        let k = dpm * .pi / 180
        let cy = size.height / 2, cx = ix - R
        let now = date.ms
        let ang: (Double) -> Double = { t in (t - now) / 60_000 * k }
        let visA = min(Double.pi / 2.2, asin(min(1, Double(size.height / 2 + 10) / Double(R))))
        let P: (CGFloat, Double) -> CGPoint = { r, a in CGPoint(x: cx + r * CGFloat(cos(a)), y: cy + r * CGFloat(sin(a))) }
        let arc: (CGFloat, Double, Double) -> Path = { r, a0, a1 in
            var p = Path()
            let n = max(2, Int(abs(a1 - a0) / 0.008) + 1)
            for i in 0...n {
                let pt = P(r, a0 + (a1 - a0) * Double(i) / Double(n))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            return p
        }
        let line: (CGPoint, CGPoint) -> Path = { a, b in
            var p = Path(); p.move(to: a); p.addLine(to: b); return p
        }

        // 안내선
        ctx.stroke(arc(R - 46 * f, -visA, visA), with: .color(ink.hair), lineWidth: 1)
        ctx.stroke(arc(R + 30 * f, -visA, visA), with: .color(ink.hair), style: StrokeStyle(lineWidth: 1, dash: [1, 4]))
        ctx.stroke(arc(R, -visA, visA), with: .color(ink.light), lineWidth: 1)

        // 눈금
        let cal = Calendar.current
        let step = 5.0
        let tFrom = now - visA / k * 60_000, tTo = now + visA / k * 60_000
        var t = floor(tFrom / (step * 60_000)) * step * 60_000
        while t <= tTo {
            let a = ang(t)
            if abs(a) <= visA {
                let c = cal.dateComponents([.hour, .minute], from: Date(ms: t))
                let m = c.minute ?? 0, h = c.hour ?? 0
                var len: CGFloat = 3, col = ink.light, lw: CGFloat = 1
                if m == 0 { len = 15; col = ink.ink; lw = 1.2 } else if m == 30 { len = 8; col = ink.mid } else if m % 15 == 0 { len = 6; col = ink.mid }
                ctx.stroke(line(P(R + 3 * f, a), P(R + 3 * f + len * f, a)), with: .color(col), lineWidth: lw)
                if labels && m == 0 {
                    var c2 = ctx
                    let lp = P(R - 50 * f, a)
                    c2.translateBy(x: lp.x, y: lp.y)
                    c2.rotate(by: .radians(a))
                    let txt = h == 0 ? Text(MeterFormat.monthDay(Date(ms: t))) : Text(String(format: "%02d.00", h))
                    c2.draw(txt.font(MeterFont.mono(max(8, 12.5 * f + 2), .medium)).foregroundColor(h == 0 ? ink.acc : ink.ink2),
                            at: .zero, anchor: .center)
                }
            }
            t += step * 60_000
        }

        guard let snap else {
            drawIndex(&ctx, P: P, R: R, f: f, ink: ink, a: 0, line: line)
            return
        }

        // 예열 (점선, 강조색)
        for w in snap.warms {
            let a0 = ang(w.s), a1 = ang(w.e)
            if a1 < -visA || a0 > visA { continue }
            ctx.stroke(arc(R - 16 * f, max(a0, -visA), min(a1, visA)), with: .color(ink.acc),
                       style: StrokeStyle(lineWidth: 5 * f + 1, dash: [1.5, 2.5]))
        }

        // 일정 트랙 — 상자 없이 다이얼 위의 호 하나
        let gap = Double(2 / R)
        let r = R - 16 * f
        let baseW = 5 * f + 1
        func seg(_ a0: Double, _ a1: Double, _ col: Color, _ boost: CGFloat, _ cat: String) {
            let fa = max(a0, -visA - 0.05), ta = min(a1, visA + 0.05)
            if ta - fa <= 0 { return }
            let lw = baseW + boost
            let p = arc(r, fa, ta)
            switch MeterCategory.pattern(cat) {
            case .double:
                ctx.stroke(arc(r - 2.4 * f, fa, ta), with: .color(col), lineWidth: 1.6 * f + 0.4)
                ctx.stroke(arc(r + 2.4 * f, fa, ta), with: .color(col), lineWidth: 1.6 * f + 0.4)
            case .dot:
                ctx.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: lw, lineCap: .round, dash: [0.01, lw + 3 * f]))
            case .dash:
                ctx.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: lw, dash: [10 * f, 3.5 * f]))
            case .thin:
                ctx.stroke(p, with: .color(col), lineWidth: max(1, 2 * f))
            case .solid:
                ctx.stroke(p, with: .color(col), lineWidth: lw)
            }
        }
        for b in snap.blocks {
            let a0 = ang(b.s), a1 = ang(b.e)
            if a1 < -visA - 0.05 || a0 > visA + 0.05 { continue }
            if b.e <= now { seg(a0 + gap, a1 - gap, ink.light, 0, b.c) }
            else if b.s >= now { seg(a0 + gap, a1 - gap, ink.mid, 0, b.c) }
            else {
                let an = ang(now)
                let urgent = b.e - now <= 10 * 60_000
                seg(a0 + gap, an, ink.light, 0, b.c)
                seg(an, a1 - gap, urgent ? ink.acc : ink.ink, 1.5 * f, b.c)
            }
            if abs(a0) <= visA {
                ctx.stroke(line(P(R - 24 * f, a0), P(R - 1, a0)), with: .color(b.s > now ? ink.ink2 : ink.light), lineWidth: 1)
            }
        }

        // 마감 (눈금 밖 강조색)
        for m in snap.marks {
            let a = ang(m.at)
            if abs(a) > visA { continue }
            ctx.stroke(line(P(R + 3 * f, a), P(R + 24 * f, a)), with: .color(ink.acc), lineWidth: 2)
        }

        drawIndex(&ctx, P: P, R: R, f: f, ink: ink, a: ang(now), line: line)
    }

    private static func drawIndex(_ ctx: inout GraphicsContext, P: (CGFloat, Double) -> CGPoint, R: CGFloat, f: CGFloat,
                                  ink: MeterInk, a: Double, line: (CGPoint, CGPoint) -> Path) {
        ctx.stroke(line(P(R - 34 * f, a), P(R + 24 * f, a)), with: .color(ink.acc), lineWidth: 1.5)
        let c = P(R, a)
        let rr = 4.5 * f + 1.5
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(ink.ink))
    }
}

extension MeterCategory {
    enum Pattern { case solid, dot, dash, double, thin }
    static func pattern(_ key: String) -> Pattern {
        switch key {
        case "class": return .solid
        case "study": return .dot
        case "project": return .dash
        case "personal": return .double
        default: return .thin
        }
    }
}
