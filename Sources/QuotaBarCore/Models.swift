import Foundation

public enum ProviderDriver: Hashable, Sendable {
    case claudeAgent
    case codex
    case antigravity
    case other(String)

    public init(raw: String) {
        switch raw.lowercased() {
        case "claudeagent", "claude":
            self = .claudeAgent
        case "codex", "openai":
            self = .codex
        case "antigravity", "gemini":
            self = .antigravity
        default:
            self = .other(raw)
        }
    }

    public var sortRank: Int {
        switch self {
        case .claudeAgent: return 0
        case .codex: return 1
        case .antigravity: return 2
        case .other: return 3
        }
    }

    public var canonicalName: String {
        switch self {
        case .claudeAgent: return "Claude"
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .other(let name): return name
        }
    }
}

public enum WindowKind: Hashable, Sendable {
    case session
    case weekly
    case daily
    case other(String)

    public init(raw: String) {
        switch raw.lowercased() {
        case "session", "five_hour", "5h":
            self = .session
        case "weekly", "seven_day", "7d":
            self = .weekly
        case "daily", "day":
            self = .daily
        default:
            self = .other(raw)
        }
    }
}

public enum QuotaSeverity: Int, Comparable, Hashable, Sendable {
    case unknown = -1
    case healthy = 0
    case caution = 1
    case critical = 2
    case exhausted = 3

    public static func < (lhs: QuotaSeverity, rhs: QuotaSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public static func from(usedPercent: Double, warningRemainingThreshold: Int = 20) -> QuotaSeverity {
        guard usedPercent.isFinite else { return .unknown }
        let remaining = min(max(100.0 - usedPercent, 0), 100)
        return from(remainingPercent: remaining, warningThreshold: warningRemainingThreshold)
    }

    /// Evaluates severity from a single precise remaining percentage.
    /// - `<= 0.001%` remaining: `.exhausted` (strictly zero, never collides with `"1%"`)
    /// - `<= 5%` remaining (when threshold > 5): `.critical`
    /// - `<= warningThreshold%` remaining (inclusive): `.caution` (yellow warning)
    /// - `> warningThreshold%`: `.healthy`
    public static func from(remainingPercent: Double, warningThreshold: Int = 20) -> QuotaSeverity {
        guard remainingPercent.isFinite else { return .unknown }
        let rem = min(max(remainingPercent, 0), 100)
        if rem <= 0.001 { return .exhausted }
        let threshold = Double(max(warningThreshold, 1))
        if threshold > 5.0 && rem <= 5.0 { return .critical }
        if rem <= threshold { return .caution }
        return .healthy
    }

    public var badgeLabel: String? {
        switch self {
        case .unknown: return "Indisponível"
        case .healthy: return nil
        case .caution: return "Atenção"
        case .critical: return "Crítico"
        case .exhausted: return "Esgotado"
        }
    }
}

public enum PaceStatus: Equatable, Sendable {
    case underPace(deltaPercent: Double)
    case onPace
    case overPace(deltaPercent: Double)
    case exhausted
    case expired
    case unavailable

    public var summaryLabel: String? {
        switch self {
        case .underPace:
            return "Abaixo do ritmo"
        case .onPace:
            return "No ritmo"
        case .overPace(let delta):
            let rounded = Int(delta.rounded())
            return "+\(rounded)% acima do ritmo"
        case .exhausted:
            return "Limite atingido"
        case .expired:
            return "Aguardando atualização"
        case .unavailable:
            return nil
        }
    }
}

public struct ResetCredits: Hashable, Sendable {
    public let availableCount: Int
    public let nextExpiresAt: Date?

    public init?(availableCount: Int, nextExpiresAt: Date? = nil) {
        guard availableCount >= 0 else { return nil }
        self.availableCount = availableCount
        self.nextExpiresAt = nextExpiresAt
    }

    public func isExpiryPassed(at now: Date) -> Bool {
        guard let nextExpiresAt else { return false }
        return now >= nextExpiresAt
    }
}

public struct UsageWindow: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: WindowKind
    public let rawLabel: String
    public let usedPercent: Double
    public let remainingPercent: Double
    public let resetsAt: Date?
    public let hasMalformedResetTimestamp: Bool
    public let windowDurationMins: Int?

    public init(
        id: String,
        kind: WindowKind,
        rawLabel: String,
        usedPercent: Double,
        remainingPercent: Double? = nil,
        resetsAt: Date?,
        hasMalformedResetTimestamp: Bool = false,
        windowDurationMins: Int?
    ) {
        self.id = id
        self.kind = kind
        self.rawLabel = rawLabel

        // Single precise source of truth: derive remaining directly from precise usedPercent
        // (or invert remainingPercent if usedPercent was non-finite) so rounding never disagrees.
        let preciseUsed: Double
        if usedPercent.isFinite {
            preciseUsed = min(max(usedPercent, 0), 100)
        } else if let rem = remainingPercent, rem.isFinite {
            preciseUsed = min(max(100.0 - rem, 0), 100)
        } else {
            preciseUsed = 0
        }
        self.usedPercent = preciseUsed
        self.remainingPercent = min(max(100.0 - preciseUsed, 0), 100)
        self.resetsAt = resetsAt
        self.hasMalformedResetTimestamp = hasMalformedResetTimestamp
        // Bound valid rolling window durations (1 min .. 365 days) to prevent arithmetic overflow.
        if let mins = windowDurationMins, mins > 0, mins <= 525_600 {
            self.windowDurationMins = mins
        } else {
            self.windowDurationMins = nil
        }
    }

    public func isExpired(at now: Date) -> Bool {
        guard let resetsAt else { return false }
        return now >= resetsAt
    }

    public var severity: QuotaSeverity {
        severity(warningRemainingThreshold: 20)
    }

    public func severity(warningRemainingThreshold: Int, at now: Date? = nil) -> QuotaSeverity {
        if let now, isExpired(at: now) {
            return .healthy
        }
        return QuotaSeverity.from(remainingPercent: remainingPercent, warningThreshold: warningRemainingThreshold)
    }

    public var localizedLabel: String {
        switch id.lowercased() {
        case "seven_day", "primary", "gemini-weekly":
            return "Semanal"
        case "seven_day_fable":
            return "Fable · Semanal"
        case "seven_day_sonnet":
            return "Sonnet · Semanal"
        case "seven_day_opus":
            return "Opus · Semanal"
        case "five_hour", "gemini-5h":
            return "Sessão 5h"
        case "3p-5h":
            return "Claude & GPT · 5h"
        case "3p-weekly":
            return "Claude & GPT · Semanal"
        default:
            switch rawLabel.lowercased() {
            case "weekly": return "Semanal"
            case "session": return "Sessão"
            case "claude and gpt session": return "Claude & GPT · 5h"
            case "claude and gpt weekly": return "Claude & GPT · Semanal"
            default: return rawLabel
            }
        }
    }

    public var isSecondaryBucket: Bool {
        let lower = id.lowercased()
        return lower.contains("fable") || lower.contains("sonnet") || lower.contains("3p-")
    }

    /// Percentage of the rolling window time that has already elapsed (0...100),
    /// used to place the signature Window Pace Tick on the progress bar.
    public func elapsedWindowPercent(at now: Date) -> Double? {
        guard let resetsAt, let mins = windowDurationMins, mins > 0 else {
            return nil
        }
        let duration = TimeInterval(mins) * 60.0
        let windowStart = resetsAt.addingTimeInterval(-duration)
        let elapsed = now.timeIntervalSince(windowStart)
        if elapsed < 0 || now >= resetsAt {
            return nil
        }
        return min(max((elapsed / duration) * 100.0, 0), 100)
    }

    public func paceStatus(at now: Date) -> PaceStatus {
        if isExpired(at: now) {
            return .expired
        }
        if QuotaSeverity.from(remainingPercent: remainingPercent) == .exhausted {
            return .exhausted
        }
        guard let elapsed = elapsedWindowPercent(at: now) else {
            return .unavailable
        }
        let delta = usedPercent - elapsed
        if delta >= 8.0 {
            return .overPace(deltaPercent: delta)
        } else if delta <= -8.0 {
            return .underPace(deltaPercent: abs(delta))
        } else {
            return .onPace
        }
    }
}

public struct AccountUsage: Identifiable, Hashable, Sendable {
    public let id: String
    public let driver: ProviderDriver
    public let displayName: String
    public let email: String?
    public let plan: String?
    public let checkedAt: Date?
    public let windows: [UsageWindow]
    public let resetCredits: ResetCredits?

    public init(
        id: String,
        driver: ProviderDriver,
        displayName: String,
        email: String?,
        plan: String?,
        checkedAt: Date?,
        windows: [UsageWindow],
        resetCredits: ResetCredits? = nil
    ) {
        self.id = id
        self.driver = driver
        self.displayName = displayName
        self.email = email
        self.plan = plan
        self.checkedAt = checkedAt
        self.windows = windows
        self.resetCredits = resetCredits
    }

    public var resetCreditsAvailable: Int? {
        resetCredits?.availableCount
    }

    public var shortPlan: String? {
        guard let plan, !plan.isEmpty else { return nil }
        let cleaned = plan
            .replacingOccurrences(of: " Subscription", with: "")
            .replacingOccurrences(of: "Claude ", with: "")
            .replacingOccurrences(of: "ChatGPT ", with: "")
            .replacingOccurrences(of: " account", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? plan : cleaned
    }

    public var compactMenuPrefix: String {
        switch driver {
        case .claudeAgent: return "C"
        case .codex: return "Cx"
        case .antigravity: return "Ag"
        case .other: return String(displayName.prefix(2))
        }
    }

    public var compactMenuTag: String {
        switch driver {
        case .claudeAgent:
            let digits = displayName.filter(\.isNumber)
            return digits.isEmpty ? "C" : "C\(digits)"
        case .codex:
            return "Cx"
        case .antigravity:
            return "Ag"
        case .other:
            return String(displayName.prefix(2))
        }
    }

    /// Primary headline window shown in compact mode and menu bar gauge.
    public var primaryWindow: UsageWindow? {
        if let mainWeekly = windows.first(where: { $0.kind == .weekly && !$0.isSecondaryBucket }) {
            return mainWeekly
        }
        if let anyWeekly = windows.first(where: { $0.kind == .weekly }) {
            return anyWeekly
        }
        return windows.first
    }

    /// Most constrained non-expired window across all windows.
    public func mostConstrainedWindow(at now: Date? = nil) -> UsageWindow? {
        let active = windows.filter { w in
            guard let now else { return true }
            return !w.isExpired(at: now)
        }
        return (active.isEmpty ? windows : active).max(by: { $0.usedPercent < $1.usedPercent })
    }

    public var headlineSeverity: QuotaSeverity {
        headlineSeverity(warningRemainingThreshold: 20)
    }

    public func headlineSeverity(warningRemainingThreshold: Int, at now: Date? = nil) -> QuotaSeverity {
        guard let primary = primaryWindow else {
            return .unknown
        }
        return primary.severity(warningRemainingThreshold: warningRemainingThreshold, at: now)
    }

    public var worstSeverity: QuotaSeverity {
        worstSeverity(warningRemainingThreshold: 20)
    }

    public func worstSeverity(warningRemainingThreshold: Int, at now: Date? = nil) -> QuotaSeverity {
        guard !windows.isEmpty else { return .unknown }
        return windows
            .map { $0.severity(warningRemainingThreshold: warningRemainingThreshold, at: now) }
            .max() ?? .unknown
    }

    /// True if a secondary/session window is more severely constrained than the primary window.
    public func hasSecondaryAlert(warningRemainingThreshold: Int, at now: Date? = nil) -> Bool {
        let primarySev = headlineSeverity(warningRemainingThreshold: warningRemainingThreshold, at: now)
        let worstSev = worstSeverity(warningRemainingThreshold: warningRemainingThreshold, at: now)
        return worstSev >= .caution && worstSev > primarySev
    }

    public func isStale(at now: Date, threshold: TimeInterval = 20 * 60) -> Bool {
        guard let checkedAt else { return false }
        return now.timeIntervalSince(checkedAt) > threshold
    }
}

public enum DataSourceKind: String, Sendable {
    case t3CLI = "T3 Code"
    case agyCLI = "Antigravity CLI"
    case merged = "T3 Code + Antigravity"
}

public struct UsageLimitsSnapshot: Equatable, Sendable {
    public let readAt: Date
    public let cached: Bool
    public let source: DataSourceKind
    public let accounts: [AccountUsage]
    public let notices: [String]

    public init(
        readAt: Date,
        cached: Bool,
        source: DataSourceKind,
        accounts: [AccountUsage],
        notices: [String] = []
    ) {
        self.readAt = readAt
        self.cached = cached
        self.source = source
        self.accounts = accounts
        self.notices = notices
    }

    public var sortedAccounts: [AccountUsage] {
        accounts.sorted { lhs, rhs in
            if lhs.driver.sortRank != rhs.driver.sortRank {
                return lhs.driver.sortRank < rhs.driver.sortRank
            }
            let cmp = lhs.displayName.localizedStandardCompare(rhs.displayName)
            if cmp != .orderedSame {
                return cmp == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    /// Computes unique, deterministic disambiguation badges (e.g. "1", "2") per account ID
    /// whenever multiple accounts share the same provider driver.
    public func disambiguationBadges() -> [String: String] {
        let sorted = sortedAccounts
        var counts: [ProviderDriver: Int] = [:]
        for account in sorted {
            counts[account.driver, default: 0] += 1
        }
        var seen: [ProviderDriver: Int] = [:]
        var badges: [String: String] = [:]
        for account in sorted {
            guard (counts[account.driver] ?? 0) > 1 else { continue }
            let nextIndex = (seen[account.driver] ?? 0) + 1
            seen[account.driver] = nextIndex
            badges[account.id] = "\(nextIndex)"
        }
        return badges
    }

    public var latestCheckedAt: Date? {
        accounts.compactMap(\.checkedAt).max()
    }
}

public struct DailyActivityPoint: Identifiable, Hashable, Sendable {
    public let id: String // YYYY-MM-DD (UTC)
    public let day: String
    public let totalTokens: Int
    public let outputTokens: Int
    public let costUsd: Double

    public init(day: String, totalTokens: Int, outputTokens: Int, costUsd: Double) {
        self.id = day
        self.day = day
        self.totalTokens = totalTokens
        self.outputTokens = outputTokens
        self.costUsd = costUsd
    }
}

public struct ProviderWeeklySummary: Identifiable, Hashable, Sendable {
    public let id: String
    public let driver: ProviderDriver
    public let totalTokens: Int
    public let outputTokens: Int
    public let costUsd: Double
    public let cacheSavingsUsd: Double
    public let modelBuckets: Int
    public let unpricedRecords: Int
    public let dailyPoints: [DailyActivityPoint]

    public init(
        driver: ProviderDriver,
        totalTokens: Int,
        outputTokens: Int,
        costUsd: Double,
        cacheSavingsUsd: Double,
        modelBuckets: Int,
        unpricedRecords: Int = 0,
        dailyPoints: [DailyActivityPoint]
    ) {
        self.id = driver.canonicalName
        self.driver = driver
        self.totalTokens = totalTokens
        self.outputTokens = outputTokens
        self.costUsd = costUsd
        self.cacheSavingsUsd = cacheSavingsUsd
        self.modelBuckets = modelBuckets
        self.unpricedRecords = unpricedRecords
        self.dailyPoints = dailyPoints
    }
}

public struct WeeklyActivitySnapshot: Equatable, Sendable {
    public let readAt: Date
    public let sinceDay: String
    public let untilDay: String
    public let providers: [ProviderWeeklySummary]
    public let dailyTotals: [DailyActivityPoint]

    public init(
        readAt: Date,
        sinceDay: String,
        untilDay: String,
        providers: [ProviderWeeklySummary],
        dailyTotals: [DailyActivityPoint]
    ) {
        self.readAt = readAt
        self.sinceDay = sinceDay
        self.untilDay = untilDay
        self.providers = providers
        self.dailyTotals = dailyTotals
    }

    public var totalTokens: Int {
        providers.reduce(0) { acc, item in
            let (sum, overflow) = acc.addingReportingOverflow(item.totalTokens)
            return overflow ? Int.max : sum
        }
    }

    public var totalCostUsd: Double {
        providers.reduce(0) { $0 + ($1.costUsd.isFinite ? $1.costUsd : 0) }
    }

    public var totalCacheSavingsUsd: Double {
        providers.reduce(0) { $0 + ($1.cacheSavingsUsd.isFinite ? $1.cacheSavingsUsd : 0) }
    }

    public var hasUnpricedRecords: Bool {
        providers.contains { $0.unpricedRecords > 0 }
    }
}

public enum QuotaDisplayMode: String, CaseIterable, Sendable {
    case remaining
    case used

    public var label: String {
        switch self {
        case .remaining: return "Restante"
        case .used: return "Usado"
        }
    }
}

public enum MenuBarStyle: String, CaseIterable, Sendable {
    case providerIcons
    case microBars
    case compactText

    public var label: String {
        switch self {
        case .providerIcons: return "Ícones + %"
        case .microBars: return "Barras"
        case .compactText: return "Texto"
        }
    }
}
