import Foundation
import Observation
import QuotaBarCore

enum AppTab: String, CaseIterable {
    case limits
    case weekly

    func title(in language: AppLanguage) -> String {
        switch self {
        case .limits: return L10n.tabLimits(language)
        case .weekly: return L10n.tabWeekly(language)
        }
    }
}

@MainActor
@Observable
final class UsageStore {
    var snapshot: UsageLimitsSnapshot?
    var weeklyActivity: WeeklyActivitySnapshot?
    var isLoading: Bool = true
    var isRefreshing: Bool = false
    var isLoadingWeekly: Bool = false
    var errorMessage: String?
    var weeklyErrorMessage: String?
    var now: Date = Date()
    var selectedTab: AppTab = .limits

    var refreshIntervalSeconds: Int {
        didSet {
            UserDefaults.standard.set(refreshIntervalSeconds, forKey: Keys.refreshInterval)
            restartPolling()
        }
    }

    var displayMode: QuotaDisplayMode {
        didSet {
            UserDefaults.standard.set(displayMode.rawValue, forKey: Keys.displayMode)
            onMenuBarNeedsUpdate?()
        }
    }

    var compactMode: Bool {
        didSet {
            UserDefaults.standard.set(compactMode, forKey: Keys.compactMode)
        }
    }

    var menuBarStyle: MenuBarStyle {
        didSet {
            UserDefaults.standard.set(menuBarStyle.rawValue, forKey: Keys.menuBarStyle)
            onMenuBarNeedsUpdate?()
        }
    }

    var isFloatingOnTop: Bool {
        didSet {
            UserDefaults.standard.set(isFloatingOnTop, forKey: Keys.floatingOnTop)
            onFloatingChanged?(isFloatingOnTop)
        }
    }

    var warningRemainingThreshold: Int {
        didSet {
            UserDefaults.standard.set(warningRemainingThreshold, forKey: Keys.warningThreshold)
            onMenuBarNeedsUpdate?()
        }
    }

    /// Opt-in `agy usage --json` support when running without T3 Code. Off by default.
    var allowAgyFallback: Bool {
        didSet {
            UserDefaults.standard.set(allowAgyFallback, forKey: Keys.allowAgyFallback)
        }
    }

    var dataSourcePreference: DataSourcePreference {
        didSet {
            UserDefaults.standard.set(dataSourcePreference.rawValue, forKey: Keys.dataSourcePreference)
            refreshManual()
        }
    }

    var languagePreference: LanguagePreference {
        didSet {
            UserDefaults.standard.set(languagePreference.rawValue, forKey: Keys.languagePreference)
            onMenuBarNeedsUpdate?()
        }
    }

    var clockFormat: ClockFormatPreference {
        didSet {
            UserDefaults.standard.set(clockFormat.rawValue, forKey: Keys.clockFormat)
        }
    }

    var language: AppLanguage {
        languagePreference.resolved()
    }

    var onMenuBarNeedsUpdate: (() -> Void)?
    var onFloatingChanged: ((Bool) -> Void)?

    private let service: any UsageDataProviding
    private var pollTask: Task<Void, Never>?
    private var clockTask: Task<Void, Never>?
    private var activeRefreshTask: Task<Void, Never>?
    private var activeWeeklyTask: Task<Void, Never>?
    private var isStopped: Bool = false
    private var isUIVisible: Bool = false

    private var consecutiveLimitFailures: Int = 0
    private var lastAgyQuery: Date?
    private var lastWeeklySuccess: Date?
    private var lastWeeklyAttempt: Date?
    private var consecutiveWeeklyFailures: Int = 0

    private enum Keys {
        static let refreshInterval = "QuotaBar.refreshIntervalSeconds"
        static let displayMode = "QuotaBar.displayMode"
        static let compactMode = "QuotaBar.compactMode"
        static let menuBarStyle = "QuotaBar.menuBarStyle"
        static let floatingOnTop = "QuotaBar.floatingOnTop"
        static let warningThreshold = "QuotaBar.warningRemainingThreshold"
        static let allowAgyFallback = "QuotaBar.allowAgyFallback"
        static let dataSourcePreference = "QuotaBar.dataSourcePreference"
        static let languagePreference = "QuotaBar.languagePreference"
        static let clockFormat = "QuotaBar.clockFormat"
    }

    init(service: any UsageDataProviding = CLIUsageService()) {
        self.service = service
        let defaults = UserDefaults.standard
        let savedInterval = defaults.integer(forKey: Keys.refreshInterval)
        self.refreshIntervalSeconds = [30, 60, 120, 300].contains(savedInterval) ? savedInterval : 30
        if let rawMode = defaults.string(forKey: Keys.displayMode),
           let parsedMode = QuotaDisplayMode(rawValue: rawMode) {
            self.displayMode = parsedMode
        } else {
            self.displayMode = .remaining
        }
        self.compactMode = defaults.bool(forKey: Keys.compactMode)
        if let rawStyle = defaults.string(forKey: Keys.menuBarStyle),
           let parsedStyle = MenuBarStyle(rawValue: rawStyle) {
            self.menuBarStyle = parsedStyle
        } else {
            self.menuBarStyle = .providerIcons
        }
        if defaults.object(forKey: Keys.floatingOnTop) == nil {
            self.isFloatingOnTop = true
        } else {
            self.isFloatingOnTop = defaults.bool(forKey: Keys.floatingOnTop)
        }
        let savedWarning = defaults.integer(forKey: Keys.warningThreshold)
        self.warningRemainingThreshold = [5, 10, 15, 20].contains(savedWarning) ? savedWarning : 20
        self.allowAgyFallback = defaults.bool(forKey: Keys.allowAgyFallback)
        if let rawSource = defaults.string(forKey: Keys.dataSourcePreference),
           let parsedSource = DataSourcePreference(rawValue: rawSource) {
            self.dataSourcePreference = parsedSource
        } else {
            self.dataSourcePreference = .auto
        }
        if let rawLang = defaults.string(forKey: Keys.languagePreference),
           let parsedLang = LanguagePreference(rawValue: rawLang) {
            self.languagePreference = parsedLang
        } else {
            self.languagePreference = .system
        }
        if let rawClock = defaults.string(forKey: Keys.clockFormat),
           let parsedClock = ClockFormatPreference(rawValue: rawClock) {
            self.clockFormat = parsedClock
        } else {
            self.clockFormat = .h24
        }
    }

    func start() {
        isStopped = false
        restartPolling()
        triggerRefresh(forceWeekly: true, userInitiated: false)
    }

    func stop() {
        isStopped = true
        pollTask?.cancel()
        pollTask = nil
        clockTask?.cancel()
        clockTask = nil
        activeRefreshTask?.cancel()
        activeRefreshTask = nil
        activeWeeklyTask?.cancel()
        activeWeeklyTask = nil
    }

    /// Suspends the 15s countdown timer when both popover and floating panel are hidden
    /// to avoid unnecessary idle wakeups.
    func setUIVisible(_ visible: Bool) {
        isUIVisible = visible
        if visible {
            now = Date()
            if clockTask == nil && !isStopped {
                startClock()
            }
        } else {
            clockTask?.cancel()
            clockTask = nil
        }
    }

    func handleSystemWake() {
        guard !isStopped else { return }
        now = Date()
        consecutiveLimitFailures = 0
        consecutiveWeeklyFailures = 0
        triggerRefresh(forceWeekly: false, userInitiated: false)
    }

    func refreshManual() {
        consecutiveLimitFailures = 0
        consecutiveWeeklyFailures = 0
        triggerRefresh(forceWeekly: true, userInitiated: true)
    }

    func ensureWeeklyLoaded() {
        guard !isStopped, activeWeeklyTask == nil else { return }
        let nowDate = Date()
        if let lastSuccess = lastWeeklySuccess, nowDate.timeIntervalSince(lastSuccess) < 180 {
            return
        }
        if let lastAttempt = lastWeeklyAttempt, nowDate.timeIntervalSince(lastAttempt) < weeklyBackoffSeconds {
            return
        }
        activeWeeklyTask = Task { [weak self] in
            await self?.fetchWeekly()
            self?.activeWeeklyTask = nil
        }
    }

    private func triggerRefresh(forceWeekly: Bool, userInitiated: Bool) {
        guard !isStopped, activeRefreshTask == nil else { return }
        activeRefreshTask = Task { [weak self] in
            await self?.refreshAll(forceWeekly: forceWeekly, userInitiated: userInitiated)
            self?.activeRefreshTask = nil
        }
    }

    func refreshAll(forceWeekly: Bool = false, userInitiated: Bool = false) async {
        guard !isStopped, !isRefreshing else { return }
        isRefreshing = true
        defer {
            isRefreshing = false
            if !isStopped {
                isLoading = false
                now = Date()
                onMenuBarNeedsUpdate?()
            }
        }

        // Only permit opt-in Antigravity CLI query on manual refresh or after >= 180s cooldown
        // so standalone polling never hits Google aggressively.
        let agyCooldownElapsed = lastAgyQuery.map { Date().timeIntervalSince($0) >= 180 } ?? true
        let permitAgy = allowAgyFallback && (userInitiated || agyCooldownElapsed)

        var limitsSucceeded = false
        var usedT3Source = false
        do {
            let fresh = try await service.fetchLimits(
                sourcePreference: dataSourcePreference,
                allowAgyFallback: permitAgy
            )
            guard !Task.isCancelled, !isStopped else { return }
            self.snapshot = fresh
            self.errorMessage = nil
            self.consecutiveLimitFailures = 0
            limitsSucceeded = true
            usedT3Source = (fresh.source == .t3CLI)
            if permitAgy && (fresh.source == .agyCLI || fresh.accounts.contains(where: { $0.id == "agy-cli:antigravity" })) {
                self.lastAgyQuery = Date()
            }
            self.now = Date()
            self.onMenuBarNeedsUpdate?()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, !isStopped else { return }
            self.consecutiveLimitFailures = min(self.consecutiveLimitFailures + 1, 6)
            self.errorMessage = error.localizedDescription
        }

        guard !Task.isCancelled, !isStopped else { return }

        // Only poll `t3 usage tokens` when T3 Code is active (or user explicitly switched to 7d tab).
        let shouldAttemptWeekly: Bool
        if dataSourcePreference == .standalone {
            shouldAttemptWeekly = false
            if weeklyActivity == nil {
                weeklyErrorMessage = L10n.weeklyRequiresT3(language)
            }
        } else if userInitiated && forceWeekly {
            shouldAttemptWeekly = true
        } else if !limitsSucceeded || !usedT3Source {
            shouldAttemptWeekly = false
        } else if forceWeekly {
            shouldAttemptWeekly = true
        } else {
            let nowDate = Date()
            let successStale = lastWeeklySuccess.map { nowDate.timeIntervalSince($0) > 300 } ?? true
            let backoffElapsed = lastWeeklyAttempt.map { nowDate.timeIntervalSince($0) >= weeklyBackoffSeconds } ?? true
            shouldAttemptWeekly = successStale && backoffElapsed
        }

        if shouldAttemptWeekly {
            await fetchWeekly()
        }
    }

    private func fetchWeekly() async {
        guard !isStopped, !isLoadingWeekly else { return }
        isLoadingWeekly = true
        lastWeeklyAttempt = Date()
        defer { isLoadingWeekly = false }
        do {
            let activity = try await service.fetchWeeklyActivity(days: 7)
            guard !Task.isCancelled, !isStopped else { return }
            self.weeklyActivity = activity
            self.weeklyErrorMessage = nil
            self.lastWeeklySuccess = Date()
            self.consecutiveWeeklyFailures = 0
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, !isStopped else { return }
            self.consecutiveWeeklyFailures = min(self.consecutiveWeeklyFailures + 1, 6)
            self.weeklyErrorMessage = error.localizedDescription
        }
    }

    private var currentPollDelaySeconds: Int {
        let base = max(refreshIntervalSeconds, 15)
        guard consecutiveLimitFailures > 0 else { return base }
        let factor = min(1 << min(consecutiveLimitFailures, 4), 10)
        return min(base * factor, 300)
    }

    private var weeklyBackoffSeconds: TimeInterval {
        guard consecutiveWeeklyFailures > 0 else { return 0 }
        let factor = min(1 << min(consecutiveWeeklyFailures - 1, 4), 16)
        return min(TimeInterval(60 * factor), 900)
    }

    private func startClock() {
        clockTask?.cancel()
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15), tolerance: .seconds(2))
                guard !Task.isCancelled, let self, !self.isStopped, self.isUIVisible else { break }
                self.now = Date()
            }
        }
    }

    private func restartPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                let delay = self?.currentPollDelaySeconds ?? 30
                try? await Task.sleep(for: .seconds(delay), tolerance: .seconds(2))
                guard !Task.isCancelled, let self, !self.isStopped else { break }
                await self.refreshAll(forceWeekly: false, userInitiated: false)
            }
        }
    }
}
