// mTRIM — design Flat Mat (Socle) : surfaces mates opaques, zéro dégradé, accent orange sable, police Atkinson Hyperlegible Next.
import AppKit
import CoreText
import SwiftUI

enum Appearance: String, CaseIterable, Identifiable {
    case light, dark, auto
    var id: String { rawValue }
    var title: String { L.t("appearance." + rawValue) }
    func apply() {
        switch self {
        case .auto: NSApp.appearance = nil
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        }
    }
}

enum Theme {
    static var readableFont = false
    /// Taille du texte seul (1 à 1,5), cumulable avec la taille de l'interface.
    static var textScale: CGFloat = 1
    /// Dimension d'un contenant de texte : suit la taille du texte.
    static func s(_ v: CGFloat) -> CGFloat { (v * textScale).rounded() }

    static func registerBundledFonts() {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts") else { return }
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for url in files where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static func font(size: CGFloat, weight: Font.Weight = .regular, mono: Bool = false) -> Font {
        let size = size * textScale
        if mono {
            return .system(size: size, weight: weight, design: .monospaced)
        }
        if readableFont {
            let name: String
            switch weight {
            case .bold, .heavy, .black: name = "AtkinsonHyperlegibleNext-Bold"
            case .semibold: name = "AtkinsonHyperlegibleNext-SemiBold"
            case .medium: name = "AtkinsonHyperlegibleNext-Medium"
            default: name = "AtkinsonHyperlegibleNext-Regular"
            }
            if NSFont(name: name, size: size) != nil {
                return .custom(name, fixedSize: size)
            }
        }
        return .system(size: size, weight: weight)
    }

    static func nsFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let size = size * textScale
        if readableFont {
            let name = weight.rawValue >= NSFont.Weight.semibold.rawValue ? "AtkinsonHyperlegibleNext-Bold" : "AtkinsonHyperlegibleNext-Regular"
            if let f = NSFont(name: name, size: size) { return f }
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }

    static func dyn(_ dark: UInt32, _ light: UInt32, darkA: CGFloat = 1, lightA: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { a in
            let isDark = a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return rgb(isDark ? dark : light, alpha: isDark ? darkA : lightA)
        }
    }

    static func rgb(_ v: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(
            srgbRed: CGFloat((v >> 16) & 0xff) / 255,
            green: CGFloat((v >> 8) & 0xff) / 255,
            blue: CGFloat(v & 0xff) / 255,
            alpha: alpha
        )
    }

    // Surfaces Flat Mat alignées sur la palette exacte de mSLICE (sombre #131316 / clair sable #ece3d0)
    static let bgNS = dyn(0x131316, 0xece3d0)
    static let winNS = dyn(0x131316, 0xf7f1e3)          // barre de titre et colonne latérale (identique mSLICE)
    static let solidNS = dyn(0x1c1c1f, 0xf7f1e3)        // cartes de contenu (identique mSLICE)
    static let solid2NS = dyn(0x232327, 0xfbf7ec)       // feuilles flottantes
    static let ctlNS = dyn(0x2c2c31, 0xe1d6bd)          // contrôles, champs
    static let selNS = dyn(0x35353a, 0xdbcdae)          // sélection
    static let lineNS = dyn(0x303035, 0xd6c9ab)         // filets
    static let textNS = dyn(0xf5f5f7, 0x2b2619)
    static let text2NS = dyn(0x98989f, 0x5c533d)

    // Palette pastel sur surfaces Flat Mat (sombre #131316 / clair sable #ece3d0), contraste ≥ 4,5:1
    static let accentNS = dyn(0xE8A257, 0x8A5316)       // ambre commun à mTRIM, mSOUND, mSLICE et mSNAP (fond des icônes) ; 8,6:1 sur le sombre, 5,6:1 sur la carte claire
    static let onAccentNS = dyn(0x1C1408, 0xffffff)
    static let brandNS = dyn(0xf6b08c, 0xc96f45)        // pêche pastel (marque « m »)
    static let segNS = dyn(0xf6b08c, 0xc96f45)          // pêche pastel (forme d'onde gardée)

    static let okNS = dyn(0x8ae3a8, 0x3a7d52)           // menthe pastel
    static let warnNS = dyn(0xffd084, 0x9c6b16)         // abricot pastel (tics)
    static let dangerNS = dyn(0xff948e, 0xb8463e)       // corail rose pastel (silences / danger)
    static let violetNS = dyn(0xd6a8ff, 0x7c52b8)       // lavande pastel (répétitions)
    static let mediaNS = rgb(0x0c0c0e)

    static let bg = Color(nsColor: bgNS)
    static let win = Color(nsColor: winNS)
    static let solid = Color(nsColor: solidNS)
    static let solid2 = Color(nsColor: solid2NS)
    static let ctl = Color(nsColor: ctlNS)
    static let sel = Color(nsColor: selNS)
    static let line = Color(nsColor: lineNS)
    static let text = Color(nsColor: textNS)
    static let text2 = Color(nsColor: text2NS)
    static let accent = Color(nsColor: accentNS)
    static let onAccent = Color(nsColor: onAccentNS)
    static let brand = Color(nsColor: brandNS)
    static let seg = Color(nsColor: segNS)
    static let ok = Color(nsColor: okNS)
    static let warn = Color(nsColor: warnNS)
    static let danger = Color(nsColor: dangerNS)
    static let violet = Color(nsColor: violetNS)
    static let media = Color(nsColor: mediaNS)

    static let surfaceHover = Color(nsColor: dyn(0xf5f5f7, 0x2b2619)).opacity(0.07)
    static let surfaceSelected = Color(nsColor: selNS)

    // Mesures Flat Mat (identiques à la maquette)
    static let rCard: CGFloat = 12
    static let rControl: CGFloat = 8
    static let rChip: CGFloat = 999
    static let rSheet: CGFloat = 20
    static let barHeight: CGFloat = 52
    static var sidebarWidth: CGFloat { (236 * (1 + (textScale - 1) * 0.4)).rounded() }
    static var rightWidth: CGFloat { (324 * (1 + (textScale - 1) * 0.6)).rounded() }
    static let baseWindowSize = NSSize(width: 1280, height: 780)
    static let minWindowSize = NSSize(width: 1120, height: 680)
}

struct SelectableSurface: ViewModifier {
    var selected: Bool
    var radius: CGFloat = Theme.rControl
    @State private var hover = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(selected ? Theme.surfaceSelected : (hover ? Theme.surfaceHover : Color.clear), in: shape)
            .onHover { hover = $0 }
    }
}

extension View {
    func selectableSurface(selected: Bool, radius: CGFloat = Theme.rControl) -> some View {
        modifier(SelectableSurface(selected: selected, radius: radius))
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 12
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.solid, in: RoundedRectangle(cornerRadius: Theme.rCard, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.rCard, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
    }
}

struct SectionTitle: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text.uppercased())
            .font(Theme.font(size: 11, weight: .semibold))
            .tracking(0.4)
            .foregroundStyle(Theme.text2)
    }
}

struct Tag: View {
    enum Kind { case plain, accent, ok, warn, violet }
    let text: String
    var kind: Kind = .plain

    var body: some View {
        Text(text)
            .font(Theme.font(size: 10.5, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minHeight: Theme.s(18))
            .foregroundStyle(fg)
            .background(bg, in: Capsule())
    }

    private var fg: Color {
        switch kind {
        case .plain: return Theme.text2
        case .accent: return Theme.onAccent
        case .ok: return Theme.ok
        case .warn: return Theme.warn
        case .violet: return Theme.violet
        }
    }

    private var bg: Color {
        switch kind {
        case .plain: return Theme.ctl
        case .accent: return Theme.accent
        case .ok: return Theme.ok.opacity(0.20)
        case .warn: return Theme.warn.opacity(0.20)
        case .violet: return Theme.violet.opacity(0.20)
        }
    }
}

struct FlatButton: ButtonStyle {
    enum Kind { case normal, primary }
    var kind: Kind = .normal
    var height: CGFloat = 30

    func makeBody(configuration c: Configuration) -> some View {
        c.label
            .font(Theme.font(size: 12.5, weight: kind == .primary ? .semibold : .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 12)
            .frame(minHeight: Theme.s(height))
            .foregroundStyle(kind == .primary ? Theme.onAccent : Theme.text)
            .background(kind == .primary ? Theme.accent : Theme.ctl, in: RoundedRectangle(cornerRadius: Theme.rControl, style: .continuous))
            .opacity(c.isPressed ? 0.8 : 1)
    }
}

struct KeyCap: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text)
            .font(Theme.font(size: 10.5, weight: .semibold, mono: true))
            .padding(.horizontal, 5)
            .frame(minWidth: 19, minHeight: 18)
            .background(Theme.ctl, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
    }
}

struct Chip: View {
    let text: String
    var on = false
    var dotColor: Color? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let dot = dotColor {
                Circle().fill(dot).frame(width: 7, height: 7)
            }
            Text(text).lineLimit(1)
        }
        .font(Theme.font(size: 11, weight: on ? .semibold : .medium))
        .padding(.horizontal, 10)
        .frame(minHeight: Theme.s(24))
        .foregroundStyle(on ? Theme.onAccent : Theme.text)
        .background(on ? Theme.accent : Theme.ctl, in: Capsule())
    }
}

struct FlatSwitch: View {
    @Binding var isOn: Bool
    var body: some View {
        Button { isOn.toggle() } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.ok : Theme.ctl).frame(width: 36, height: 21)
                Circle().fill(.white).frame(width: 17, height: 17).padding(2)
            }
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.12), value: isOn)
    }
}

struct FlatSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0 ... 1

    private var norm: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.ctl).frame(height: 5)
                Capsule().fill(Theme.accent).frame(width: max(0, g.size.width * norm), height: 5)
                Circle().fill(.white).frame(width: 13, height: 13)
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
                    .offset(x: g.size.width * norm - 6.5)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                let p = min(max(d.location.x / max(g.size.width, 1), 0), 1)
                value = range.lowerBound + p * (range.upperBound - range.lowerBound)
            })
        }
        .frame(height: 18)
    }
}

struct Segmented<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var cardStyle = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let (v, label) = options[i]
                Button { selection = v } label: {
                    Text(label)
                        .font(Theme.font(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: Theme.s(26))
                        .foregroundStyle(selection == v ? Theme.onAccent : Theme.text2)
                        .background(selection == v ? Theme.accent : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(cardStyle ? Theme.solid : Theme.ctl, in: Capsule())
        .overlay {
            if cardStyle { Capsule().strokeBorder(Theme.line, lineWidth: 0.5) }
        }
    }
}
