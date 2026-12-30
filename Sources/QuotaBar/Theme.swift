import AppKit
import QuotaBarCore
import SwiftUI

enum Palette {
    static let canvas = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.067, green: 0.071, blue: 0.084, alpha: 1.0) // #111215
            : NSColor(srgbRed: 0.953, green: 0.955, blue: 0.965, alpha: 1.0) // #F3F4F6
    })

    static let surface = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.106, green: 0.112, blue: 0.131, alpha: 1.0) // #1B1C21
            : NSColor(srgbRed: 1.000, green: 1.000, blue: 1.000, alpha: 1.0) // #FFFFFF
    })

    static let surfaceElevated = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.148, green: 0.156, blue: 0.182, alpha: 1.0) // #26282E
            : NSColor(srgbRed: 0.922, green: 0.927, blue: 0.942, alpha: 1.0)
    })

    static let hairline = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.085)
            : NSColor.black.withAlphaComponent(0.085)
    })

    static let cardRimTop = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.14)
            : NSColor.black.withAlphaComponent(0.07)
    })

    static let cardRimBottom = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.045)
            : NSColor.black.withAlphaComponent(0.10)
    })

    static let cardRimHover = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.20)
            : NSColor.black.withAlphaComponent(0.16)
    })

    static let cardShadow = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.black.withAlphaComponent(0.28)
            : NSColor.black.withAlphaComponent(0.05)
    })

    static let track = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.085)
            : NSColor.black.withAlphaComponent(0.075)
    })

    static let paceTick = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.78)
            : NSColor.black.withAlphaComponent(0.58)
    })

    static let primaryText = Color(nsColor: .labelColor)
    static let secondaryText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.74)
            : NSColor.black.withAlphaComponent(0.64)
    })
    static let tertiaryText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor.white.withAlphaComponent(0.58)
            : NSColor.black.withAlphaComponent(0.52)
    })

    // Cached static semantic quota colors (WCAG AA >= 4.5:1 in both dark and light)
    static let severityHealthy = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.220, green: 0.788, blue: 0.463, alpha: 1.0) // #38C976
            : NSColor(srgbRed: 0.094, green: 0.525, blue: 0.294, alpha: 1.0) // #18864B
    })

    static let severityCaution = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.910, green: 0.635, blue: 0.231, alpha: 1.0) // #E8A23B
            : NSColor(srgbRed: 0.580, green: 0.349, blue: 0.000, alpha: 1.0) // #945900 (>5.2:1 on white)
    })

    static let severityCritical = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.941, green: 0.353, blue: 0.353, alpha: 1.0) // #F05A5A
            : NSColor(srgbRed: 0.769, green: 0.145, blue: 0.145, alpha: 1.0) // #C42525
    })

    // Cached static provider accents
    static let claudeAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.851, green: 0.467, blue: 0.341, alpha: 1.0) // #D97757
            : NSColor(srgbRed: 0.753, green: 0.345, blue: 0.212, alpha: 1.0)
    })

    static let codexAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.945, green: 0.953, blue: 0.969, alpha: 1.0) // Authentic OpenAI monochrome white in Dark Mode
            : NSColor(srgbRed: 0.078, green: 0.082, blue: 0.094, alpha: 1.0) // Authentic OpenAI monochrome black in Light Mode
    })

    static let codexBarAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.780, green: 0.804, blue: 0.855, alpha: 1.0)
            : NSColor(srgbRed: 0.220, green: 0.235, blue: 0.275, alpha: 1.0)
    })

    static let antigravityAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.isDark
            ? NSColor(srgbRed: 0.298, green: 0.553, blue: 0.980, alpha: 1.0) // #4C8DFA
            : NSColor(srgbRed: 0.161, green: 0.400, blue: 0.835, alpha: 1.0)
    })

    static func cardBorderGradient(hovered: Bool) -> LinearGradient {
        LinearGradient(
            colors: hovered ? [cardRimHover, hairline] : [cardRimTop, cardRimBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func severityColor(_ severity: QuotaSeverity) -> Color {
        switch severity {
        case .unknown: return tertiaryText
        case .healthy: return severityHealthy
        case .caution: return severityCaution
        case .critical, .exhausted: return severityCritical
        }
    }

    static func severityNSColor(_ severity: QuotaSeverity, dark: Bool) -> NSColor {
        switch severity {
        case .unknown:
            return dark
                ? NSColor.white.withAlphaComponent(0.55)
                : NSColor.black.withAlphaComponent(0.50)
        case .healthy:
            return dark
                ? NSColor(srgbRed: 0.220, green: 0.788, blue: 0.463, alpha: 1.0)
                : NSColor(srgbRed: 0.094, green: 0.525, blue: 0.294, alpha: 1.0)
        case .caution:
            return dark
                ? NSColor(srgbRed: 0.910, green: 0.635, blue: 0.231, alpha: 1.0)
                : NSColor(srgbRed: 0.580, green: 0.349, blue: 0.000, alpha: 1.0)
        case .critical, .exhausted:
            return dark
                ? NSColor(srgbRed: 0.941, green: 0.353, blue: 0.353, alpha: 1.0)
                : NSColor(srgbRed: 0.769, green: 0.145, blue: 0.145, alpha: 1.0)
        }
    }

    static func providerAccent(_ driver: ProviderDriver) -> Color {
        switch driver {
        case .claudeAgent: return claudeAccent
        case .codex: return codexBarAccent
        case .antigravity: return antigravityAccent
        case .other: return secondaryText
        }
    }
}

/// Authentic Google Antigravity 4-color mesh (Blue bottom legs, Green left, Yellow apex, Red top-right),
/// matching official Google Antigravity brand geometry.
struct AntigravityColorFill: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let r = max(w, h)
            ZStack {
                Color(red: 0.192, green: 0.525, blue: 1.000) // #3186FF Google Blue base (legs + lower arch)

                RadialGradient(
                    colors: [Color(red: 0.000, green: 0.725, blue: 0.361), .clear], // #00B95C Green (left)
                    center: UnitPoint(x: 0.20, y: 0.44),
                    startRadius: 0,
                    endRadius: r * 0.52
                )

                RadialGradient(
                    colors: [Color(red: 0.984, green: 0.737, blue: 0.016), .clear], // #FBBC04 Yellow (upper-left apex)
                    center: UnitPoint(x: 0.44, y: 0.14),
                    startRadius: 0,
                    endRadius: r * 0.42
                )

                RadialGradient(
                    colors: [Color(red: 0.988, green: 0.255, blue: 0.239), .clear], // #FC413D Red (top-right crest)
                    center: UnitPoint(x: 0.74, y: 0.22),
                    startRadius: 0,
                    endRadius: r * 0.52
                )
            }
        }
        .mask(AntigravityLogoShape().fill(style: FillStyle(eoFill: true)))
    }
}

extension NSAppearance {
    var isDark: Bool {
        bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}

/// Official vector brand marks for Claude, OpenAI (Codex), and Google Antigravity.
struct ProviderGlyph: View {
    let driver: ProviderDriver
    var size: CGFloat = 22

    var body: some View {
        let radius = size * 0.28
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(badgeBackground)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(badgeStroke, lineWidth: 0.75)

            logoMark
                .padding(size * 0.19)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var badgeBackground: Color {
        switch driver {
        case .claudeAgent: return Palette.claudeAccent.opacity(0.14)
        case .codex: return Palette.codexAccent.opacity(0.10)
        case .antigravity: return Palette.antigravityAccent.opacity(0.12)
        case .other: return Palette.track
        }
    }

    private var badgeStroke: Color {
        switch driver {
        case .claudeAgent: return Palette.claudeAccent.opacity(0.24)
        case .codex: return Palette.codexAccent.opacity(0.18)
        case .antigravity: return Palette.antigravityAccent.opacity(0.22)
        case .other: return Palette.hairline
        }
    }

    @ViewBuilder
    private var logoMark: some View {
        switch driver {
        case .claudeAgent:
            ClaudeLogoShape()
                .fill(Palette.claudeAccent, style: FillStyle(eoFill: true))
        case .codex:
            OpenAILogoShape()
                .fill(Palette.codexAccent, style: FillStyle(eoFill: true))
        case .antigravity:
            AntigravityColorFill()
        case .other:
            Circle()
                .stroke(Palette.secondaryText, lineWidth: 1.5)
        }
    }
}
