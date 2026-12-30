import SwiftUI
import ShogiCore

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { t in
            let v = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }
}

enum Theme {
    static let ground = Color(light: 0xEDF1EC, dark: 0x11161C)      // 白緑
    static let card = Color(light: 0xFFFFFF, dark: 0x1B232C)
    static let ink = Color(light: 0x1C2733, dark: 0xEAF0F2)
    static let sub = Color(light: 0x586773, dark: 0x9FB0BC)
    static let indigo = Color(light: 0x1F3A5F, dark: 0x274B78)      // 藍
    static let accent = Color(light: 0xBF3B23, dark: 0xE4694F)      // 朱
    static let good = Color(light: 0x2F7A58, dark: 0x5DBE92)        // 常磐
    static let gold = Color(light: 0xE0A83A, dark: 0xE8B853)
    static let line = Color(light: 0xD5DDD6, dark: 0x2C3843)

    static func title(_ size: CGFloat, relativeTo s: Font.TextStyle = .title2) -> Font { .custom("HiraMinProN-W6", size: size, relativeTo: s) }

    static func tint(chapter: String) -> Color {
        switch chapter {
        case "basics": return Color(light: 0x2F7A58, dark: 0x3F9A72)
        case "opening": return Color(light: 0x1F6B8F, dark: 0x3388B0)
        case "castles": return Color(light: 0x5B4B8A, dark: 0x7A69AF)
        case "strategies": return Color(light: 0xB0631A, dark: 0xCB7C30)
        case "traps": return Color(light: 0xBF3B23, dark: 0xD4553C)
        default: return Color(light: 0x7A2E52, dark: 0xA04A74)
        }
    }
}

/// 青海波の模様
struct Seigaiha: View {
    var color: Color = .white.opacity(0.07)
    var body: some View {
        Canvas { ctx, size in
            let r: CGFloat = 26
            var row = 0
            var y: CGFloat = 0
            while y < size.height + r {
                var x: CGFloat = row % 2 == 0 ? 0 : r
                while x < size.width + r {
                    for k in [1.0, 0.68, 0.36] {
                        var p = Path()
                        p.addArc(center: CGPoint(x: x, y: y + r / 2), radius: r * k, startAngle: .degrees(195), endAngle: .degrees(345), clockwise: false)
                        ctx.stroke(p, with: .color(color), lineWidth: 1.5)
                    }
                    x += r * 2
                }
                y += r / 2; row += 1
            }
        }
        .accessibilityHidden(true)
    }
}

struct PrimaryButton: ButtonStyle {
    var color: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(color, in: RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SoftButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension View {
    func card(_ padding: CGFloat = 16) -> some View {
        self.padding(padding).background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// 五角形の駒の形
struct KomaShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.86, y: r.minY + r.height * 0.17))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.14, y: r.minY + r.height * 0.17))
        p.closeSubpath()
        return p
    }
}

struct KomaView: View {
    let text: String
    var red = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                KomaShape().fill(Color(light: 0x8A5A22, dark: 0x8A5A22)).offset(y: h * 0.035)
                KomaShape().fill(LinearGradient(colors: [Color(light: 0xFBE3B0, dark: 0xF3D69C), Color(light: 0xEBC27C, dark: 0xDFB46C)], startPoint: .top, endPoint: .bottom))
                KomaShape().stroke(Color(light: 0xA8742F, dark: 0xA8742F), lineWidth: max(0.5, w * 0.018))
                Text(text)
                    .font(.custom("HiraMinProN-W6", fixedSize: w * (text.count > 1 ? 0.4 : 0.66)))
                    .foregroundStyle(red ? Color(red: 0.75, green: 0.1, blue: 0.08) : Color(red: 0.1, green: 0.08, blue: 0.06))
                    .minimumScaleFactor(0.5)
                    .offset(y: h * 0.06)
            }
        }
        .aspectRatio(0.9, contentMode: .fit)
    }
}

/// 案内役の「はと先生」。座標はアプリアイコンの下絵と同じ(1024四方)で、上半身だけを切り出す。
struct HatoTeacher: View {
    enum Mood { case normal, happy, worried }
    var mood: Mood = .normal

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 480, y: size.height / 520)
            ctx.translateBy(x: -272, y: -236)
            let ink = GraphicsContext.Shading.color(Color(red: 0.11, green: 0.11, blue: 0.11))
            let pen = StrokeStyle(lineWidth: 15, lineCap: .round, lineJoin: .round)
            func draw(_ path: Path, _ fill: Color) { ctx.fill(path, with: .color(fill)); ctx.stroke(path, with: ink, style: pen) }
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

            draw(Path { p in
                p.move(to: pt(300, 742))
                p.addCurve(to: pt(370, 380), control1: pt(262, 560), control2: pt(330, 470))
                p.addCurve(to: pt(655, 380), control1: pt(390, 215), control2: pt(640, 215))
                p.addCurve(to: pt(724, 742), control1: pt(690, 480), control2: pt(762, 560))
                p.closeSubpath()
            }, Color(red: 0.66, green: 0.72, blue: 0.78))
            draw(Path { p in
                p.move(to: pt(352, 470))
                p.addCurve(to: pt(674, 470), control1: pt(430, 540), control2: pt(600, 540))
                p.addLine(to: pt(700, 540))
                p.addCurve(to: pt(326, 540), control1: pt(600, 620), control2: pt(420, 620))
                p.closeSubpath()
            }, Color(red: 0.35, green: 0.63, blue: 0.55))
            draw(Path { p in p.addLines([pt(478, 415), pt(546, 415), pt(512, 478)]); p.closeSubpath() }, Color(red: 0.94, green: 0.63, blue: 0.24))

            for x in [440.0, 584.0] as [CGFloat] {
                draw(Path(ellipseIn: CGRect(x: x - 56, y: 309, width: 112, height: 112)), .white)
                if mood == .happy {
                    ctx.stroke(Path { p in p.move(to: pt(x - 26, 374)); p.addQuadCurve(to: pt(x + 26, 374), control: pt(x, 330)) }, with: ink, style: pen)
                } else {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 18, y: mood == .worried ? 362 : 347, width: 36, height: 36)), with: ink)
                }
                if mood == .worried {
                    let inner: CGFloat = x < 512 ? 1 : -1
                    ctx.stroke(Path { p in p.move(to: pt(x - 36 * inner, 354)); p.addLine(to: pt(x + 28 * inner, 332)) }, with: ink, style: pen)
                }
            }
            if mood == .worried {
                draw(Path { p in
                    p.move(to: pt(704, 262))
                    p.addCurve(to: pt(704, 344), control1: pt(752, 318), control2: pt(738, 344))
                    p.addCurve(to: pt(704, 262), control1: pt(670, 344), control2: pt(656, 318))
                }, Color(red: 0.55, green: 0.8, blue: 0.95))
            }
            ctx.stroke(Path { p in p.move(to: pt(496, 360)); p.addQuadCurve(to: pt(528, 360), control: pt(512, 346)) }, with: ink, style: pen)
        }
        .aspectRatio(480.0 / 520.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
