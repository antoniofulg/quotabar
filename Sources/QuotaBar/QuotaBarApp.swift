import AppKit
import QuotaBarCore
import SwiftUI

@main
struct QuotaBarLauncher {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        if let snapIdx = args.firstIndex(of: "--snapshot"), snapIdx + 1 < args.count {
            let outputPath = args[snapIdx + 1]
            let isLight = args.contains("--light")
            let tab: AppTab = args.contains("--weekly") ? .weekly : .limits
            let compact = args.contains("--compact")
            // Default to sanitized demo data unless --live is explicitly passed,
            // preventing accidental publication of real account emails.
            let useDemo = !args.contains("--live")
            let menubarOnly = args.contains("--menubar-preview")
            let langPref: LanguagePreference
            if let langIdx = args.firstIndex(of: "--lang"), langIdx + 1 < args.count,
               let parsed = LanguagePreference(rawValue: args[langIdx + 1].lowercased()) {
                langPref = parsed
            } else {
                langPref = .system
            }
            if menubarOnly {
                SnapshotExporter.runMenuBarPreview(outputPath: outputPath, isLight: isLight, demo: useDemo)
            } else {
                SnapshotExporter.run(outputPath: outputPath, isLight: isLight, tab: tab, compact: compact, demo: useDemo, languagePreference: langPref)
            }
            return
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let store = UsageStore()
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var floatingPanel: NSPanel?
    private var appAppearanceObservation: NSKeyValueObservation?
    private var lastObservedIsDark: Bool?
    private var wakeObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        setupStatusItem()
        setupPopover()

        store.onMenuBarNeedsUpdate = { [weak self] in
            self?.updateStatusButton()
        }
        store.onFloatingChanged = { [weak self] floating in
            self?.floatingPanel?.level = floating ? .floating : .normal
        }

        lastObservedIsDark = NSApp.effectiveAppearance.isDark
        appAppearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                let nowDark = NSApp.effectiveAppearance.isDark
                guard nowDark != self.lastObservedIsDark else { return }
                self.lastObservedIsDark = nowDark
                MenuBarRenderer.invalidateCache()
                self.updateStatusButton()
            }
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.store.handleSystemWake()
            }
        }

        store.start()
        updateStatusButton()

        // Show compact floating HUD unobtrusively without stealing focus from active apps
        if !CommandLine.arguments.contains("--menubar-only") {
            showFloatingWindow(activateApp: false)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        appAppearanceObservation?.invalidate()
        appAppearanceObservation = nil
        store.stop()
    }

    func popoverDidShow(_ notification: Notification) {
        syncUIVisibility()
    }

    func popoverDidClose(_ notification: Notification) {
        syncUIVisibility()
    }

    func windowWillClose(_ notification: Notification) {
        syncUIVisibility()
    }

    private func syncUIVisibility() {
        let visible = (popover?.isShown ?? false) || (floatingPanel?.isVisible ?? false)
        store.setUIVisible(visible)
    }

    private func maxDashboardBodyHeight() -> CGFloat {
        let visibleHeight = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 800
        return max(320, min(visibleHeight * 0.72, 640))
    }

    private func setupMainMenu() {
        let lang = store.language
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L10n.refresh(lang), action: #selector(triggerRefresh), keyEquivalent: "r")
        appMenu.addItem(withTitle: L10n.closeWindow(lang), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.quitApp(lang), action: #selector(quitApp), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
    }

    private func setupPopover() {
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.delegate = self

        let contentView = MainDashboardView(
            store: store,
            isDetachedWindow: false,
            maxBodyHeight: maxDashboardBodyHeight(),
            onToggleDetach: { [weak self] in
                self?.popover?.performClose(nil)
                self?.showFloatingWindow(activateApp: true)
            },
            onQuit: { [weak self] in
                self?.quitApp()
            }
        )
        let hosting = NSHostingController(rootView: contentView)
        hosting.sizingOptions = [.preferredContentSize]
        pop.contentViewController = hosting
        self.popover = pop
    }

    private func updateStatusButton() {
        guard let button = statusItem?.button else { return }
        MenuBarRenderer.apply(to: button, store: store)
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showContextMenu(from: sender)
            return
        }
        guard let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            syncUIVisibility()
        }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        let lang = store.language
        let menu = NSMenu()
        menu.addItem(withTitle: L10n.openCompactPanel(lang), action: #selector(openFloatingFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: L10n.refreshNow(lang), action: #selector(triggerRefresh), keyEquivalent: "r")
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.quitApp(lang), action: #selector(quitApp), keyEquivalent: "q")
        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func openFloatingFromMenu() {
        showFloatingWindow(activateApp: true)
    }

    @objc private func triggerRefresh() {
        store.refreshManual()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    func showFloatingWindow(activateApp: Bool) {
        if let panel = floatingPanel {
            panel.level = store.isFloatingOnTop ? .floating : .normal
            if activateApp {
                panel.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            } else {
                panel.orderFrontRegardless()
            }
            syncUIVisibility()
            return
        }

        let contentView = MainDashboardView(
            store: store,
            isDetachedWindow: true,
            maxBodyHeight: maxDashboardBodyHeight(),
            onToggleDetach: {},
            onQuit: { [weak self] in
                self?.quitApp()
            }
        )
        let hosting = NSHostingController(rootView: contentView)
        hosting.sizingOptions = [.preferredContentSize]

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 356, height: 520),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.delegate = self
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.level = store.isFloatingOnTop ? .floating : .normal
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.contentViewController = hosting
        panel.layoutIfNeeded()

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let fitting = hosting.view.fittingSize
            let panelW: CGFloat = 356
            let panelH = min(max(fitting.height, 280), visible.height - 48)
            let x = visible.maxX - panelW - 24
            let y = visible.maxY - panelH - 24
            panel.setFrame(NSRect(x: x, y: y, width: panelW, height: panelH), display: true)
        } else {
            panel.center()
        }

        self.floatingPanel = panel
        if activateApp {
            panel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            panel.orderFrontRegardless()
        }
        syncUIVisibility()
    }
}

// MARK: - Deterministic Snapshot Exporter for Visual Verification

@MainActor
enum SnapshotExporter {
    static func run(outputPath: String, isLight: Bool, tab: AppTab, compact: Bool, demo: Bool, languagePreference: LanguagePreference = .system) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let store: UsageStore
        if demo {
            store = UsageStore(service: DemoUsageService())
        } else {
            store = UsageStore()
        }
        store.languagePreference = languagePreference
        store.selectedTab = tab
        store.compactMode = compact

        let semaphore = DispatchSemaphore(value: 0)
        Task {
            await store.refreshAll(forceWeekly: true, userInitiated: true)
            semaphore.signal()
        }
        let deadline = Date().addingTimeInterval(12)
        while semaphore.wait(timeout: .now()) == .timedOut && Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }

        let rootView = MainDashboardView(
            store: store,
            isDetachedWindow: true,
            maxBodyHeight: 720,
            onToggleDetach: {},
            onQuit: {}
        )
        .environment(\.colorScheme, isLight ? .light : .dark)

        let hosting = NSHostingView(rootView: rootView)
        hosting.appearance = NSAppearance(named: isLight ? .aqua : .darkAqua)
        let fitting = hosting.fittingSize
        let size = NSSize(width: 356, height: max(fitting.height, 260))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fputs("Failed to create bitmap rep\n", stderr)
            exit(1)
        }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current = ctx
        hosting.appearance?.performAsCurrentDrawingAppearance {
            hosting.displayIgnoringOpacity(hosting.bounds, in: ctx!)
        }
        NSGraphicsContext.restoreGraphicsState()

        if let png = rep.representation(using: .png, properties: [:]) {
            do {
                try png.write(to: URL(fileURLWithPath: outputPath))
                print("Wrote snapshot to \(outputPath) (\(Int(size.width))x\(Int(size.height))@2x)")
            } catch {
                fputs("Failed to write snapshot: \(error)\n", stderr)
                exit(1)
            }
        }
    }

    static func runMenuBarPreview(outputPath: String, isLight: Bool, demo: Bool) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let store = demo ? UsageStore(service: DemoUsageService()) : UsageStore()
        let semaphore = DispatchSemaphore(value: 0)
        Task {
            await store.refreshAll(forceWeekly: false, userInitiated: true)
            semaphore.signal()
        }
        let deadline = Date().addingTimeInterval(12)
        while semaphore.wait(timeout: .now()) == .timedOut && Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }

        let snapshot = store.snapshot
        let accounts = snapshot?.sortedAccounts ?? []
        let badges = snapshot?.disambiguationBadges() ?? [:]
        let barImage = MenuBarRenderer.renderProviderIconsImage(
            accounts: accounts,
            badges: badges,
            displayMode: store.displayMode,
            warningThreshold: store.warningRemainingThreshold,
            now: store.now,
            isDarkBar: !isLight
        )

        let padX: CGFloat = 14
        let height: CGFloat = 28
        let width = barImage.size.width + padX * 2
        let scale: CGFloat = 2.0

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(ceil(width) * scale),
            pixelsHigh: Int(height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { exit(1) }
        rep.size = NSSize(width: ceil(width), height: height)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let bg = isLight
            ? NSColor(srgbRed: 0.93, green: 0.935, blue: 0.95, alpha: 1.0)
            : NSColor(srgbRed: 0.11, green: 0.115, blue: 0.135, alpha: 1.0)
        bg.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: ceil(width), height: height), xRadius: 7, yRadius: 7).fill()
        let drawY = (height - barImage.size.height) / 2.0
        barImage.draw(in: NSRect(x: padX, y: drawY, width: barImage.size.width, height: barImage.size.height))
        NSGraphicsContext.restoreGraphicsState()

        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: outputPath))
            print("Wrote menu bar preview to \(outputPath)")
        }
    }
}

/// Sanitized demo data provider used by default for `--snapshot` documentation screenshots.
private struct DemoUsageService: UsageDataProviding {
    func fetchLimits(
        sourcePreference: DataSourcePreference,
        allowAgyFallback: Bool
    ) async throws -> UsageLimitsSnapshot {
        let now = Date()
        return UsageLimitsSnapshot(
            readAt: now,
            cached: true,
            source: .t3CLI,
            accounts: [
                AccountUsage(
                    id: "demo:claude-1",
                    driver: .claudeAgent,
                    displayName: "Claude 1",
                    email: "personal@example.com",
                    plan: "Claude Ultra Subscription",
                    checkedAt: now.addingTimeInterval(-90),
                    windows: [
                        UsageWindow(
                            id: "seven_day",
                            kind: .weekly,
                            rawLabel: "Weekly",
                            usedPercent: 100,
                            resetsAt: now.addingTimeInterval(17 * 3600 + 35 * 60),
                            windowDurationMins: 10080
                        ),
                        UsageWindow(
                            id: "seven_day_fable",
                            kind: .weekly,
                            rawLabel: "Fable",
                            usedPercent: 4,
                            resetsAt: now.addingTimeInterval(17 * 3600 + 35 * 60),
                            windowDurationMins: 10080
                        )
                    ]
                ),
                AccountUsage(
                    id: "demo:claude-2",
                    driver: .claudeAgent,
                    displayName: "Claude 2",
                    email: "work@example.com",
                    plan: "Claude Ultra Subscription",
                    checkedAt: now.addingTimeInterval(-90),
                    windows: [
                        UsageWindow(
                            id: "seven_day",
                            kind: .weekly,
                            rawLabel: "Weekly",
                            usedPercent: 84,
                            resetsAt: now.addingTimeInterval(2 * 86400 + 6 * 3600),
                            windowDurationMins: 10080
                        ),
                        UsageWindow(
                            id: "seven_day_fable",
                            kind: .weekly,
                            rawLabel: "Fable",
                            usedPercent: 0,
                            resetsAt: now.addingTimeInterval(2 * 86400 + 6 * 3600),
                            windowDurationMins: 10080
                        )
                    ]
                ),
                AccountUsage(
                    id: "demo:codex",
                    driver: .codex,
                    displayName: "Codex",
                    email: "personal@example.com",
                    plan: "ChatGPT Pro 200 Subscription",
                    checkedAt: now.addingTimeInterval(-120),
                    windows: [
                        UsageWindow(
                            id: "primary",
                            kind: .weekly,
                            rawLabel: "Weekly",
                            usedPercent: 0,
                            resetsAt: now.addingTimeInterval(6 * 86400 + 18 * 3600),
                            windowDurationMins: 10080
                        )
                    ],
                    resetCredits: ResetCredits(
                        availableCount: 1,
                        nextExpiresAt: now.addingTimeInterval(14 * 86400)
                    )
                ),
                AccountUsage(
                    id: "demo:antigravity",
                    driver: .antigravity,
                    displayName: "Antigravity",
                    email: "personal@example.com",
                    plan: "Google account",
                    checkedAt: now.addingTimeInterval(-60),
                    windows: [
                        UsageWindow(
                            id: "gemini-5h",
                            kind: .session,
                            rawLabel: "Session",
                            usedPercent: 8,
                            resetsAt: now.addingTimeInterval(3 * 3600 + 50 * 60),
                            windowDurationMins: 300
                        ),
                        UsageWindow(
                            id: "gemini-weekly",
                            kind: .weekly,
                            rawLabel: "Weekly",
                            usedPercent: 18,
                            resetsAt: now.addingTimeInterval(4 * 86400 + 17 * 3600),
                            windowDurationMins: 10080
                        ),
                        UsageWindow(
                            id: "3p-5h",
                            kind: .session,
                            rawLabel: "Claude and GPT session",
                            usedPercent: 0,
                            resetsAt: nil,
                            windowDurationMins: 300
                        ),
                        UsageWindow(
                            id: "3p-weekly",
                            kind: .weekly,
                            rawLabel: "Claude and GPT weekly",
                            usedPercent: 51,
                            resetsAt: now.addingTimeInterval(4 * 86400 + 15 * 3600),
                            windowDurationMins: 10080
                        )
                    ]
                )
            ]
        )
    }

    func fetchWeeklyActivity(days: Int) async throws -> WeeklyActivitySnapshot {
        let now = Date()
        let daily: [DailyActivityPoint] = [
            DailyActivityPoint(day: "2026-12-24", totalTokens: 2_800_000_000, outputTokens: 18_000_000, costUsd: 980),
            DailyActivityPoint(day: "2026-12-25", totalTokens: 2_600_000_000, outputTokens: 15_000_000, costUsd: 890),
            DailyActivityPoint(day: "2026-12-26", totalTokens: 2_900_000_000, outputTokens: 19_000_000, costUsd: 1020),
            DailyActivityPoint(day: "2026-12-27", totalTokens: 1_900_000_000, outputTokens: 11_000_000, costUsd: 640),
            DailyActivityPoint(day: "2026-12-28", totalTokens: 3_400_000_000, outputTokens: 24_000_000, costUsd: 1290),
            DailyActivityPoint(day: "2026-12-29", totalTokens: 4_500_000_000, outputTokens: 31_000_000, costUsd: 1680),
            DailyActivityPoint(day: "2026-12-30", totalTokens: 920_000_000, outputTokens: 7_200_000, costUsd: 340),
        ]
        return WeeklyActivitySnapshot(
            readAt: now,
            sinceDay: "2026-12-24",
            untilDay: "2026-12-30",
            providers: [
                ProviderWeeklySummary(driver: .claudeAgent, totalTokens: 12_400_000_000, outputTokens: 82_000_000, costUsd: 4920, cacheSavingsUsd: 31_400, modelBuckets: 14, dailyPoints: daily),
                ProviderWeeklySummary(driver: .codex, totalTokens: 620_000_000, outputTokens: 5_200_000, costUsd: 295, cacheSavingsUsd: 1_820, modelBuckets: 6, dailyPoints: daily),
                ProviderWeeklySummary(driver: .antigravity, totalTokens: 6_000_000_000, outputTokens: 38_000_000, costUsd: 1625, cacheSavingsUsd: 14_900, modelBuckets: 10, dailyPoints: daily),
            ],
            dailyTotals: daily
        )
    }
}
