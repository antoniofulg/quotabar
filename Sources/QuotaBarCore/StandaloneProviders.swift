import Foundation

/// Reads ToS-safe passive local rate-limit snapshots without T3 Code:
/// 1. Claude Code passive statusline snapshots (`~/.config/quotabar/claude/*.json`)
/// 2. Codex CLI local rollout JSONL `token_count.rate_limits` events (`~/.codex/sessions/.../*.jsonl`)
public enum StandaloneLocalReader {
    private static let maxTailBytes = 512 * 1024 // 512 KiB per JSONL file
    private static let maxCodexFilesToInspect = 12
    private static let maxClaudeSnapshotBytes = 64 * 1024

    public static func defaultClaudeSnapshotsDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/quotabar/claude", isDirectory: true)
    }

    public static func defaultCodexSessionsDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/sessions", isDirectory: true)
    }

    // MARK: - Claude Passive Statusline Snapshots

    private struct RawClaudeSnapshot: Decodable {
        let accountId: String?
        let displayName: String?
        let email: String?
        let plan: String?
        let updatedAt: String?
        let rateLimits: RawClaudeRateLimits?

        enum CodingKeys: String, CodingKey {
            case accountId = "account_id"
            case displayName = "display_name"
            case email
            case plan
            case updatedAt = "updated_at"
            case rateLimits = "rate_limits"
        }
    }

    private struct RawClaudeRateLimits: Decodable {
        let fiveHour: RawClaudeWindow?
        let sevenDay: RawClaudeWindow?
        let sevenDaySonnet: RawClaudeWindow?
        let sevenDayOpus: RawClaudeWindow?
        let sevenDayFable: RawClaudeWindow?

        enum CodingKeys: String, CodingKey {
            case fiveHour = "five_hour"
            case sevenDay = "seven_day"
            case sevenDaySonnet = "seven_day_sonnet"
            case sevenDayOpus = "seven_day_opus"
            case sevenDayFable = "seven_day_fable"
        }
    }

    private struct RawClaudeWindow: Decodable {
        let usedPercentage: Double?
        let resetsAt: FlexibleEpochOrISO?

        enum CodingKeys: String, CodingKey {
            case usedPercentage = "used_percentage"
            case resetsAt = "resets_at"
        }
    }

    private enum FlexibleEpochOrISO: Decodable {
        case date(Date)
        case invalid

        init(from decoder: Decoder) {
            let container = try? decoder.singleValueContainer()
            if let num = try? container?.decode(Double.self), num.isFinite, num > 0 {
                // Distinguish seconds vs milliseconds epoch safely
                let seconds = num > 10_000_000_000 ? num / 1000.0 : num
                self = .date(Date(timeIntervalSince1970: seconds))
                return
            }
            if let str = try? container?.decode(String.self) {
                if let parsed = DateParser.parseISO8601(str) {
                    self = .date(parsed)
                    return
                }
                if let num = Double(str), num.isFinite, num > 0 {
                    let seconds = num > 10_000_000_000 ? num / 1000.0 : num
                    self = .date(Date(timeIntervalSince1970: seconds))
                    return
                }
            }
            self = .invalid
        }

        var resolvedDate: Date? {
            if case .date(let d) = self { return d }
            return nil
        }

        var isMalformed: Bool {
            if case .invalid = self { return true }
            return false
        }
    }

    public static func parseClaudeSnapshot(data: Data, fallbackName: String, fallbackDate: Date) -> AccountUsage? {
        guard !data.isEmpty, data.count <= maxClaudeSnapshotBytes else { return nil }
        guard let raw = try? JSONDecoder().decode(RawClaudeSnapshot.self, from: data),
              let limits = raw.rateLimits else {
            return nil
        }

        var windows: [UsageWindow] = []
        func appendWindow(id: String, kind: WindowKind, label: String, mins: Int, rawWin: RawClaudeWindow?) {
            guard let rawWin, let used = rawWin.usedPercentage, used.isFinite else { return }
            windows.append(UsageWindow(
                id: id,
                kind: kind,
                rawLabel: label,
                usedPercent: used,
                resetsAt: rawWin.resetsAt?.resolvedDate,
                hasMalformedResetTimestamp: rawWin.resetsAt?.isMalformed ?? false,
                windowDurationMins: mins
            ))
        }

        appendWindow(id: "five_hour", kind: .session, label: "Session", mins: 300, rawWin: limits.fiveHour)
        appendWindow(id: "seven_day", kind: .weekly, label: "Weekly", mins: 10080, rawWin: limits.sevenDay)
        appendWindow(id: "seven_day_sonnet", kind: .weekly, label: "Sonnet", mins: 10080, rawWin: limits.sevenDaySonnet)
        appendWindow(id: "seven_day_opus", kind: .weekly, label: "Opus", mins: 10080, rawWin: limits.sevenDayOpus)
        appendWindow(id: "seven_day_fable", kind: .weekly, label: "Fable", mins: 10080, rawWin: limits.sevenDayFable)

        guard !windows.isEmpty else { return nil }

        let accountId = raw.accountId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = raw.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let checkedAt = DateParser.parseISO8601(raw.updatedAt) ?? fallbackDate

        return AccountUsage(
            id: "standalone:claude:\(accountId?.isEmpty == false ? accountId! : fallbackName)",
            driver: .claudeAgent,
            displayName: (displayName?.isEmpty == false ? displayName! : fallbackName),
            email: raw.email,
            plan: raw.plan ?? "Claude Code",
            checkedAt: checkedAt,
            windows: windows
        )
    }

    public static func readClaudeSnapshots(
        directory: URL = defaultClaudeSnapshotsDirectory()
    ) -> [AccountUsage] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [AccountUsage] = []
        for url in entries where url.pathExtension.lowercased() == "json" {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            if let size = values?.fileSize, size > maxClaudeSnapshotBytes { continue }
            guard let data = try? Data(contentsOf: url) else { continue }
            let base = url.deletingPathExtension().lastPathComponent
            let fallbackName = base.isEmpty ? "Claude" : base
            let mtime = values?.contentModificationDate ?? Date()
            if let account = parseClaudeSnapshot(data: data, fallbackName: fallbackName, fallbackDate: mtime) {
                results.append(account)
            }
        }
        return results
    }

    // MARK: - Codex Local Session JSONL Passive Reader

    private struct RawCodexEventLine: Decodable {
        let type: String?
        let timestamp: String?
        let payload: RawCodexPayload?
    }

    private struct RawCodexPayload: Decodable {
        let type: String?
        let rateLimits: RawCodexRateLimits?

        enum CodingKeys: String, CodingKey {
            case type
            case rateLimits = "rate_limits"
        }
    }

    private struct RawCodexRateLimits: Decodable {
        let limitId: String?
        let planType: String?
        let primary: RawCodexWindow?
        let secondary: RawCodexWindow?

        enum CodingKeys: String, CodingKey {
            case limitId = "limit_id"
            case planType = "plan_type"
            case primary
            case secondary
        }
    }

    private struct RawCodexWindow: Decodable {
        let usedPercent: Double?
        let windowMinutes: Int?
        let resetsAt: FlexibleEpochOrISO?

        enum CodingKeys: String, CodingKey {
            case usedPercent = "used_percent"
            case windowMinutes = "window_minutes"
            case resetsAt = "resets_at"
        }
    }

    public static func parseCodexRateLimitsFromJSONL(data: Data, fallbackDate: Date = Date()) -> AccountUsage? {
        guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return nil }
        let lines = text.split(whereSeparator: \.isNewline)

        // Scan backwards for the newest token_count event carrying non-null rate_limits.
        for rawLine in lines.reversed() {
            guard rawLine.contains("rate_limits") else { continue }
            guard let lineData = rawLine.data(using: .utf8),
                  let event = try? JSONDecoder().decode(RawCodexEventLine.self, from: lineData),
                  let limits = event.payload?.rateLimits else {
                continue
            }

            var windows: [UsageWindow] = []
            if let primary = limits.primary, let used = primary.usedPercent, used.isFinite {
                let mins = primary.windowMinutes ?? 10080
                let isSession = mins <= 600
                windows.append(UsageWindow(
                    id: isSession ? "five_hour" : "primary",
                    kind: isSession ? .session : .weekly,
                    rawLabel: isSession ? "Session" : "Weekly",
                    usedPercent: used,
                    resetsAt: primary.resetsAt?.resolvedDate,
                    hasMalformedResetTimestamp: primary.resetsAt?.isMalformed ?? false,
                    windowDurationMins: mins
                ))
            }
            if let secondary = limits.secondary, let used = secondary.usedPercent, used.isFinite {
                let mins = secondary.windowMinutes ?? 10080
                let isSession = mins <= 600
                windows.append(UsageWindow(
                    id: isSession ? "secondary_session" : "secondary_weekly",
                    kind: isSession ? .session : .weekly,
                    rawLabel: isSession ? "Session" : "Weekly",
                    usedPercent: used,
                    resetsAt: secondary.resetsAt?.resolvedDate,
                    hasMalformedResetTimestamp: secondary.resetsAt?.isMalformed ?? false,
                    windowDurationMins: mins
                ))
            }

            guard !windows.isEmpty else { continue }
            let checkedAt = DateParser.parseISO8601(event.timestamp) ?? fallbackDate
            let plan = formatCodexPlan(limits.planType)
            return AccountUsage(
                id: "standalone:codex",
                driver: .codex,
                displayName: "Codex",
                email: nil,
                plan: plan,
                checkedAt: checkedAt,
                windows: windows
            )
        }
        return nil
    }

    public static func readLatestCodexAccount(
        sessionsDirectory: URL = defaultCodexSessionsDirectory()
    ) -> AccountUsage? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: sessionsDirectory.path) else { return nil }

        guard let enumerator = fm.enumerator(
            at: sessionsDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var candidates: [(url: URL, mtime: Date)] = []
        for case let url as URL in enumerator {
            guard url.pathExtension.lowercased() == "jsonl" else { continue }
            let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard vals?.isRegularFile == true else { continue }
            candidates.append((url, vals?.contentModificationDate ?? .distantPast))
        }

        candidates.sort { $0.mtime > $1.mtime }

        for item in candidates.prefix(maxCodexFilesToInspect) {
            guard let tail = readTailBytes(of: item.url, maxBytes: maxTailBytes) else { continue }
            if let account = parseCodexRateLimitsFromJSONL(data: tail, fallbackDate: item.mtime) {
                return account
            }
        }
        return nil
    }

    private static func readTailBytes(of url: URL, maxBytes: Int) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let endOffset = try? handle.seekToEnd() else { return nil }
        let startOffset = endOffset > UInt64(maxBytes) ? endOffset - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: startOffset)
        return try? handle.readToEnd()
    }

    private static func formatCodexPlan(_ planType: String?) -> String? {
        guard let planType, !planType.isEmpty else { return "Codex CLI" }
        switch planType.lowercased() {
        case "pro": return "ChatGPT Pro"
        case "plus": return "ChatGPT Plus"
        case "team": return "ChatGPT Team"
        case "enterprise": return "ChatGPT Enterprise"
        default: return planType.prefix(1).uppercased() + planType.dropFirst()
        }
    }
}
