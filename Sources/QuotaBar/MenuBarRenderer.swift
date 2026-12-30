import AppKit
import QuotaBarCore
import SwiftUI

enum MenuBarRenderer {
    private static let maxVisibleItems = 5

    private struct RenderSignature: Equatable {
        struct AccountSig: Equatable {
            let id: String
            let driver: ProviderDriver
            let badge: String?
            let valueText: String
            let primarySeverity: QuotaSeverity
            let hasSecondaryAlert: Bool
            let fillBucket: Int
            let hasPrimaryWindow: Bool
        }

        let style: MenuBarStyle
        let isDarkBar: Bool
        let isLoading: Bool
        let items: [AccountSig]
        let overflowCount: Int
    }

    @MainActor
    private static var lastSignature: RenderSignature?

    @MainActor
    static func invalidateCache() {
        lastSignature = nil
    }

    @MainActor
    static func apply(to button: NSStatusBarButton, store: UsageStore) {
        let snapshot = store.snapshot
        let accounts = snapshot?.sortedAccounts ?? []
        let badges = snapshot?.disambiguationBadges() ?? [:]
        let now = store.now
        let isDarkBar = button.effectiveAppearance.isDark
        let warningThreshold = store.warningRemainingThreshold
        let language = store.language

        let visibleAccounts = Array(accounts.prefix(maxVisibleItems))
        let overflowCount = max(0, accounts.count - visibleAccounts.count)

        let itemSigs: [RenderSignature.AccountSig] = visibleAccounts.map { account in
            let primary = account.primaryWindow
            let sev = account.headlineSeverity(warningRemainingThreshold: warningThreshold, at: now)
            let secondaryAlert = account.hasSecondaryAlert(warningRemainingThreshold: warningThreshold, at: now)
            let valueText: String
            let fillBucket: Int
            if let primary {
                let shown = store.displayMode == .used ? primary.usedPercent : primary.remainingPercent
                valueText = primary.isExpired(at: now) ? "…" : QuotaFormatter.percent(shown)
                fillBucket = Int((shown / 2.0).rounded())
            } else {
                valueText = "—"
                fillBucket = -1
            }
            return RenderSignature.AccountSig(
                id: account.id,
                driver: account.driver,
                badge: badges[account.id],
                valueText: valueText,
                primarySeverity: sev,
                hasSecondaryAlert: secondaryAlert,
                fillBucket: fillBucket,
                hasPrimaryWindow: primary != nil
            )
        }

        let sig = RenderSignature(
            style: store.menuBarStyle,
            isDarkBar: isDarkBar,
            isLoading: store.isLoading && snapshot == nil,
            items: itemSigs,
            overflowCount: overflowCount
        )

        if sig != lastSignature {
            lastSignature = sig
            switch store.menuBarStyle {
            case .providerIcons:
                button.attributedTitle = NSAttributedString(string: "")
                button.title = ""
                button.imagePosition = .imageOnly
                button.image = renderProviderIconsImage(
                    accounts: visibleAccounts,
                    badges: badges,
                    overflowCount: overflowCount,
                    displayMode: store.displayMode,
                    warningThreshold: warningThreshold,
                    now: now,
                    isDarkBar: isDarkBar
                )

            case .microBars:
                button.attributedTitle = NSAttributedString(string: "")
                button.title = ""
                button.imagePosition = .imageOnly
                button.image = renderMicroBarsImage(
                    accounts: visibleAccounts,
                    displayMode: store.displayMode,
                    warningThreshold: warningThreshold,
                    now: now,
                    isDarkBar: isDarkBar
                )

            case .compactText:
                button.image = nil
                button.imagePosition = .noImage
                if accounts.isEmpty {
                    button.title = store.isLoading ? "Quota…" : "Quota"
                } else {
                    button.attributedTitle = renderCompactText(
                        accounts: visibleAccounts,
                        badges: badges,
                        overflowCount: overflowCount,
                        displayMode: store.displayMode,
                        warningThreshold: warningThreshold,
                        now: now,
                        isDarkBar: isDarkBar
                    )
                }
            }
        }

        button.toolTip = buildTooltip(
            accounts: accounts,
            displayMode: store.displayMode,
            warningThreshold: warningThreshold,
            now: now,
            isLoading: store.isLoading && snapshot == nil,
            error: store.errorMessage,
            language: language
        )
        button.setAccessibilityLabel(
            buildAccessibilityLabel(
                accounts: accounts,
                displayMode: store.displayMode,
                warningThreshold: warningThreshold,
                now: now,
                language: language
            )
        )
    }

    /// Renders official provider logos (Claude, Claude 2, Codex/OpenAI, Antigravity)
    /// alongside their live percentage right in the macOS menu bar.
    static func renderProviderIconsImage(
        accounts: [AccountUsage],
        badges: [String: String],
        overflowCount: Int = 0,
        displayMode: QuotaDisplayMode,
        warningThreshold: Int = 20,
        now: Date = Date(),
        isDarkBar: Bool
    ) -> NSImage {
        let height: CGFloat = 18.0
        guard !accounts.isEmpty else {
            return renderMicroBarsImage(
                accounts: [],
                displayMode: displayMode,
                warningThreshold: warningThreshold,
                now: now,
                isDarkBar: isDarkBar
            )
        }

        let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let badgeFont = NSFont.monospacedDigitSystemFont(ofSize: 7.5, weight: .bold)
        let iconSize: CGFloat = 12.5
        let iconTextGap: CGFloat = 3.5
        let itemSpacing: CGFloat = 9.5
        let padX: CGFloat = 3.0

        struct DrawItem {
            let driver: ProviderDriver
            let indexBadge: String?
            let text: NSAttributedString
            let textSize: NSSize
            let secondaryAlertColor: NSColor?
            let totalWidth: CGFloat
        }

        var layouts: [DrawItem] = []
        var totalWidth: CGFloat = padX * 2

        for (idx, account) in accounts.enumerated() {
            let indexBadge = badges[account.id]
            let primary = account.primaryWindow
            let severity = account.headlineSeverity(warningRemainingThreshold: warningThreshold, at: now)
            let secondaryAlert = account.hasSecondaryAlert(warningRemainingThreshold: warningThreshold, at: now)

            let pctString: String
            let textColor: NSColor
            if let primary {
                let shownValue = displayMode == .used ? primary.usedPercent : primary.remainingPercent
                pctString = primary.isExpired(at: now) ? "…" : QuotaFormatter.percent(shownValue)
                if severity >= .caution {
                    textColor = Palette.severityNSColor(severity, dark: isDarkBar)
                } else {
                    textColor = isDarkBar
                        ? NSColor.white.withAlphaComponent(0.95)
                        : NSColor.black.withAlphaComponent(0.88)
                }
            } else {
                pctString = "—"
                textColor = Palette.severityNSColor(.unknown, dark: isDarkBar)
            }

            let attr = NSAttributedString(
                string: pctString,
                attributes: [
                    .font: valueFont,
                    .foregroundColor: textColor
                ]
            )
            let textSize = attr.size()
            let badgeExtra: CGFloat = indexBadge != nil ? 3.0 : 0
            let secondaryDotExtra: CGFloat = secondaryAlert ? 5.0 : 0
            let itemW = iconSize + badgeExtra + iconTextGap + ceil(textSize.width) + secondaryDotExtra

            let secondaryColor: NSColor? = secondaryAlert
                ? Palette.severityNSColor(
                    account.worstSeverity(warningRemainingThreshold: warningThreshold, at: now),
                    dark: isDarkBar
                )
                : nil

            layouts.append(DrawItem(
                driver: account.driver,
                indexBadge: indexBadge,
                text: attr,
                textSize: textSize,
                secondaryAlertColor: secondaryColor,
                totalWidth: itemW
            ))

            if idx > 0 { totalWidth += itemSpacing }
            totalWidth += itemW
        }

        let overflowAttr: NSAttributedString?
        if overflowCount > 0 {
            let attr = NSAttributedString(
                string: "+\(overflowCount)",
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
                    .foregroundColor: isDarkBar
                        ? NSColor.white.withAlphaComponent(0.68)
                        : NSColor.black.withAlphaComponent(0.58)
                ]
            )
            overflowAttr = attr
            totalWidth += itemSpacing + ceil(attr.size().width)
        } else {
            overflowAttr = nil
        }

        let image = rasterizeMenuBarImage(
            size: NSSize(width: ceil(totalWidth), height: height),
            flipped: true,
            isTemplate: false
        ) { ctx in
            var cursorX = padX

            for (idx, item) in layouts.enumerated() {
                if idx > 0 { cursorX += itemSpacing }

                let iconY = (height - iconSize) / 2.0
                let iconRect = CGRect(x: cursorX, y: iconY, width: iconSize, height: iconSize)
                drawProviderIcon(item.driver, in: iconRect, ctx: ctx, isDarkBar: isDarkBar)

                var badgeExtra: CGFloat = 0
                if let badge = item.indexBadge {
                    badgeExtra = 3.0
                    let badgeAttr = NSAttributedString(
                        string: badge,
                        attributes: [
                            .font: badgeFont,
                            .foregroundColor: isDarkBar
                                ? NSColor.white.withAlphaComponent(0.95)
                                : NSColor.black.withAlphaComponent(0.90)
                        ]
                    )
                    let bSize = badgeAttr.size()
                    let pillW = max(bSize.width + 3.0, 8.0)
                    let pillH = max(bSize.height - 0.5, 8.5)
                    let pillRect = CGRect(
                        x: iconRect.maxX - pillW * 0.45,
                        y: iconRect.maxY - pillH + 1.5,
                        width: pillW,
                        height: pillH
                    )

                    ctx.saveGState()
                    let pillBg = isDarkBar
                        ? NSColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 0.96)
                        : NSColor(srgbRed: 0.95, green: 0.96, blue: 0.98, alpha: 0.96)
                    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)
                    ctx.setFillColor(pillBg.cgColor)
                    ctx.addPath(pillPath)
                    ctx.fillPath()
                    ctx.setStrokeColor(providerNSColor(item.driver, dark: isDarkBar).withAlphaComponent(0.75).cgColor)
                    ctx.setLineWidth(0.75)
                    ctx.addPath(pillPath)
                    ctx.strokePath()
                    ctx.restoreGState()

                    badgeAttr.draw(at: NSPoint(
                        x: pillRect.midX - bSize.width / 2,
                        y: pillRect.midY - bSize.height / 2
                    ))
                }

                let textX = cursorX + iconSize + badgeExtra + iconTextGap
                let textY = (height - item.textSize.height) / 2.0 - 0.5
                item.text.draw(at: NSPoint(x: textX, y: textY))

                if let dotColor = item.secondaryAlertColor {
                    ctx.saveGState()
                    let dotRect = CGRect(x: textX + ceil(item.textSize.width) + 1.5, y: 4.0, width: 3.5, height: 3.5)
                    ctx.setFillColor(dotColor.cgColor)
                    ctx.fillEllipse(in: dotRect)
                    ctx.restoreGState()
                }

                cursorX += item.totalWidth
            }

            if let overflowAttr {
                cursorX += itemSpacing
                let sz = overflowAttr.size()
                overflowAttr.draw(at: NSPoint(x: cursorX, y: (height - sz.height) / 2.0 - 0.5))
            }
        }

        return image
    }

    /// Pre-rasterizes into a 2x Retina NSBitmapImageRep so macOS menu bar replicants
    /// blit a tiny cached bitmap instead of re-invoking CoreGraphics vector drawing.
    private static func rasterizeMenuBarImage(
        size: NSSize,
        flipped: Bool,
        isTemplate: Bool,
        draw: (CGContext) -> Void
    ) -> NSImage {
        let scale: CGFloat = 2.0
        let pixelsW = max(1, Int(ceil(size.width * scale)))
        let pixelsH = max(1, Int(ceil(size.height * scale)))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsW,
            pixelsHigh: pixelsH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return NSImage(size: size)
        }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        if let graphicsCtx = NSGraphicsContext(bitmapImageRep: rep) {
            let flippedCtx = flipped
                ? NSGraphicsContext(cgContext: graphicsCtx.cgContext, flipped: true)
                : graphicsCtx
            NSGraphicsContext.current = flippedCtx
            let cg = flippedCtx.cgContext
            if flipped {
                cg.translateBy(x: 0, y: size.height)
                cg.scaleBy(x: 1, y: -1)
            }
            draw(cg)
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: size)
        image.addRepresentation(rep)
        image.isTemplate = isTemplate
        return image
    }

    private static func drawProviderIcon(
        _ driver: ProviderDriver,
        in rect: CGRect,
        ctx: CGContext,
        isDarkBar: Bool
    ) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        switch driver {
        case .claudeAgent:
            let cgPath = ClaudeLogoShape().path(in: rect).cgPath
            ctx.addPath(cgPath)
            ctx.setFillColor(providerNSColor(.claudeAgent, dark: isDarkBar).cgColor)
            ctx.fillPath(using: .evenOdd)

        case .codex:
            let cgPath = OpenAILogoShape().path(in: rect).cgPath
            ctx.addPath(cgPath)
            ctx.setFillColor(providerNSColor(.codex, dark: isDarkBar).cgColor)
            ctx.fillPath(using: .evenOdd)

        case .antigravity:
            let cgPath = AntigravityLogoShape().path(in: rect).cgPath
            ctx.addPath(cgPath)
            ctx.clip(using: .evenOdd)

            // Base Google Blue (#3186FF) for both bottom legs & lower arch
            ctx.setFillColor(NSColor(srgbRed: 0.192, green: 0.525, blue: 1.000, alpha: 1.0).cgColor)
            ctx.fill(rect)

            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let r = max(rect.width, rect.height)
            let blobs: [(CGPoint, CGFloat, NSColor)] = [
                // Green (#00B95C) on mid-left
                (CGPoint(x: rect.minX + rect.width * 0.20, y: rect.minY + rect.height * 0.44), r * 0.54,
                 NSColor(srgbRed: 0.000, green: 0.725, blue: 0.361, alpha: 1.0)),
                // Yellow (#FBBC04) on upper-left apex
                (CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.14), r * 0.44,
                 NSColor(srgbRed: 0.984, green: 0.737, blue: 0.016, alpha: 1.0)),
                // Red (#FC413D) on top-right crest
                (CGPoint(x: rect.minX + rect.width * 0.74, y: rect.minY + rect.height * 0.22), r * 0.54,
                 NSColor(srgbRed: 0.988, green: 0.255, blue: 0.239, alpha: 1.0)),
            ]

            for (center, radius, color) in blobs {
                let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
                let locations: [CGFloat] = [0.0, 1.0]
                if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
                    ctx.drawRadialGradient(
                        grad,
                        startCenter: center,
                        startRadius: 0,
                        endCenter: center,
                        endRadius: radius,
                        options: []
                    )
                }
            }

        case .other:
            ctx.setStrokeColor((isDarkBar ? NSColor.white : NSColor.black).withAlphaComponent(0.8).cgColor)
            ctx.setLineWidth(1.3)
            ctx.strokeEllipse(in: rect.insetBy(dx: 1.5, dy: 1.5))
        }
    }

    private static func providerNSColor(_ driver: ProviderDriver, dark: Bool) -> NSColor {
        switch driver {
        case .claudeAgent:
            return dark
                ? NSColor(srgbRed: 0.875, green: 0.494, blue: 0.365, alpha: 1.0)
                : NSColor(srgbRed: 0.753, green: 0.345, blue: 0.212, alpha: 1.0)
        case .codex:
            return dark
                ? NSColor(srgbRed: 0.955, green: 0.960, blue: 0.975, alpha: 1.0) // OpenAI monochrome white
                : NSColor(srgbRed: 0.078, green: 0.082, blue: 0.094, alpha: 1.0) // OpenAI monochrome black
        case .antigravity:
            return dark
                ? NSColor(srgbRed: 0.298, green: 0.553, blue: 0.980, alpha: 1.0)
                : NSColor(srgbRed: 0.161, green: 0.400, blue: 0.835, alpha: 1.0)
        case .other:
            return dark ? .white : .black
        }
    }

    private static func renderMicroBarsImage(
        accounts: [AccountUsage],
        displayMode: QuotaDisplayMode,
        warningThreshold: Int,
        now: Date,
        isDarkBar: Bool
    ) -> NSImage {
        struct BarSpec {
            let fraction: CGFloat? // nil => unknown/unavailable
            let severity: QuotaSeverity
        }

        let specs: [BarSpec] = accounts.map { account in
            guard let win = account.primaryWindow else {
                return BarSpec(fraction: nil, severity: .unknown)
            }
            let frac = displayMode == .used
                ? CGFloat(win.usedPercent / 100.0)
                : CGFloat(win.remainingPercent / 100.0)
            let sev = account.worstSeverity(warningRemainingThreshold: warningThreshold, at: now)
            return BarSpec(fraction: min(max(frac, 0), 1), severity: sev)
        }

        let barCount = specs.isEmpty ? 3 : specs.count
        let barWidth: CGFloat = 3.5
        let gap: CGFloat = 2.5
        let horizontalPadding: CGFloat = 2.0
        let height: CGFloat = 16.0
        let barHeight: CGFloat = 12.0
        let bottomY: CGFloat = 2.0
        let totalWidth = horizontalPadding * 2 + CGFloat(barCount) * barWidth + CGFloat(max(barCount - 1, 0)) * gap

        let hasAlert = specs.contains { $0.severity >= .caution }
        return rasterizeMenuBarImage(
            size: NSSize(width: totalWidth, height: height),
            flipped: false,
            isTemplate: !hasAlert
        ) { _ in
            if specs.isEmpty {
                let placeholderColor = isDarkBar
                    ? NSColor.white.withAlphaComponent(0.45)
                    : NSColor.black.withAlphaComponent(0.45)
                placeholderColor.setFill()
                for idx in 0..<3 {
                    let x = horizontalPadding + CGFloat(idx) * (barWidth + gap)
                    let h = barHeight * [0.45, 0.72, 0.30][idx]
                    let rect = NSRect(x: x, y: bottomY, width: barWidth, height: h)
                    NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5).fill()
                }
                return
            }

            for (idx, spec) in specs.enumerated() {
                let x = horizontalPadding + CGFloat(idx) * (barWidth + gap)
                let trackRect = NSRect(x: x, y: bottomY, width: barWidth, height: barHeight)

                let trackColor = isDarkBar
                    ? NSColor.white.withAlphaComponent(0.22)
                    : NSColor.black.withAlphaComponent(0.18)
                trackColor.setFill()
                NSBezierPath(roundedRect: trackRect, xRadius: 1.5, yRadius: 1.5).fill()

                // Unknown/missing quota leaves an unfilled track rather than pretending 100% available
                guard let clamped = spec.fraction else { continue }
                let fillHeight = clamped > 0 ? max(clamped * barHeight, 2.2) : 0

                let fillColor: NSColor
                if spec.severity >= .caution {
                    fillColor = Palette.severityNSColor(spec.severity, dark: isDarkBar)
                } else {
                    fillColor = isDarkBar
                        ? NSColor.white.withAlphaComponent(0.92)
                        : NSColor.black.withAlphaComponent(0.86)
                }

                if fillHeight > 0 {
                    let fillRect = NSRect(x: x, y: bottomY, width: barWidth, height: fillHeight)
                    fillColor.setFill()
                    NSBezierPath(roundedRect: fillRect, xRadius: 1.5, yRadius: 1.5).fill()
                } else if spec.severity == .exhausted {
                    let dotRect = NSRect(x: x, y: bottomY, width: barWidth, height: 2.5)
                    Palette.severityNSColor(.exhausted, dark: isDarkBar).setFill()
                    NSBezierPath(roundedRect: dotRect, xRadius: 1.25, yRadius: 1.25).fill()
                }
            }
        }
    }

    private static func renderCompactText(
        accounts: [AccountUsage],
        badges: [String: String],
        overflowCount: Int,
        displayMode: QuotaDisplayMode,
        warningThreshold: Int,
        now: Date,
        isDarkBar: Bool
    ) -> NSAttributedString {
        let baseFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        let tagColor = isDarkBar
            ? NSColor.white.withAlphaComponent(0.62)
            : NSColor.black.withAlphaComponent(0.58)
        let sepColor = isDarkBar
            ? NSColor.white.withAlphaComponent(0.28)
            : NSColor.black.withAlphaComponent(0.28)
        let normalValueColor = isDarkBar ? NSColor.white : NSColor.black

        let result = NSMutableAttributedString()
        for (idx, account) in accounts.enumerated() {
            if idx > 0 {
                result.append(NSAttributedString(
                    string: "  ",
                    attributes: [.font: baseFont, .foregroundColor: sepColor]
                ))
            }
            let tag = badges[account.id].map { "\(account.compactMenuPrefix)\($0)" } ?? account.compactMenuPrefix
            result.append(NSAttributedString(
                string: "\(tag) ",
                attributes: [.font: baseFont, .foregroundColor: tagColor]
            ))
            let valText: String
            let valColor: NSColor
            if let win = account.primaryWindow {
                let val = displayMode == .used ? win.usedPercent : win.remainingPercent
                let severity = account.headlineSeverity(warningRemainingThreshold: warningThreshold, at: now)
                valText = win.isExpired(at: now) ? "…" : QuotaFormatter.percent(val)
                valColor = severity >= .caution
                    ? Palette.severityNSColor(severity, dark: isDarkBar)
                    : normalValueColor
            } else {
                valText = "—"
                valColor = Palette.severityNSColor(.unknown, dark: isDarkBar)
            }
            result.append(NSAttributedString(
                string: valText,
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
                    .foregroundColor: valColor
                ]
            ))
        }
        if overflowCount > 0 {
            result.append(NSAttributedString(
                string: "  +\(overflowCount)",
                attributes: [.font: baseFont, .foregroundColor: tagColor]
            ))
        }
        return result
    }

    private static func buildTooltip(
        accounts: [AccountUsage],
        displayMode: QuotaDisplayMode,
        warningThreshold: Int,
        now: Date,
        isLoading: Bool,
        error: String?,
        language: AppLanguage
    ) -> String {
        if accounts.isEmpty {
            if let error { return "QuotaBar — \(error)" }
            return isLoading ? L10n.menuTooltipLoading(language) : L10n.menuTooltipEmpty(language)
        }
        let lines = accounts.map { account -> String in
            guard let win = account.primaryWindow else {
                return L10n.menuTooltipUnavailable(name: account.displayName, language)
            }
            let pct = displayMode == .used
                ? QuotaFormatter.percent(win.usedPercent)
                : QuotaFormatter.percent(win.remainingPercent)
            let reset = QuotaFormatter.countdown(
                until: win.resetsAt,
                now: now,
                hasMalformedTimestamp: win.hasMalformedResetTimestamp,
                language: language
            )
            let badge = account.worstSeverity(warningRemainingThreshold: warningThreshold, at: now)
                .badgeLabel(in: language)
            return L10n.menuTooltipAccount(
                name: account.displayName,
                pct: pct,
                isUsed: displayMode == .used,
                reset: reset,
                bankCount: account.resetCredits?.availableCount,
                severityBadge: badge,
                language
            )
        }
        return lines.joined(separator: "\n")
    }

    private static func buildAccessibilityLabel(
        accounts: [AccountUsage],
        displayMode: QuotaDisplayMode,
        warningThreshold: Int,
        now: Date,
        language: AppLanguage
    ) -> String {
        guard !accounts.isEmpty else { return "QuotaBar" }
        let summary = accounts.map { account -> String in
            guard let win = account.primaryWindow else {
                return L10n.accessibilityAccountUnavailable(name: account.displayName, language)
            }
            let pct = displayMode == .used
                ? QuotaFormatter.percent(win.usedPercent)
                : QuotaFormatter.percent(win.remainingPercent)
            let mode = displayMode.label(in: language).lowercased()
            let status = account.worstSeverity(warningRemainingThreshold: warningThreshold, at: now)
                .badgeLabel(in: language)
                .map { ", \($0)" } ?? ""
            return "\(account.displayName) \(pct) \(mode)\(status)"
        }.joined(separator: "; ")
        return "QuotaBar: \(summary)"
    }
}
