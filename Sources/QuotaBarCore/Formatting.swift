import Foundation

public enum QuotaFormatter {
    private static let utcTimeZone = TimeZone(secondsFromGMT: 0)!

    public static func percent(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let clamped = min(max(value, 0), 100)
        if clamped > 0.001 && clamped < 0.5 {
            return "<1%"
        }
        return "\(Int(clamped.rounded()))%"
    }

    public static func countdown(
        until date: Date?,
        now: Date,
        hasMalformedTimestamp: Bool = false,
        language: AppLanguage = .resolve()
    ) -> String {
        if hasMalformedTimestamp {
            return L10n.resetUnavailable(language)
        }
        guard let date else {
            return L10n.ready(language)
        }
        let remaining = date.timeIntervalSince(now)
        if remaining <= 0 {
            return L10n.resetting(language)
        }
        let totalMinutes = Int(min(remaining / 60.0, Double(Int.max / 2)))
        if totalMinutes < 1 {
            return "< 1m"
        }
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        if days > 0 {
            return hours > 0 ? "\(days)d \(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        return "\(minutes)m"
    }

    public static func resetSchedule(
        for date: Date?,
        now: Date,
        timeZone: TimeZone = .current,
        language: AppLanguage = .resolve(),
        clockFormat: ClockFormatPreference = .h24
    ) -> String? {
        guard let date, date > now else { return nil }
        let locale = language.locale
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = locale

        let clock = formatClock(date, timeZone: timeZone, calendar: calendar, clockFormat: clockFormat)

        if calendar.isDate(date, inSameDayAs: now) {
            return "\(L10n.today(language)) \(clock)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "\(L10n.tomorrow(language)) \(clock)"
        }

        let weekdayStyle = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
            .weekday(.abbreviated)
        let weekday = date.formatted(weekdayStyle)
            .replacingOccurrences(of: ".", with: "")
            .lowercased()
        return "\(weekday) \(clock)"
    }

    public static func formatClock(
        _ date: Date,
        timeZone: TimeZone = .current,
        calendar: Calendar = Calendar(identifier: .gregorian),
        clockFormat: ClockFormatPreference = .h24
    ) -> String {
        var cal = calendar
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.hour, .minute], from: date)
        let hour24 = comps.hour ?? 0
        let minute = comps.minute ?? 0

        switch clockFormat {
        case .h24:
            return String(format: "%02d:%02d", hour24, minute)
        case .h12:
            let isPM = hour24 >= 12
            let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
            return String(format: "%d:%02d %@", hour12, minute, isPM ? "PM" : "AM")
        }
    }

    public static func relativeAge(from date: Date?, now: Date, language: AppLanguage = .resolve()) -> String {
        guard let date else { return "—" }
        let delta = now.timeIntervalSince(date)
        guard delta.isFinite else { return "—" }
        let seconds = max(0, Int(min(delta, Double(Int.max / 2))))
        if seconds < 10 { return L10n.justNow(language) }
        if seconds < 60 { return L10n.ago(value: seconds, unit: "s", language) }
        let minutes = seconds / 60
        if minutes < 60 { return L10n.ago(value: minutes, unit: "m", language) }
        let hours = minutes / 60
        return L10n.ago(value: hours, unit: "h", language)
    }

    public static func compactTokens(_ count: Int, language: AppLanguage = .resolve()) -> String {
        let absCount = Double(count.magnitude)
        let decimalSep = language == .english ? "." : ","
        if absCount >= 1_000_000_000 {
            return String(format: "%.1fB", absCount / 1_000_000_000).replacingOccurrences(of: ".", with: decimalSep)
        }
        if absCount >= 1_000_000 {
            let m = absCount / 1_000_000
            if m >= 100 {
                return "\(Int(m.rounded()))M"
            }
            return String(format: "%.1fM", m).replacingOccurrences(of: ".", with: decimalSep)
        }
        if absCount >= 1_000 {
            return "\(Int((absCount / 1_000).rounded()))k"
        }
        return "\(count)"
    }

    public static func usd(_ value: Double, language: AppLanguage = .resolve()) -> String {
        let prefix = language == .english ? "$" : "US$ "
        let decimalSep = language == .english ? "." : ","
        guard value.isFinite else { return "\(prefix)—" }
        let safe = max(0, value)
        if safe >= 1_000_000 {
            return prefix + String(format: "%.1fM", safe / 1_000_000).replacingOccurrences(of: ".", with: decimalSep)
        }
        if safe >= 1000 {
            let rounded = Int(min(safe.rounded(), Double(Int.max / 2)))
            let formatted = rounded.formatted(
                IntegerFormatStyle<Int>(locale: language.locale).grouping(.automatic)
            )
            return "\(prefix)\(formatted)"
        }
        if safe >= 100 {
            return "\(prefix)\(Int(safe.rounded()))"
        }
        return prefix + String(format: "%.2f", safe).replacingOccurrences(of: ".", with: decimalSep)
    }

    public static func shortDayLabel(_ isoDay: String, language: AppLanguage = .resolve()) -> String {
        guard let date = parseUTCDay(isoDay) else {
            return String(isoDay.suffix(2))
        }
        let locale = language.locale
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utcTimeZone
        calendar.locale = locale
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: utcTimeZone)
            .weekday(.abbreviated)
        let raw = date.formatted(style).replacingOccurrences(of: ".", with: "")
        return raw.prefix(1).uppercased() + raw.dropFirst().lowercased()
    }

    public static func utcDayString(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utcTimeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return "" }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func localDayString(for date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return "" }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func parseUTCDay(_ isoDay: String) -> Date? {
        let parts = isoDay.split(separator: "-")
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utcTimeZone
        let comps = DateComponents(timeZone: utcTimeZone, year: year, month: month, day: day)
        guard let date = calendar.date(from: comps) else { return nil }
        let roundTrip = calendar.dateComponents([.year, .month, .day], from: date)
        guard roundTrip.year == year, roundTrip.month == month, roundTrip.day == day else {
            return nil
        }
        return date
    }
}
