import AppKit
import FlockCore
import CoreText
import SwiftUI

/// Colours from DESIGN.md. Each token resolves per appearance, so views never branch on the colour scheme.
enum Palette {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }

    static func hex(_ v: UInt32) -> Color { Color(nsColor: NSColor(hex: v)) }

    // Pane
    static let background = dyn(0xFDFCFD, 0x171517)
    static let hover = dyn(0xFAF8FA, 0x1F1C1F)
    static let surface = dyn(0xF4F2F4, 0x232123)
    static let surfaceStrong = dyn(0xEBE8EB, 0x2D2A2D)
    static let text = dyn(0x232123, 0xF4F2F4)
    static let muted = dyn(0x676167, 0xA69FA6)
    static let rule = dyn(0xE0DDE0, 0x2D2A2D)
    static let ruleStrong = dyn(0xC7C2C7, 0x514B51)
    static let link = dyn(0x0067AB, 0x93CAFF)
    static let focus = dyn(0x0067AB, 0x93CAFF)

    // Sidebar
    static let sidebar = dyn(0x3D1D3E, 0x1F101F)
    static let rail = dyn(0x2F1730, 0x1A091B)
    static let sidebarHover = dyn(0x2F1730, 0x2F1730)
    static let onSidebar = hex(0xFEECFE)
    static let onSidebarDim = hex(0xE2B1E2)
    static let selected = hex(0x0067AB)
    static let onSelected = hex(0xFDFCFD)

    // Roles
    static let primary = hex(0x007650)
    static let primaryHover = hex(0x005C3D)
    static let onPrimary = hex(0xFDFCFD)
    static let primaryTint = dyn(0xDFFAEC, 0x003521)
    static let onPrimaryTint = dyn(0x00432C, 0x8BD7B2)
    static let presence = hex(0x009867)
    static let badge = hex(0xB51F27)
    static let onBadge = hex(0xFDFCFD)
    static let needsYou = dyn(0xFFF0DA, 0x2F1E00)
    static let onNeedsYou = dyn(0x4C3200, 0xF8D9AA)
    static let needsYouRule = dyn(0xD29418, 0xA97500)
    static let danger = dyn(0xB51F27, 0xF9706A)
    static let dangerTint = dyn(0xFFEEEC, 0x410B0B)
    static let added = dyn(0x00432C, 0x8BD7B2)
    static let addedTint = dyn(0xDFFAEC, 0x002919)
    static let removed = dyn(0x920C18, 0xFFABA3)
    static let removedTint = dyn(0xFFEEEC, 0x2A0A09)
    static let codeFill = dyn(0xF4F2F4, 0x232123)
    static let shadow = dyn(0x232123, 0x000000)

    static func avatar(_ p: Provider) -> Color {
        switch p {
        case .claude: hex(0xA04218)
        case .codex: hex(0x3B363B)
        case .copilot: hex(0x5850BC)
        }
    }

    static let you = hex(0x0067AB)
    static let bot = hex(0x874689)
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Lato, bundled. Registered once at launch from the app's Resources (or the source tree under `swift run`).
enum Typeface {
    static var registered = false

    static func register() {
        guard !registered else { return }
        registered = true
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
            URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Resources/Fonts"),
        ].compactMap { $0 }
        for dir in candidates {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            let fonts = files.filter { $0.pathExtension == "ttf" }
            guard !fonts.isEmpty else { continue }
            for f in fonts { CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil) }
            return
        }
    }

    enum Weight { case regular, bold, black, italic }

    static func lato(_ size: CGFloat, _ w: Weight = .regular) -> Font {
        let name: String
        switch w {
        case .regular: name = "Lato-Regular"
        case .bold: name = "Lato-Bold"
        case .black: name = "Lato-Black"
        case .italic: name = "Lato-Italic"
        }
        return Font.custom(name, size: size)
    }

    static let message = lato(15)
    static let messageBold = lato(15, .bold)
    static let sender = lato(15, .black)
    static let meta = lato(12).monospacedDigit()
    static let small = lato(13)
    static let smallBold = lato(13, .bold)
    static let sidebar = lato(15)
    static let sidebarBold = lato(15, .black)
    static let title = lato(18, .black)
    static let mono = Font.system(size: 12, design: .monospaced)
    static let monoSmall = Font.system(size: 11, design: .monospaced)
}

enum Metrics {
    static let rail: CGFloat = 70
    static let sidebar: CGFloat = 260
    static let threadPane: CGFloat = 400
    static let avatar: CGFloat = 36
    static let gutter: CGFloat = 56
    static let header: CGFloat = 49
}

enum Motion {
    static let easeOut = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)
    static let fast = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.15)
}

/// The 0.96 press from DESIGN.md, without it when the user asks for reduced motion.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && enabled && !reduce ? 0.96 : 1)
            .animation(Motion.fast, value: configuration.isPressed)
    }
}

/// Slack's buttons: a green primary, a bordered secondary, both 28pt.
struct FlockButton: ButtonStyle {
    enum Kind { case primary, secondary, danger }
    var kind: Kind = .secondary
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        FlockButtonBody(configuration: configuration, kind: kind, compact: compact)
    }
}

private struct FlockButtonBody: View {
    var configuration: ButtonStyleConfiguration
    var kind: FlockButton.Kind
    var compact: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hovering = false

    var body: some View {
        let on = (hovering || configuration.isPressed) && enabled
        let fill: Color
        let fg: Color
        switch kind {
        case .primary:
            fill = on ? Palette.primaryHover : Palette.primary
            fg = Palette.onPrimary
        case .secondary:
            fill = on ? Palette.surface : Palette.background
            fg = Palette.text
        case .danger:
            fill = on ? Palette.dangerTint : Palette.background
            fg = Palette.danger
        }
        return configuration.label
            .font(Typeface.lato(13, .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, compact ? 8 : 12)
            .frame(minHeight: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(kind == .primary ? Color.clear : Palette.ruleStrong, lineWidth: 1))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed && enabled && !reduce ? 0.96 : 1)
            .animation(Motion.fast, value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

/// A row that fills on hover, used for message rows and lists.
struct HoverFill: ViewModifier {
    var color: Color = Palette.hover
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .background(on ? color : Color.clear)
            .onHover { on = $0 }
    }
}

extension View {
    func hoverFill(_ color: Color = Palette.hover) -> some View { modifier(HoverFill(color: color)) }
}
