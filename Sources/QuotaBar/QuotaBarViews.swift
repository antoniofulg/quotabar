import QuotaBarCore
import SwiftUI

struct MainDashboardView: View {
    @Bindable var store: UsageStore
    let isDetachedWindow: Bool
    var maxBodyHeight: CGFloat = 580
    let onToggleDetach: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(
                store: store,
                isDetachedWindow: isDetachedWindow,
                onToggleDetach: onToggleDetach
            )

            Divider()
                .overlay(Palette.hairline)

            ScrollView(.vertical) {
                Group {
                    switch store.selectedTab {
                    case .limits:
                        LimitsTabView(store: store)
                    case .weekly:
                        WeeklyActivityTabView(store: store)
                            .onAppear { store.ensureWeeklyLoaded() }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.automatic)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxHeight: maxBodyHeight)

            Divider()
                .overlay(Palette.hairline)

            FooterBar(store: store, isDetachedWindow: isDetachedWindow, onQuit: onQuit)
        }
        .frame(width: 356)
        .background(Palette.canvas)
    }
}

// MARK: - Header

private struct HeaderBar: View {
    @Bindable var store: UsageStore
    let isDetachedWindow: Bool
    let onToggleDetach: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                QuotaBarMark()
                    .frame(width: 15, height: 15)

                Text("QuotaBar")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.primaryText)

                StatusDot(store: store)
            }

            Spacer(minLength: 4)

            // Quiet native-feel tab switcher
            HStack(spacing: 2) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    let selected = store.selectedTab == tab
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            store.selectedTab = tab
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Palette.primaryText : Palette.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(selected ? Palette.surfaceElevated : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Palette.track)
            )

            // Action icons
            HStack(spacing: 3) {
                IconActionButton(
                    systemName: store.compactMode ? "rectangle.expand.vertical" : "rectangle.compress.vertical",
                    help: store.compactMode ? "Modo detalhado" : "Modo compacto",
                    isActive: store.compactMode
                ) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        store.compactMode.toggle()
                    }
                }

                IconActionButton(
                    systemName: "arrow.clockwise",
                    help: "Atualizar agora",
                    isSpinning: store.isRefreshing
                ) {
                    store.refreshManual()
                }

                if isDetachedWindow {
                    IconActionButton(
                        systemName: store.isFloatingOnTop ? "pin.fill" : "pin",
                        help: store.isFloatingOnTop ? "Sempre no topo (ativo)" : "Fixar sempre no topo",
                        isActive: store.isFloatingOnTop
                    ) {
                        store.isFloatingOnTop.toggle()
                    }
                } else {
                    IconActionButton(
                        systemName: "macwindow.on.rectangle",
                        help: "Abrir janela flutuante",
                        isActive: false
                    ) {
                        onToggleDetach()
                    }
                }
            }
        }
        .padding(.leading, isDetachedWindow ? 32 : 12)
        .padding(.trailing, 12)
        .padding(.vertical, 9)
    }
}

private struct StatusDot: View {
    let store: UsageStore

    var body: some View {
        let color: Color = {
            if store.errorMessage != nil && store.snapshot == nil {
                return Palette.severityColor(.critical)
            }
            if let checked = store.snapshot?.latestCheckedAt,
               store.now.timeIntervalSince(checked) > 20 * 60 {
                return Palette.severityColor(.caution)
            }
            return Palette.severityColor(.healthy)
        }()

        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .help(tooltipText)
    }

    private var tooltipText: String {
        if let err = store.errorMessage, store.snapshot == nil {
            return err
        }
        if let checked = store.snapshot?.latestCheckedAt {
            return "Última verificação T3: \(QuotaFormatter.relativeAge(from: checked, now: store.now))"
        }
        return "Sincronizando…"
    }
}

private struct QuotaBarMark: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let barW = w * 0.22
            let gap = w * 0.11
            HStack(alignment: .bottom, spacing: gap) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Palette.providerAccent(.claudeAgent))
                    .frame(width: barW, height: h * 0.92)
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Palette.providerAccent(.codex))
                    .frame(width: barW, height: h * 0.52)
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Palette.providerAccent(.antigravity))
                    .frame(width: barW, height: h * 0.74)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .accessibilityHidden(true)
    }
}

private struct IconActionButton: View {
    let systemName: String
    let help: String
    var isActive: Bool = false
    var isSpinning: Bool = false
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isActive ? Palette.primaryText : Palette.secondaryText)
                .rotationEffect(.degrees(isSpinning && !reduceMotion ? 360 : 0))
                .animation(
                    isSpinning && !reduceMotion
                        ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                        : .default,
                    value: isSpinning
                )
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered || isActive ? Palette.surfaceElevated : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - Limits Tab

private struct LimitsTabView: View {
    let store: UsageStore

    var body: some View {
        let accounts = store.snapshot?.sortedAccounts ?? []

        VStack(spacing: 8) {
            if let error = store.errorMessage, accounts.isEmpty {
                ErrorStateView(message: error, onRetry: store.refreshManual)
            } else if store.isLoading && accounts.isEmpty {
                SkeletonListView()
            } else if accounts.isEmpty {
                EmptyAccountsView(onRetry: store.refreshManual)
            } else {
                if let notice = primaryNotice {
                    InlineNoticeBanner(text: notice, isWarning: store.errorMessage != nil)
                }

                VStack(spacing: store.compactMode ? 6 : 8) {
                    ForEach(accounts) { account in
                        AccountCardView(
                            account: account,
                            displayMode: store.displayMode,
                            compactMode: store.compactMode,
                            warningThreshold: store.warningRemainingThreshold,
                            now: store.now
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var primaryNotice: String? {
        if let err = store.errorMessage {
            return err
        }
        if let first = store.snapshot?.notices.first {
            return first
        }
        if let checked = store.snapshot?.latestCheckedAt,
           store.now.timeIntervalSince(checked) > 30 * 60 {
            return "Cache do T3 atualizado \(QuotaFormatter.relativeAge(from: checked, now: store.now))."
        }
        return nil
    }
}

private struct AccountCardView: View {
    let account: AccountUsage
    let displayMode: QuotaDisplayMode
    let compactMode: Bool
    let warningThreshold: Int
    let now: Date

    @State private var isHovered = false

    var body: some View {
        let severity = account.headlineSeverity(warningRemainingThreshold: warningThreshold, at: now)
        VStack(alignment: .leading, spacing: compactMode ? 6 : 8) {
            // Account Header Row
            HStack(alignment: .center, spacing: 8) {
                ProviderGlyph(driver: account.driver, size: compactMode ? 20 : 23)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(account.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.primaryText)
                            .lineLimit(1)

                        if let plan = account.shortPlan {
                            Text(plan)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Palette.secondaryText)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Palette.track)
                                )
                                .lineLimit(1)
                        }
                    }

                    if !compactMode, let email = account.email, !email.isEmpty {
                        Text(email)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Palette.tertiaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    if let credits = account.resetCredits {
                        ResetBankPill(credits: credits, now: now)
                    }

                    if let badge = severity.badgeLabel {
                        SeverityPill(label: badge, severity: severity)
                    }
                }
            }

            // Windows List
            let visibleWindows: [UsageWindow] = compactMode
                ? (account.primaryWindow.map { [$0] } ?? [])
                : account.windows

            if visibleWindows.isEmpty {
                Text("Nenhuma janela de limite ativa")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.tertiaryText)
            } else {
                VStack(spacing: compactMode ? 4 : 7.5) {
                    ForEach(visibleWindows) { window in
                        UsageWindowRow(
                            window: window,
                            displayMode: displayMode,
                            compactMode: compactMode,
                            warningThreshold: warningThreshold,
                            now: now
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compactMode ? 8.5 : 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Palette.surface)
                .shadow(color: Palette.cardShadow, radius: 4, x: 0, y: 1.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Palette.cardBorderGradient(hovered: isHovered), lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

private struct ResetBankPill: View {
    let credits: ResetCredits
    let now: Date

    var body: some View {
        let isStale = credits.isExpiryPassed(at: now)
        let hasCredits = credits.availableCount > 0 && !isStale
        let tint = hasCredits ? Palette.severityColor(.healthy) : Palette.secondaryText
        HStack(spacing: 3.5) {
            Image(systemName: hasCredits ? "arrow.counterclockwise.circle.fill" : "arrow.counterclockwise")
                .font(.system(size: 9, weight: .semibold))
            Text(labelText(hasCredits: hasCredits, isStale: isStale))
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(
            Capsule(style: .continuous)
                .fill(hasCredits ? tint.opacity(0.14) : Palette.track)
        )
        .help(tooltipText(isStale: isStale))
    }

    private func labelText(hasCredits: Bool, isStale: Bool) -> String {
        if isStale { return "Banco: ~\(credits.availableCount)" }
        if hasCredits {
            return credits.availableCount == 1 ? "1 reset" : "\(credits.availableCount) resets"
        }
        return "Banco: 0"
    }

    private func tooltipText(isStale: Bool) -> String {
        var text = "Banco de reset semanal: \(credits.availableCount) crédito(s) reportado(s)."
        if let exp = credits.nextExpiresAt {
            if isStale {
                text += "\nValidade anterior já expirou — aguardando atualização do T3."
            } else if let schedule = QuotaFormatter.resetSchedule(for: exp, now: now) {
                text += "\nPróxima expiração: \(QuotaFormatter.countdown(until: exp, now: now)) (\(schedule))."
            }
        }
        return text
    }
}

private struct SeverityPill: View {
    let label: String
    let severity: QuotaSeverity

    var body: some View {
        let tint = Palette.severityColor(severity)
        HStack(spacing: 3.5) {
            Image(systemName: severity == .exhausted ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 9, weight: .semibold))
            Text(label)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.14))
        )
    }
}

private struct UsageWindowRow: View {
    let window: UsageWindow
    let displayMode: QuotaDisplayMode
    let compactMode: Bool
    let warningThreshold: Int
    let now: Date

    @State private var isHovered = false

    var body: some View {
        let isExpired = window.isExpired(at: now)
        let severity = window.severity(warningRemainingThreshold: warningThreshold, at: now)
        let shownValue = displayMode == .used ? window.usedPercent : window.remainingPercent
        let fillFraction = isExpired ? 0.0 : (shownValue / 100.0)
        let elapsedPct = window.elapsedWindowPercent(at: now)
        let paceFraction: Double? = elapsedPct.map { elapsed in
            displayMode == .used ? (elapsed / 100.0) : ((100.0 - elapsed) / 100.0)
        }
        let countdown = QuotaFormatter.countdown(
            until: window.resetsAt,
            now: now,
            hasMalformedTimestamp: window.hasMalformedResetTimestamp
        )
        let schedule = QuotaFormatter.resetSchedule(for: window.resetsAt, now: now)
        let paceStatus = window.paceStatus(at: now)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(window.localizedLabel)
                    .font(.system(size: 11, weight: window.isSecondaryBucket ? .regular : .medium))
                    .foregroundStyle(window.isSecondaryBucket ? Palette.secondaryText : Palette.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isHovered, let paceText = paceStatus.summaryLabel, let elapsed = elapsedPct {
                    Text("\(Int(elapsed.rounded()))% tempo · \(paceText)")
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .transition(.opacity)
                } else {
                    HStack(spacing: 4) {
                        if let schedule {
                            Text("\(countdown) · \(schedule)")
                        } else {
                            Text(countdown)
                        }
                    }
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(severity == .exhausted ? Palette.severityColor(.exhausted) : Palette.tertiaryText)
                    .lineLimit(1)
                }

                Text(isExpired ? "—" : QuotaFormatter.percent(shownValue))
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(
                        isExpired
                            ? Palette.tertiaryText
                            : (severity >= .caution ? Palette.severityColor(severity) : Palette.primaryText)
                    )
                    .frame(minWidth: 34, alignment: .trailing)
            }

            PaceBarView(
                fillFraction: fillFraction,
                paceFraction: paceFraction,
                severity: isExpired ? .unknown : severity,
                isSecondary: window.isSecondaryBucket
            )
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .help(tooltipText(elapsedPct: elapsedPct, countdown: countdown, schedule: schedule, paceStatus: paceStatus))
    }

    private func tooltipText(
        elapsedPct: Double?,
        countdown: String,
        schedule: String?,
        paceStatus: PaceStatus
    ) -> String {
        var parts: [String] = [
            "\(window.localizedLabel): \(QuotaFormatter.percent(window.usedPercent)) usado (\(QuotaFormatter.percent(window.remainingPercent)) restante)"
        ]
        if let schedule {
            parts.append("Reset em \(countdown) (\(schedule))")
        }
        if let elapsedPct, let paceLabel = paceStatus.summaryLabel {
            parts.append("Janela \(Int(elapsedPct.rounded()))% decorrida · \(paceLabel)")
        }
        return parts.joined(separator: "\n")
    }
}

/// Signature Move: Slim horizontal quota meter with a razor-thin vertical Window Pace Tick.
struct PaceBarView: View {
    let fillFraction: Double
    let paceFraction: Double?
    let severity: QuotaSeverity
    var isSecondary: Bool = false

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let clampedFill = min(max(fillFraction, 0), 1)
            let barHeight: CGFloat = isSecondary ? 4.5 : 5.5

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Palette.track)
                    .frame(height: barHeight)

                if clampedFill > 0 {
                    Capsule(style: .continuous)
                        .fill(Palette.severityColor(severity).opacity(isSecondary ? 0.78 : 1.0))
                        .frame(width: max(width * clampedFill, barHeight), height: barHeight)
                        .animation(.easeOut(duration: 0.22), value: clampedFill)
                }

                // Signature Window Pace Tick
                if let pace = paceFraction, pace > 0.01 && pace < 0.99 {
                    let xPos = width * min(max(pace, 0), 1)
                    RoundedRectangle(cornerRadius: 0.75, style: .continuous)
                        .fill(Palette.paceTick)
                        .frame(width: 1.5, height: barHeight + 4)
                        .offset(x: xPos - 0.75)
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: isSecondary ? 8.5 : 9.5)
    }
}

// MARK: - Weekly Activity Tab (7 dias)

private struct WeeklyActivityTabView: View {
    let store: UsageStore
    @State private var hoveredDay: DailyActivityPoint?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let err = store.weeklyErrorMessage, store.weeklyActivity == nil {
                ErrorStateView(message: err, onRetry: store.refreshManual)
            } else if store.isLoadingWeekly && store.weeklyActivity == nil {
                SkeletonListView(count: 3)
            } else if let activity = store.weeklyActivity {
                // Summary Strip
                HStack(spacing: 0) {
                    MetricCell(
                        label: "Tokens (7d)",
                        value: QuotaFormatter.compactTokens(activity.totalTokens)
                    )
                    Divider().frame(height: 24).overlay(Palette.hairline)
                    MetricCell(
                        label: "Equiv. API",
                        value: QuotaFormatter.usd(activity.totalCostUsd)
                    )
                    Divider().frame(height: 24).overlay(Palette.hairline)
                    MetricCell(
                        label: "Economia cache",
                        value: QuotaFormatter.usd(activity.totalCacheSavingsUsd)
                    )
                }
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Palette.hairline, lineWidth: 1)
                )

                // 7-Day Daily Bar Chart
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Atividade diária (UTC)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Palette.primaryText)
                        Spacer()
                        if let point = hoveredDay {
                            Text("\(point.day.suffix(5)) · \(QuotaFormatter.compactTokens(point.totalTokens)) · \(QuotaFormatter.usd(point.costUsd))")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(Palette.secondaryText)
                        } else {
                            Text("\(activity.sinceDay.suffix(5)) → \(activity.untilDay.suffix(5))")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(Palette.tertiaryText)
                        }
                    }

                    let maxTokens = max(activity.dailyTotals.map(\.totalTokens).max() ?? 1, 1)
                    let localToday = QuotaFormatter.localDayString(for: store.now)
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(activity.dailyTotals) { point in
                            let ratio = CGFloat(point.totalTokens) / CGFloat(maxTokens)
                            let isSelected = hoveredDay?.id == point.id
                            let isLocalToday = point.day == localToday
                            VStack(spacing: 5) {
                                ZStack(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Palette.track)
                                        .frame(width: 24, height: 56)
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(
                                            isSelected
                                                ? Palette.providerAccent(.antigravity)
                                                : (isLocalToday ? Palette.providerAccent(.antigravity).opacity(0.82) : Palette.secondaryText.opacity(0.55))
                                        )
                                        .frame(width: 24, height: point.totalTokens > 0 ? max(ratio * 56, 4) : 0)
                                }
                                Text(isLocalToday ? "Hoje" : QuotaFormatter.shortDayLabel(point.day))
                                    .font(.system(size: 9.5, weight: isSelected || isLocalToday ? .semibold : .regular))
                                    .foregroundStyle(isSelected || isLocalToday ? Palette.primaryText : Palette.tertiaryText)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                            .onHover { hovering in
                                hoveredDay = hovering ? point : nil
                            }
                        }
                    }
                }
                .padding(11)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Palette.hairline, lineWidth: 1)
                )

                // Per-Provider Breakdown
                VStack(spacing: 6) {
                    let grandTotal = max(activity.totalTokens, 1)
                    ForEach(activity.providers) { provider in
                        let share = Double(provider.totalTokens) / Double(grandTotal)
                        VStack(spacing: 5) {
                            HStack(spacing: 8) {
                                ProviderGlyph(driver: provider.driver, size: 19)
                                Text(provider.driver.canonicalName)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Palette.primaryText)
                                if provider.unpricedRecords > 0 {
                                    Text("parcial")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(Palette.tertiaryText)
                                }
                                Spacer()
                                Text(QuotaFormatter.compactTokens(provider.totalTokens))
                                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(Palette.primaryText)
                                Text(QuotaFormatter.usd(provider.costUsd))
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(Palette.secondaryText)
                                    .frame(minWidth: 52, alignment: .trailing)
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Palette.track)
                                    Capsule()
                                        .fill(Palette.providerAccent(provider.driver))
                                        .frame(width: max(geo.size.width * share, 3))
                                }
                            }
                            .frame(height: 4)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Palette.hairline, lineWidth: 1)
                        )
                    }
                }
            } else {
                EmptyAccountsView(onRetry: store.refreshManual)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

private struct MetricCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(Palette.primaryText)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(Palette.tertiaryText)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Footer

private struct FooterBar: View {
    @Bindable var store: UsageStore
    let isDetachedWindow: Bool
    let onQuit: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Source + refresh cadence selector
            Menu {
                Section("Atualização automática") {
                    ForEach([30, 60, 120, 300], id: \.self) { seconds in
                        Button {
                            store.refreshIntervalSeconds = seconds
                        } label: {
                            HStack {
                                Text(intervalLabel(seconds))
                                if store.refreshIntervalSeconds == seconds {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Section("Ícone da barra de menu") {
                    ForEach(MenuBarStyle.allCases, id: \.self) { style in
                        Button {
                            store.menuBarStyle = style
                        } label: {
                            HStack {
                                Text(style.label)
                                if store.menuBarStyle == style {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Section("Aviso amarelo (até X% restante)") {
                    ForEach([5, 10, 15, 20], id: \.self) { pct in
                        Button {
                            store.warningRemainingThreshold = pct
                        } label: {
                            HStack {
                                Text("≤ \(pct)% restante")
                                if store.warningRemainingThreshold == pct {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Section("Opções avançadas") {
                    Button {
                        store.allowAgyFallback.toggle()
                    } label: {
                        HStack {
                            Text("Fallback Antigravity CLI se T3 offline")
                            if store.allowAgyFallback {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(syncLabel)
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(Palette.secondaryText)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Palette.tertiaryText)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Palette.track)
                )
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Intervalo de atualização e estilo na barra de menu")

            Spacer()

            // Toggle Used vs Remaining
            FooterPillButton(
                title: store.displayMode.label,
                help: "Alternar exibição entre % Usado e % Restante"
            ) {
                withAnimation(.easeOut(duration: 0.16)) {
                    store.displayMode = store.displayMode == .used ? .remaining : .used
                }
            }

            FooterPillButton(
                title: "Sair",
                subtle: true,
                help: "Encerrar QuotaBar (⌘Q)"
            ) {
                onQuit()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var syncLabel: String {
        let source = store.snapshot?.source.rawValue ?? "T3 Code"
        let age = QuotaFormatter.relativeAge(from: store.snapshot?.readAt, now: store.now)
        return "\(source) · \(age) · \(intervalLabel(store.refreshIntervalSeconds))"
    }

    private func intervalLabel(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m"
    }
}

private struct FooterPillButton: View {
    let title: String
    var subtle: Bool = false
    let help: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isHovered ? Palette.primaryText : Palette.secondaryText)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered ? Palette.surfaceElevated : (subtle ? Color.clear : Palette.track))
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
    }
}

// MARK: - States (Loading, Empty, Error, Notice)

private struct InlineNoticeBanner: View {
    let text: String
    let isWarning: Bool

    var body: some View {
        let tint = isWarning ? Palette.severityColor(.caution) : Palette.secondaryText
        HStack(spacing: 6) {
            Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "info.circle")
                .font(.system(size: 10.5))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 10.5))
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.10))
        )
    }
}

private struct SkeletonListView: View {
    var count: Int = 4

    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 5).fill(Palette.track).frame(width: 18, height: 18)
                        RoundedRectangle(cornerRadius: 4).fill(Palette.track).frame(width: 90, height: 11)
                        Spacer()
                        RoundedRectangle(cornerRadius: 4).fill(Palette.track).frame(width: 36, height: 11)
                    }
                    Capsule().fill(Palette.track).frame(height: 6)
                }
                .padding(11)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Palette.hairline, lineWidth: 1)
                )
            }
        }
    }
}

private struct ErrorStateView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Palette.severityColor(.caution))
            Text("Sem conexão com os limites locais")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Palette.primaryText)
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            Button("Tentar novamente", action: onRetry)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        )
    }
}

private struct EmptyAccountsView: View {
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Palette.tertiaryText)
            Text("Nenhuma assinatura conectada")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Palette.primaryText)
            Text("Conecte suas contas Claude, Codex ou Antigravity no T3 Code e clique em atualizar.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
            Button("Atualizar", action: onRetry)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        )
    }
}
