import Foundation

public enum UsageParseError: Error, LocalizedError, Sendable {
    case invalidJSON(String)
    case missingRequiredField(String)
    case emptyOutput

    public var errorDescription: String? {
        let lang = AppLanguage.resolve()
        switch self {
        case .invalidJSON(let detail):
            return L10n.parseInvalidJSON(detail, lang)
        case .missingRequiredField(let field):
            return L10n.parseMissingField(field, lang)
        case .emptyOutput:
            return L10n.parseEmptyOutput(lang)
        }
    }
}

public enum DateParser {
    private static let isoFractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let isoStandard = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    public static func parseISO8601(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        if let date = try? isoFractional.parse(value) {
            return date
        }
        return try? isoStandard.parse(value)
    }
}

// MARK: - Safe Lossy Decoding Helper

private struct LossyElement<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) {
        self.value = try? T(from: decoder)
    }
}

// MARK: - T3 Usage Limits Parser

public enum T3LimitsParser {
    private struct RawResponse: Decodable {
        let readAt: String?
        let cached: Bool?
        let accounts: [LossyElement<RawAccount>]?
        let notices: [RawNotice]?
    }

    private struct RawNotice: Decodable {
        let message: String

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                self.message = text
                return
            }
            if let obj = try? container.decode([String: String].self) {
                self.message = obj["message"] ?? obj["text"] ?? obj.values.first ?? ""
                return
            }
            self.message = ""
        }
    }

    private struct RawAccount: Decodable {
        let id: String
        let driver: String
        let displayName: String
        let email: String?
        let plan: String?
        let limits: RawLimits?
    }

    private struct RawLimits: Decodable {
        let checkedAt: String?
        let windows: [LossyElement<RawWindow>]?
        let resetCredits: RawResetCredits?
    }

    private struct RawResetCredits: Decodable {
        let availableCount: Int?
        let nextExpiresAt: String?
    }

    private struct RawWindow: Decodable {
        let id: String
        let kind: String
        let label: String
        let usedPercent: Double
        let remainingPercent: Double?
        let resetsAt: String?
        let windowDurationMins: Int?
    }

    public static func parse(data: Data, fallbackNow: Date = Date()) throws -> UsageLimitsSnapshot {
        guard !data.isEmpty else {
            throw UsageParseError.emptyOutput
        }
        let raw: RawResponse
        do {
            raw = try JSONDecoder().decode(RawResponse.self, from: data)
        } catch {
            throw UsageParseError.invalidJSON(error.localizedDescription)
        }

        guard let rawAccounts = raw.accounts else {
            throw UsageParseError.missingRequiredField("accounts")
        }

        let readAt = DateParser.parseISO8601(raw.readAt) ?? fallbackNow
        var skippedCount = 0
        var accounts: [AccountUsage] = []

        for element in rawAccounts {
            guard let acc = element.value else {
                skippedCount += 1
                continue
            }
            let checkedAt = DateParser.parseISO8601(acc.limits?.checkedAt)
            let windows: [UsageWindow] = (acc.limits?.windows ?? []).compactMap { wElem -> UsageWindow? in
                guard let win = wElem.value else { return nil }
                guard win.usedPercent.isFinite || (win.remainingPercent?.isFinite ?? false) else {
                    return nil
                }
                let parsedReset = DateParser.parseISO8601(win.resetsAt)
                let malformedReset = (win.resetsAt != nil && !(win.resetsAt?.isEmpty ?? true) && parsedReset == nil)
                return UsageWindow(
                    id: win.id,
                    kind: WindowKind(raw: win.kind),
                    rawLabel: win.label,
                    usedPercent: win.usedPercent,
                    remainingPercent: win.remainingPercent,
                    resetsAt: parsedReset,
                    hasMalformedResetTimestamp: malformedReset,
                    windowDurationMins: win.windowDurationMins
                )
            }

            let credits: ResetCredits?
            if let rc = acc.limits?.resetCredits, let count = rc.availableCount {
                credits = ResetCredits(
                    availableCount: count,
                    nextExpiresAt: DateParser.parseISO8601(rc.nextExpiresAt)
                )
            } else {
                credits = nil
            }

            accounts.append(AccountUsage(
                id: acc.id,
                driver: ProviderDriver(raw: acc.driver),
                displayName: acc.displayName,
                email: acc.email,
                plan: acc.plan,
                checkedAt: checkedAt,
                windows: windows,
                resetCredits: credits
            ))
        }

        var notices = (raw.notices ?? []).map(\.message).filter { !$0.isEmpty }
        if skippedCount > 0 {
            notices.append(L10n.skippedAccountsNotice(skippedCount, .resolve()))
        }

        return UsageLimitsSnapshot(
            readAt: readAt,
            cached: raw.cached ?? true,
            source: .t3CLI,
            accounts: accounts,
            notices: notices
        )
    }
}

// MARK: - T3 Usage Tokens Parser (7-Day Activity)

public enum T3TokensParser {
    private struct RawResponse: Decodable {
        let readAt: String?
        let sinceDay: String
        let untilDay: String
        let buckets: [LossyElement<RawBucket>]?
    }

    private struct RawBucket: Decodable {
        let day: String
        let provider: String
        let totals: RawTotals
        let costUsd: Double?
        let cacheSavingsUsd: Double?
        let unpricedRecords: Int?
    }

    private struct RawTotals: Decodable {
        let uncachedInputTokens: Int?
        let cachedInputTokens: Int?
        let cacheCreationTokens: Int?
        let outputTokens: Int?
    }

    private static func saturatingAdd(_ a: Int, _ b: Int) -> Int {
        let safeB = max(0, b)
        let (sum, overflow) = a.addingReportingOverflow(safeB)
        return overflow ? Int.max : sum
    }

    public static func parse(data: Data, fallbackNow: Date = Date()) throws -> WeeklyActivitySnapshot {
        guard !data.isEmpty else {
            throw UsageParseError.emptyOutput
        }
        let raw: RawResponse
        do {
            raw = try JSONDecoder().decode(RawResponse.self, from: data)
        } catch {
            throw UsageParseError.invalidJSON(error.localizedDescription)
        }

        guard let rawBuckets = raw.buckets else {
            throw UsageParseError.missingRequiredField("buckets")
        }

        let allDays = buildDayRange(since: raw.sinceDay, until: raw.untilDay)
        let allowedDaySet = Set(allDays)

        var byProvider: [ProviderDriver: (tokens: Int, output: Int, cost: Double, savings: Double, buckets: Int, unpriced: Int, perDay: [String: (Int, Int, Double)])] = [:]
        var dailyAggregate: [String: (tokens: Int, output: Int, cost: Double)] = [:]

        for elem in rawBuckets {
            guard let bucket = elem.value else { continue }
            guard allowedDaySet.contains(bucket.day) else { continue }

            let driver = ProviderDriver(raw: bucket.provider)
            let tokens = saturatingAdd(
                saturatingAdd(max(0, bucket.totals.uncachedInputTokens ?? 0), max(0, bucket.totals.cachedInputTokens ?? 0)),
                saturatingAdd(max(0, bucket.totals.cacheCreationTokens ?? 0), max(0, bucket.totals.outputTokens ?? 0))
            )
            let output = max(0, bucket.totals.outputTokens ?? 0)
            let cost = (bucket.costUsd?.isFinite ?? false) ? max(0, bucket.costUsd ?? 0) : 0
            let savings = (bucket.cacheSavingsUsd?.isFinite ?? false) ? max(0, bucket.cacheSavingsUsd ?? 0) : 0
            let unpriced = max(0, bucket.unpricedRecords ?? 0)

            var entry = byProvider[driver] ?? (0, 0, 0, 0, 0, 0, [:])
            entry.tokens = saturatingAdd(entry.tokens, tokens)
            entry.output = saturatingAdd(entry.output, output)
            entry.cost += cost
            entry.savings += savings
            entry.buckets = saturatingAdd(entry.buckets, 1)
            entry.unpriced = saturatingAdd(entry.unpriced, unpriced)

            let prevDay = entry.perDay[bucket.day] ?? (0, 0, 0)
            entry.perDay[bucket.day] = (
                saturatingAdd(prevDay.0, tokens),
                saturatingAdd(prevDay.1, output),
                prevDay.2 + cost
            )
            byProvider[driver] = entry

            let prevAgg = dailyAggregate[bucket.day] ?? (0, 0, 0)
            dailyAggregate[bucket.day] = (
                saturatingAdd(prevAgg.0, tokens),
                saturatingAdd(prevAgg.1, output),
                prevAgg.2 + cost
            )
        }

        let providers: [ProviderWeeklySummary] = byProvider.map { driver, entry in
            let points = allDays.map { day in
                let d = entry.perDay[day] ?? (0, 0, 0)
                return DailyActivityPoint(day: day, totalTokens: d.0, outputTokens: d.1, costUsd: d.2)
            }
            return ProviderWeeklySummary(
                driver: driver,
                totalTokens: entry.tokens,
                outputTokens: entry.output,
                costUsd: entry.cost,
                cacheSavingsUsd: entry.savings,
                modelBuckets: entry.buckets,
                unpricedRecords: entry.unpriced,
                dailyPoints: points
            )
        }
        .sorted { $0.driver.sortRank < $1.driver.sortRank }

        let dailyTotals = allDays.map { day in
            let d = dailyAggregate[day] ?? (0, 0, 0)
            return DailyActivityPoint(day: day, totalTokens: d.0, outputTokens: d.1, costUsd: d.2)
        }

        return WeeklyActivitySnapshot(
            readAt: DateParser.parseISO8601(raw.readAt) ?? fallbackNow,
            sinceDay: raw.sinceDay,
            untilDay: raw.untilDay,
            providers: providers,
            dailyTotals: dailyTotals
        )
    }

    private static func buildDayRange(since: String, until: String) -> [String] {
        guard let start = QuotaFormatter.parseUTCDay(since),
              let end = QuotaFormatter.parseUTCDay(until),
              start <= end else {
            return []
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var days: [String] = []
        var cursor = start
        while cursor <= end && days.count < 31 {
            days.append(QuotaFormatter.utcDayString(for: cursor))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return days
    }
}

// MARK: - Antigravity CLI (`agy usage --json`) Opt-In Parser

public enum AgyUsageParser {
    // Official `agy usage --json` envelope:
    // { "status": "ok", "command": { "data": { "email": ..., "groups": [{ "id": ..., "label": ..., "buckets": [{ "id": ..., "kind": ..., "remaining_fraction": ..., "reset_time": ..., "window_duration_mins": ... }] }] } } }
    private struct OfficialEnvelope: Decodable {
        let status: String?
        let command: OfficialCommand?
    }

    private struct OfficialCommand: Decodable {
        let data: OfficialData?
    }

    private struct OfficialData: Decodable {
        let email: String?
        let plan: String?
        let groups: [OfficialGroup]?
    }

    private struct OfficialGroup: Decodable {
        let id: String?
        let label: String?
        let name: String?
        let buckets: [OfficialBucket]?
    }

    private struct OfficialBucket: Decodable {
        let id: String?
        let label: String?
        let name: String?
        let kind: String?
        let usedPercent: Double?
        let remainingPercent: Double?
        let remainingFraction: Double?
        let resetsAt: String?
        let resetTime: String?
        let windowDurationMins: Int?

        enum CodingKeys: String, CodingKey {
            case id, label, name, kind
            case usedPercent = "used_percent"
            case remainingPercent = "remaining_percent"
            case remainingFraction = "remaining_fraction"
            case resetsAt = "resets_at"
            case resetTime = "reset_time"
            case windowDurationMins = "window_duration_mins"
        }
    }

    private struct FlatWindow: Decodable {
        let id: String?
        let name: String?
        let label: String?
        let kind: String?
        let usedPercent: Double?
        let remainingPercent: Double?
        let remainingFraction: Double?
        let resetsAt: String?
        let resetTime: String?
        let windowDurationMins: Int?
    }

    private struct FlatResponse: Decodable {
        let email: String?
        let plan: String?
        let windows: [FlatWindow]?
        let buckets: [FlatWindow]?
        let quotas: [FlatWindow]?
    }

    public static func parse(data: Data, now: Date = Date()) -> AccountUsage? {
        guard !data.isEmpty else { return nil }

        // 1. Official `agy usage --json` command envelope
        if let env = try? JSONDecoder().decode(OfficialEnvelope.self, from: data),
           let groups = env.command?.data?.groups {
            if let status = env.status?.lowercased(), status != "ok" && status != "success" {
                return nil
            }
            var windows: [UsageWindow] = []
            for (gIdx, group) in groups.enumerated() {
                let groupTitle = group.label ?? group.name
                for (bIdx, bucket) in (group.buckets ?? []).enumerated() {
                    guard let used = resolveUsedPercent(
                        usedPercent: bucket.usedPercent,
                        remainingPercent: bucket.remainingPercent,
                        remainingFraction: bucket.remainingFraction
                    ) else {
                        continue
                    }
                    let baseLabel = bucket.label ?? bucket.name ?? bucket.kind ?? "Cota \(bIdx + 1)"
                    let fullLabel: String
                    if let g = groupTitle, !g.isEmpty,
                       !baseLabel.localizedCaseInsensitiveContains(g) {
                        fullLabel = "\(g) · \(baseLabel)"
                    } else {
                        fullLabel = baseLabel
                    }
                    let id = bucket.id ?? "\(group.id ?? "g\(gIdx)")-\(bIdx)"
                    let kindRaw = bucket.kind ?? (fullLabel.lowercased().contains("week") ? "weekly" : "session")
                    let rawReset = bucket.resetsAt ?? bucket.resetTime
                    let parsedReset = DateParser.parseISO8601(rawReset)
                    windows.append(UsageWindow(
                        id: id,
                        kind: WindowKind(raw: kindRaw),
                        rawLabel: fullLabel,
                        usedPercent: used,
                        resetsAt: parsedReset,
                        hasMalformedResetTimestamp: rawReset != nil && !(rawReset?.isEmpty ?? true) && parsedReset == nil,
                        windowDurationMins: bucket.windowDurationMins
                    ))
                }
            }
            guard !windows.isEmpty else { return nil }
            return AccountUsage(
                id: "agy-cli:antigravity",
                driver: .antigravity,
                displayName: "Antigravity",
                email: env.command?.data?.email,
                plan: env.command?.data?.plan ?? "Google account",
                checkedAt: now,
                windows: windows
            )
        }

        // 2. Flat fallback shape
        guard let flat = try? JSONDecoder().decode(FlatResponse.self, from: data) else {
            return nil
        }
        let items = flat.windows ?? flat.buckets ?? flat.quotas ?? []
        let windows: [UsageWindow] = items.enumerated().compactMap { idx, item in
            guard let used = resolveUsedPercent(
                usedPercent: item.usedPercent,
                remainingPercent: item.remainingPercent,
                remainingFraction: item.remainingFraction
            ) else {
                return nil
            }
            let label = item.label ?? item.name ?? item.id ?? "Cota \(idx + 1)"
            let id = item.id ?? "agy-\(idx)"
            let kindRaw = item.kind ?? (label.lowercased().contains("week") ? "weekly" : "session")
            let rawReset = item.resetsAt ?? item.resetTime
            let parsedReset = DateParser.parseISO8601(rawReset)
            return UsageWindow(
                id: id,
                kind: WindowKind(raw: kindRaw),
                rawLabel: label,
                usedPercent: used,
                resetsAt: parsedReset,
                hasMalformedResetTimestamp: rawReset != nil && !(rawReset?.isEmpty ?? true) && parsedReset == nil,
                windowDurationMins: item.windowDurationMins
            )
        }
        guard !windows.isEmpty else { return nil }

        return AccountUsage(
            id: "agy-cli:antigravity",
            driver: .antigravity,
            displayName: "Antigravity",
            email: flat.email,
            plan: flat.plan ?? "Google account",
            checkedAt: now,
            windows: windows
        )
    }

    private static func resolveUsedPercent(
        usedPercent: Double?,
        remainingPercent: Double?,
        remainingFraction: Double?
    ) -> Double? {
        if let u = usedPercent, u.isFinite {
            return min(max(u, 0), 100)
        }
        if let r = remainingPercent, r.isFinite {
            return min(max(100.0 - r, 0), 100)
        }
        if let f = remainingFraction, f.isFinite {
            return min(max((1.0 - f) * 100.0, 0), 100)
        }
        return nil
    }
}
