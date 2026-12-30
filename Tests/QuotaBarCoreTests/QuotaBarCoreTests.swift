import Foundation
import Testing
@testable import QuotaBarCore

@Suite("QuotaBarCore Parsing, Logic & Subprocess Resilience")
struct QuotaBarCoreTests {
    private let sampleLimitsJSON = """
    {
      "readAt": "2026-12-30T07:15:16.935Z",
      "cached": true,
      "accounts": [
        {
          "id": "env:codex",
          "driver": "codex",
          "displayName": "Codex",
          "email": "personal@example.com",
          "plan": "ChatGPT Pro 200 Subscription",
          "sourceLabel": null,
          "limits": {
            "checkedAt": "2026-12-30T07:12:18.539Z",
            "windows": [
              {
                "id": "primary",
                "kind": "weekly",
                "label": "Weekly",
                "usedPercent": 0,
                "resetsAt": "2027-01-06T03:00:29.000Z",
                "windowDurationMins": 10080,
                "remainingPercent": 100
              }
            ],
            "resetCredits": {
              "availableCount": 2,
              "nextExpiresAt": "2027-01-20T00:00:00.000Z"
            }
          }
        },
        {
          "id": "env:claudeAgent",
          "driver": "claudeAgent",
          "displayName": "Claude 1",
          "email": "personal@example.com",
          "plan": "Claude Ultra Subscription",
          "sourceLabel": null,
          "limits": {
            "checkedAt": "2026-12-30T07:12:19.257Z",
            "windows": [
              {
                "id": "seven_day",
                "kind": "weekly",
                "label": "Weekly",
                "usedPercent": 100,
                "resetsAt": "2026-12-31T01:00:00.000Z",
                "windowDurationMins": 10080,
                "remainingPercent": 0
              },
              {
                "id": "seven_day_fable",
                "kind": "weekly",
                "label": "Fable",
                "usedPercent": 2,
                "resetsAt": "2026-12-31T01:00:00.000Z",
                "windowDurationMins": 10080,
                "remainingPercent": 98
              }
            ]
          }
        },
        {
          "id": "env:claudeAgent_2",
          "driver": "claudeAgent",
          "displayName": "Claude 2",
          "email": "work@example.com",
          "plan": "Claude Ultra Subscription",
          "sourceLabel": null,
          "limits": {
            "checkedAt": "2026-12-30T07:12:19.296Z",
            "windows": [
              {
                "id": "seven_day",
                "kind": "weekly",
                "label": "Weekly",
                "usedPercent": 46,
                "resetsAt": "2027-01-04T12:00:00.000Z",
                "windowDurationMins": 10080,
                "remainingPercent": 54
              }
            ]
          }
        },
        {
          "id": "env:antigravity",
          "driver": "antigravity",
          "displayName": "Antigravity",
          "email": "personal@example.com",
          "plan": "Google account",
          "sourceLabel": null,
          "limits": {
            "checkedAt": "2026-12-30T07:12:18.791Z",
            "windows": [
              {
                "id": "gemini-5h",
                "kind": "session",
                "label": "Session",
                "usedPercent": 6.62,
                "resetsAt": "2026-12-30T11:17:36.000Z",
                "windowDurationMins": 300,
                "remainingPercent": 93
              },
              {
                "id": "gemini-weekly",
                "kind": "weekly",
                "label": "Weekly",
                "usedPercent": 17.28,
                "resetsAt": "2027-01-04T01:12:53.000Z",
                "windowDurationMins": 10080,
                "remainingPercent": 83
              },
              {
                "id": "3p-5h",
                "kind": "session",
                "label": "Claude and GPT session",
                "usedPercent": 0,
                "windowDurationMins": 300,
                "remainingPercent": 100
              },
              {
                "id": "3p-weekly",
                "kind": "weekly",
                "label": "Claude and GPT weekly",
                "usedPercent": 50.91,
                "resetsAt": "2027-01-03T22:34:17.000Z",
                "windowDurationMins": 10080,
                "remainingPercent": 49
              }
            ]
          }
        }
      ],
      "quotaSources": [],
      "notices": []
    }
    """

    @Test("Parses T3 usage limits payload, reset credits expiry, and disambiguation badges")
    func parsesT3Limits() throws {
        let data = Data(sampleLimitsJSON.utf8)
        let snapshot = try T3LimitsParser.parse(data: data)

        #expect(snapshot.cached == true)
        #expect(snapshot.source == .t3CLI)
        #expect(snapshot.accounts.count == 4)

        let sorted = snapshot.sortedAccounts
        #expect(sorted.map(\.displayName) == ["Claude 1", "Claude 2", "Codex", "Antigravity"])

        let badges = snapshot.disambiguationBadges()
        #expect(badges[sorted[0].id] == "1")
        #expect(badges[sorted[1].id] == "2")
        #expect(badges[sorted[2].id] == nil)

        let claude1 = sorted[0]
        #expect(claude1.shortPlan == "Ultra")
        #expect(claude1.headlineSeverity == .exhausted)
        #expect(claude1.resetCreditsAvailable == nil)

        let codex = sorted[2]
        #expect(codex.shortPlan == "Pro 200")
        #expect(codex.resetCreditsAvailable == 2)
        #expect(codex.resetCredits?.nextExpiresAt != nil)
        #expect(codex.headlineSeverity == .healthy)

        let agy = sorted[3]
        #expect(agy.windows.count == 4)
        #expect(agy.windows[2].resetsAt == nil)
        #expect(agy.primaryWindow?.id == "gemini-weekly")
    }

    @Test("Rejects malformed empty object and ignores negative reset credits")
    func rejectsMalformedLimits() throws {
        #expect(throws: UsageParseError.self) {
            _ = try T3LimitsParser.parse(data: Data("{}".utf8))
        }

        let negativeCreditsJSON = """
        {
          "readAt": "2026-12-30T07:15:16Z",
          "accounts": [
            {
              "id": "a1",
              "driver": "codex",
              "displayName": "Codex",
              "limits": {
                "windows": [],
                "resetCredits": { "availableCount": -3 }
              }
            }
          ]
        }
        """
        let snap = try T3LimitsParser.parse(data: Data(negativeCreditsJSON.utf8))
        #expect(snap.accounts.count == 1)
        #expect(snap.accounts[0].resetCredits == nil)
        #expect(snap.accounts[0].headlineSeverity == .unknown)
    }

    @Test("Calculates rolling window elapsed percentage, pace status, and expired windows")
    func calculatesPaceAndExpiry() throws {
        let resetsAt = try #require(DateParser.parseISO8601("2027-01-04T12:00:00.000Z"))
        let now = try #require(DateParser.parseISO8601("2026-12-30T06:00:00.000Z"))

        let overPaceWindow = UsageWindow(
            id: "seven_day",
            kind: .weekly,
            rawLabel: "Weekly",
            usedPercent: 46,
            resetsAt: resetsAt,
            windowDurationMins: 10080
        )

        let elapsed = try #require(overPaceWindow.elapsedWindowPercent(at: now))
        #expect(abs(elapsed - 25.0) < 0.01)

        if case .overPace(let delta) = overPaceWindow.paceStatus(at: now) {
            #expect(abs(delta - 21.0) < 0.01)
        } else {
            Issue.record("Expected overPace status")
        }

        // Past reset time should mark expired and clear past wall-clock schedule
        let afterReset = resetsAt.addingTimeInterval(60)
        #expect(overPaceWindow.isExpired(at: afterReset) == true)
        #expect(overPaceWindow.paceStatus(at: afterReset) == .expired)
        #expect(QuotaFormatter.resetSchedule(for: resetsAt, now: afterReset) == nil)
        #expect(QuotaFormatter.countdown(until: resetsAt, now: afterReset, language: .portuguese) == "Reiniciando…")
        #expect(QuotaFormatter.countdown(until: resetsAt, now: afterReset, language: .english) == "Resetting…")
        #expect(QuotaFormatter.countdown(until: resetsAt, now: afterReset, language: .spanish) == "Reiniciando…")
    }

    @Test("Derives precise severity and handles configurable warning thresholds (5/10/15/20)")
    func evaluatesWarningThresholdsAndPrecision() {
        // Fractional precision: 79.6% used => 20.4% remaining => healthy at 20% threshold
        let win = UsageWindow(
            id: "w1",
            kind: .weekly,
            rawLabel: "Weekly",
            usedPercent: 79.6,
            remainingPercent: 20, // rounded value from CLI must not force premature warning
            resetsAt: nil,
            windowDurationMins: 10080
        )
        #expect(abs(win.remainingPercent - 20.4) < 0.001)
        #expect(win.severity(warningRemainingThreshold: 20) == .healthy)

        // 0.5% remaining should NOT collide with "Esgotado"
        #expect(QuotaSeverity.from(remainingPercent: 0.5, warningThreshold: 20) == .critical)
        #expect(QuotaSeverity.from(remainingPercent: 0.0, warningThreshold: 20) == .exhausted)
        #expect(QuotaSeverity.from(remainingPercent: 4, warningThreshold: 20) == .critical)
        #expect(QuotaSeverity.from(remainingPercent: 18, warningThreshold: 20) == .caution)
        #expect(QuotaSeverity.from(remainingPercent: 20, warningThreshold: 20) == .caution)
        #expect(QuotaSeverity.from(remainingPercent: 20.4, warningThreshold: 20) == .healthy)

        #expect(QuotaSeverity.from(remainingPercent: 15, warningThreshold: 15) == .caution)
        #expect(QuotaSeverity.from(remainingPercent: 15.1, warningThreshold: 15) == .healthy)

        #expect(QuotaSeverity.from(remainingPercent: 10, warningThreshold: 10) == .caution)
        #expect(QuotaSeverity.from(remainingPercent: 10.1, warningThreshold: 10) == .healthy)

        #expect(QuotaSeverity.from(remainingPercent: 5, warningThreshold: 5) == .caution)
        #expect(QuotaSeverity.from(remainingPercent: 5.1, warningThreshold: 5) == .healthy)
    }

    @Test("Formats countdowns, percentages, tokens, and USD safely in PT, EN, and ES")
    func formatsValues() throws {
        let now = try #require(DateParser.parseISO8601("2026-12-30T07:15:00Z"))

        #expect(QuotaFormatter.countdown(until: nil, now: now, language: .portuguese) == "Pronto")
        #expect(QuotaFormatter.countdown(until: nil, now: now, language: .english) == "Ready")
        #expect(QuotaFormatter.countdown(until: nil, now: now, language: .spanish) == "Listo")
        #expect(QuotaFormatter.countdown(until: nil, now: now, hasMalformedTimestamp: true, language: .portuguese) == "Reset indisponível")
        #expect(QuotaFormatter.countdown(until: nil, now: now, hasMalformedTimestamp: true, language: .english) == "Reset unavailable")
        #expect(QuotaFormatter.countdown(until: nil, now: now, hasMalformedTimestamp: true, language: .spanish) == "Reinicio no disponible")
        #expect(QuotaFormatter.countdown(until: now.addingTimeInterval(-5), now: now, language: .portuguese) == "Reiniciando…")
        #expect(QuotaFormatter.countdown(until: now.addingTimeInterval(-5), now: now, language: .english) == "Resetting…")
        #expect(QuotaFormatter.countdown(until: now.addingTimeInterval(35), now: now, language: .portuguese) == "< 1m")
        #expect(QuotaFormatter.countdown(until: now.addingTimeInterval(42 * 60), now: now, language: .portuguese) == "42m")
        #expect(QuotaFormatter.countdown(until: now.addingTimeInterval((17 * 60 + 45) * 60), now: now, language: .portuguese) == "17h 45m")
        #expect(QuotaFormatter.countdown(until: now.addingTimeInterval((4 * 24 + 12) * 3600), now: now, language: .portuguese) == "4d 12h")

        #expect(QuotaFormatter.percent(0) == "0%")
        #expect(QuotaFormatter.percent(0.3) == "<1%")
        #expect(QuotaFormatter.percent(6.62) == "7%")
        #expect(QuotaFormatter.percent(100) == "100%")
        #expect(QuotaFormatter.percent(.nan) == "—")

        #expect(QuotaFormatter.compactTokens(850, language: .portuguese) == "850")
        #expect(QuotaFormatter.compactTokens(48_200, language: .portuguese) == "48k")
        #expect(QuotaFormatter.compactTokens(12_400_000, language: .portuguese) == "12,4M")
        #expect(QuotaFormatter.compactTokens(12_400_000, language: .english) == "12.4M")
        #expect(QuotaFormatter.compactTokens(533_100_000, language: .portuguese) == "533M")
        #expect(QuotaFormatter.compactTokens(Int.min, language: .portuguese).isEmpty == false)

        #expect(QuotaFormatter.usd(3.51, language: .portuguese) == "US$ 3,51")
        #expect(QuotaFormatter.usd(3.51, language: .english) == "$3.51")
        #expect(QuotaFormatter.usd(317.2, language: .portuguese) == "US$ 317")
        #expect(QuotaFormatter.usd(10_622.4, language: .portuguese) == "US$ 10.622")
        #expect(QuotaFormatter.usd(10_622.4, language: .english) == "$10,622")
        #expect(QuotaFormatter.usd(.infinity, language: .portuguese) == "US$ —")
    }

    @Test("Resolves macOS system language across PT, EN, ES with English fallback")
    func resolvesSystemLanguage() {
        #expect(AppLanguage.resolve(preferredLanguages: ["pt-BR", "en-US"]) == .portuguese)
        #expect(AppLanguage.resolve(preferredLanguages: ["pt-PT"]) == .portuguese)
        #expect(AppLanguage.resolve(preferredLanguages: ["en-US", "pt-BR"]) == .english)
        #expect(AppLanguage.resolve(preferredLanguages: ["en-GB"]) == .english)
        #expect(AppLanguage.resolve(preferredLanguages: ["es-419", "en-US"]) == .spanish)
        #expect(AppLanguage.resolve(preferredLanguages: ["es-ES"]) == .spanish)
        #expect(AppLanguage.resolve(preferredLanguages: ["fr-FR", "de-DE"]) == .english)
        #expect(AppLanguage.resolve(preferredLanguages: ["fr-FR", "es-MX"]) == .spanish)

        #expect(L10n.tabLimits(.portuguese) == "Limites")
        #expect(L10n.tabLimits(.english) == "Limits")
        #expect(L10n.tabLimits(.spanish) == "Límites")
        #expect(QuotaSeverity.caution.badgeLabel(in: .portuguese) == "Atenção")
        #expect(QuotaSeverity.caution.badgeLabel(in: .english) == "Warning")
        #expect(QuotaSeverity.caution.badgeLabel(in: .spanish) == "Aviso")
    }

    @Test("Aggregates 7-day token activity strictly within requested UTC range")
    func parsesWeeklyTokens() throws {
        let json = """
        {
          "readAt": "2026-12-30T07:14:30.438Z",
          "sinceDay": "2026-12-28",
          "untilDay": "2026-12-30",
          "buckets": [
            {
              "day": "2026-12-20",
              "provider": "claude",
              "totals": { "uncachedInputTokens": 999999 },
              "costUsd": 500.0
            },
            {
              "day": "2026-12-28",
              "provider": "claude",
              "totals": { "uncachedInputTokens": 1000, "cachedInputTokens": 9000, "cacheCreationTokens": 500, "outputTokens": 500 },
              "costUsd": 12.5,
              "cacheSavingsUsd": 40.0
            },
            {
              "day": "2026-12-30",
              "provider": "antigravity",
              "totals": { "uncachedInputTokens": 2000, "cachedInputTokens": 8000, "cacheCreationTokens": 0, "outputTokens": 1000 },
              "costUsd": 5.25,
              "cacheSavingsUsd": 10.0
            }
          ]
        }
        """

        let snapshot = try T3TokensParser.parse(data: Data(json.utf8))
        #expect(snapshot.dailyTotals.count == 3)
        #expect(snapshot.dailyTotals[1].day == "2026-12-29")
        #expect(snapshot.dailyTotals[1].totalTokens == 0)
        // Out-of-range 2026-12-20 bucket must NOT inflate totals
        #expect(snapshot.totalTokens == 22_000)
        #expect(abs(snapshot.totalCostUsd - 17.75) < 0.001)
        #expect(abs(snapshot.totalCacheSavingsUsd - 50.0) < 0.001)
    }

    @Test("Parses official `agy usage --json` command envelope and rejects empty quota entries")
    func parsesOfficialAgyEnvelope() {
        let envelopeJSON = """
        {
          "status": "ok",
          "command": {
            "data": {
              "email": "dev@example.com",
              "groups": [
                {
                  "id": "gemini",
                  "label": "Gemini",
                  "buckets": [
                    {
                      "id": "gemini-5h",
                      "kind": "session",
                      "label": "Session",
                      "remaining_fraction": 0.85,
                      "reset_time": "2026-12-30T12:00:00Z",
                      "window_duration_mins": 300
                    },
                    {
                      "id": "gemini-weekly",
                      "kind": "weekly",
                      "label": "Weekly",
                      "remaining_fraction": 0.72,
                      "reset_time": "2027-01-04T01:00:00Z",
                      "window_duration_mins": 10080
                    }
                  ]
                }
              ]
            }
          }
        }
        """
        let account = AgyUsageParser.parse(data: Data(envelopeJSON.utf8))
        #expect(account != nil)
        #expect(account?.driver == .antigravity)
        #expect(account?.windows.count == 2)
        #expect(abs((account?.windows[0].usedPercent ?? 0) - 15.0) < 0.01)
        #expect(abs((account?.windows[1].remainingPercent ?? 0) - 72.0) < 0.01)

        // Missing percentage/fraction fields must NOT fabricate 100% remaining
        let emptyQuotaJSON = """
        { "windows": [{ "id": "broken", "label": "Broken" }] }
        """
        #expect(AgyUsageParser.parse(data: Data(emptyQuotaJSON.utf8)) == nil)
    }

    @Test("SubprocessRunner drains 256 KiB stderr concurrently without deadlock")
    func subprocessConcurrentStderrNoDeadlock() async throws {
        let runner = SubprocessRunner(limits: .init(timeoutSeconds: 5.0))
        let script = "python3 -c 'import sys; sys.stderr.write(\"x\" * 262144); sys.stderr.flush(); sys.stdout.write(\"{\\\"ok\\\":true}\")'"
        let output = try await runner.run(executable: "/bin/sh", arguments: ["-c", script])
        #expect(output.exitCode == 0)
        #expect(String(data: output.stdout, encoding: .utf8) == "{\"ok\":true}")
        // Stderr retained bytes must be capped at 64 KiB
        #expect(output.stderr.count <= 64 * 1024)
    }

    @Test("SubprocessRunner rejects stdout exceeding byte cap cleanly")
    func subprocessRejectsOversizedStdout() async {
        let runner = SubprocessRunner(limits: .init(maxStdoutBytes: 32 * 1024, timeoutSeconds: 5.0))
        let script = "python3 -c 'import sys; sys.stdout.write(\"a\" * 131072)'"
        do {
            _ = try await runner.run(executable: "/bin/sh", arguments: ["-c", script])
            Issue.record("Expected outputTooLarge error")
        } catch let error as UsageFetchError {
            if case .outputTooLarge = error {
                // expected
            } else {
                Issue.record("Unexpected UsageFetchError: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("SubprocessRunner escalates SIGTERM -> SIGKILL on stubborn timeout and supports Task cancellation")
    func subprocessTimeoutAndCancellation() async {
        let fastTimeout = SubprocessRunner(limits: .init(timeoutSeconds: 0.4, killGraceSeconds: 0.3))
        let stubbornScript = "trap '' TERM; sleep 30"
        do {
            _ = try await fastTimeout.run(executable: "/bin/sh", arguments: ["-c", stubbornScript])
            Issue.record("Expected timedOut error")
        } catch let error as UsageFetchError {
            if case .timedOut = error {
                // expected
            } else {
                Issue.record("Unexpected UsageFetchError: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        // Cooperative Task cancellation
        let cancelRunner = SubprocessRunner(limits: .init(timeoutSeconds: 10.0, killGraceSeconds: 0.2))
        let task = Task {
            try await cancelRunner.run(executable: "/bin/sleep", arguments: ["30"])
        }
        try? await Task.sleep(for: .milliseconds(150))
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Expected CancellationError")
        } catch is CancellationError {
            // expected
        } catch {
            Issue.record("Unexpected error on cancel: \(error)")
        }
    }

    @Test("Standalone reader parses Claude passive statusline snapshot (epoch & ISO)")
    func parsesStandaloneClaudeSnapshot() {
        let json = """
        {
          "account_id": "claude-2",
          "display_name": "Claude 2",
          "updated_at": "2026-12-30T15:00:00Z",
          "rate_limits": {
            "five_hour": { "used_percentage": 18.5, "resets_at": 1798650000 },
            "seven_day": { "used_percentage": 52.0, "resets_at": "2027-01-04T12:00:00Z" }
          }
        }
        """
        let account = StandaloneLocalReader.parseClaudeSnapshot(
            data: Data(json.utf8),
            fallbackName: "Claude",
            fallbackDate: Date()
        )
        #expect(account != nil)
        #expect(account?.driver == .claudeAgent)
        #expect(account?.displayName == "Claude 2")
        #expect(account?.windows.count == 2)
        #expect(account?.windows[0].kind == .session)
        #expect(abs((account?.windows[0].usedPercent ?? 0) - 18.5) < 0.01)
        #expect(account?.windows[0].resetsAt != nil)
        #expect(account?.windows[1].kind == .weekly)
        #expect(abs((account?.windows[1].remainingPercent ?? 0) - 48.0) < 0.01)

        // Missing rate_limits must return nil instead of fabricating 100%
        #expect(StandaloneLocalReader.parseClaudeSnapshot(data: Data("{}".utf8), fallbackName: "Claude", fallbackDate: Date()) == nil)
    }

    @Test("Standalone reader extracts latest Codex rate_limits from rollout JSONL")
    func parsesStandaloneCodexJSONL() {
        let jsonl = """
        {"type":"session_meta","timestamp":"2026-12-29T15:00:00Z","payload":{"id":"s1"}}
        {"type":"event_msg","timestamp":"2026-12-29T15:10:00Z","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","plan_type":"pro","primary":{"used_percent":5.0,"window_minutes":10080,"resets_at":1799105575}}}}
        {"type":"event_msg","timestamp":"2026-12-29T15:28:30.395Z","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","plan_type":"pro","primary":{"used_percent":15.0,"window_minutes":10080,"resets_at":1799105575},"secondary":{"used_percent":32.0,"window_minutes":300,"resets_at":1798570000}}}}
        {"type":"response_item","timestamp":"2026-12-29T15:29:00Z","payload":{"role":"assistant"}}
        """
        let account = StandaloneLocalReader.parseCodexRateLimitsFromJSONL(data: Data(jsonl.utf8))
        #expect(account != nil)
        #expect(account?.driver == .codex)
        #expect(account?.shortPlan == "Pro")
        #expect(account?.windows.count == 2)
        // Must pick the LATEST event (15.0%), not the earlier 5.0%
        #expect(abs((account?.windows[0].usedPercent ?? 0) - 15.0) < 0.01)
        #expect(account?.windows[0].kind == .weekly)
        #expect(account?.windows[1].kind == .session)
        #expect(abs((account?.windows[1].usedPercent ?? 0) - 32.0) < 0.01)
    }

    @Test("Formats reset clock unambiguously in 24h (22:00) and 12h (10:00 PM) across locales")
    func formatsResetClock24hAnd12h() throws {
        let brt = try #require(TimeZone(secondsFromGMT: -3 * 3600))
        // 2026-12-30 15:40 BRT -> 18:40Z
        let now = try #require(DateParser.parseISO8601("2026-12-30T18:40:00Z"))
        // 2026-12-30 22:00 BRT -> 2026-12-31 01:00Z
        let tenPM = try #require(DateParser.parseISO8601("2026-12-31T01:00:00Z"))
        // 2026-12-31 08:05 BRT -> 2026-12-31 11:05Z
        let morningTomorrow = try #require(DateParser.parseISO8601("2026-12-31T11:05:00Z"))

        #expect(QuotaFormatter.resetSchedule(for: tenPM, now: now, timeZone: brt, language: .english, clockFormat: .h24) == "today 22:00")
        #expect(QuotaFormatter.resetSchedule(for: tenPM, now: now, timeZone: brt, language: .english, clockFormat: .h12) == "today 10:00 PM")
        #expect(QuotaFormatter.resetSchedule(for: tenPM, now: now, timeZone: brt, language: .portuguese, clockFormat: .h24) == "hoje 22:00")
        #expect(QuotaFormatter.resetSchedule(for: morningTomorrow, now: now, timeZone: brt, language: .english, clockFormat: .h12) == "tomorrow 8:05 AM")
        #expect(QuotaFormatter.resetSchedule(for: morningTomorrow, now: now, timeZone: brt, language: .english, clockFormat: .h24) == "tomorrow 08:05")
    }
}
