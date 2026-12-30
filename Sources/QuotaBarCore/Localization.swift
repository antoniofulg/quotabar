import Foundation

/// Supported UI languages for QuotaBar.
public enum AppLanguage: String, CaseIterable, Sendable, Equatable {
    case portuguese = "pt"
    case english = "en"
    case spanish = "es"

    /// Resolves the best supported language from macOS preferred languages (defaults to English).
    public static func resolve(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        for tag in preferredLanguages {
            let lower = tag.lowercased()
            if lower.hasPrefix("pt") { return .portuguese }
            if lower.hasPrefix("es") { return .spanish }
            if lower.hasPrefix("en") { return .english }
        }
        return .english
    }

    public var locale: Locale {
        switch self {
        case .portuguese: return Locale(identifier: "pt_BR")
        case .english: return Locale(identifier: "en_US")
        case .spanish: return Locale(identifier: "es_ES")
        }
    }

    public var nativeName: String {
        switch self {
        case .portuguese: return "Português"
        case .english: return "English"
        case .spanish: return "Español"
        }
    }
}

/// User preference for language selection: follow macOS system language or override manually.
public enum LanguagePreference: String, CaseIterable, Sendable, Equatable {
    case system
    case portuguese = "pt"
    case english = "en"
    case spanish = "es"

    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        switch self {
        case .system: return AppLanguage.resolve(preferredLanguages: preferredLanguages)
        case .portuguese: return .portuguese
        case .english: return .english
        case .spanish: return .spanish
        }
    }

    public func menuLabel(in lang: AppLanguage) -> String {
        switch self {
        case .system: return L10n.systemLanguage(lang)
        case .portuguese: return AppLanguage.portuguese.nativeName
        case .english: return AppLanguage.english.nativeName
        case .spanish: return AppLanguage.spanish.nativeName
        }
    }
}

/// Typed, zero-external-bundle localization table for PT / EN / ES.
public enum L10n {
    // MARK: - Tabs & General Actions
    public static func tabLimits(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Limites"
        case .english: return "Limits"
        case .spanish: return "Límites"
        }
    }

    public static func tabWeekly(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "7 dias"
        case .english: return "7 days"
        case .spanish: return "7 días"
        }
    }

    public static func quit(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Sair"
        case .english: return "Quit"
        case .spanish: return "Salir"
        }
    }

    public static func quitApp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Sair do QuotaBar"
        case .english: return "Quit QuotaBar"
        case .spanish: return "Salir de QuotaBar"
        }
    }

    public static func quitTooltip(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Encerrar QuotaBar (⌘Q)"
        case .english: return "Quit QuotaBar (⌘Q)"
        case .spanish: return "Cerrar QuotaBar (⌘Q)"
        }
    }

    public static func refresh(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Atualizar"
        case .english: return "Refresh"
        case .spanish: return "Actualizar"
        }
    }

    public static func refreshNow(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Atualizar agora"
        case .english: return "Refresh now"
        case .spanish: return "Actualizar ahora"
        }
    }

    public static func closeWindow(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Fechar janela"
        case .english: return "Close window"
        case .spanish: return "Cerrar ventana"
        }
    }

    public static func openCompactPanel(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Abrir painel compacto"
        case .english: return "Open compact panel"
        case .spanish: return "Abrir panel compacto"
        }
    }

    public static func openFloatingWindowHelp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Abrir janela flutuante"
        case .english: return "Open floating window"
        case .spanish: return "Abrir ventana flotante"
        }
    }

    public static func detailedModeHelp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Modo detalhado"
        case .english: return "Detailed mode"
        case .spanish: return "Modo detallado"
        }
    }

    public static func compactModeHelp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Modo compacto"
        case .english: return "Compact mode"
        case .spanish: return "Modo compacto"
        }
    }

    public static func pinActiveHelp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Sempre no topo (ativo)"
        case .english: return "Always on top (active)"
        case .spanish: return "Siempre encima (activo)"
        }
    }

    public static func pinInactiveHelp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Fixar sempre no topo"
        case .english: return "Pin always on top"
        case .spanish: return "Fijar siempre encima"
        }
    }

    // MARK: - Display & Menu Bar Modes
    public static func modeRemaining(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Restante"
        case .english: return "Left"
        case .spanish: return "Restante"
        }
    }

    public static func modeUsed(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Usado"
        case .english: return "Used"
        case .spanish: return "Usado"
        }
    }

    public static func toggleDisplayModeHelp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Alternar exibição entre % Usado e % Restante"
        case .english: return "Switch display between % Used and % Left"
        case .spanish: return "Alternar visualización entre % Usado y % Restante"
        }
    }

    public static func menuBarStyleIcons(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Ícones + %"
        case .english: return "Icons + %"
        case .spanish: return "Íconos + %"
        }
    }

    public static func menuBarStyleBars(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Barras"
        case .english: return "Bars"
        case .spanish: return "Barras"
        }
    }

    public static func menuBarStyleText(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Texto"
        case .english: return "Text"
        case .spanish: return "Texto"
        }
    }

    // MARK: - Severity & Pace
    public static func severityLabel(_ severity: QuotaSeverity, _ l: AppLanguage) -> String? {
        switch severity {
        case .unknown:
            switch l {
            case .portuguese: return "Indisponível"
            case .english: return "Unavailable"
            case .spanish: return "No disponible"
            }
        case .healthy:
            return nil
        case .caution:
            switch l {
            case .portuguese: return "Atenção"
            case .english: return "Warning"
            case .spanish: return "Aviso"
            }
        case .critical:
            switch l {
            case .portuguese: return "Crítico"
            case .english: return "Critical"
            case .spanish: return "Crítico"
            }
        case .exhausted:
            switch l {
            case .portuguese: return "Esgotado"
            case .english: return "Exhausted"
            case .spanish: return "Agotado"
            }
        }
    }

    public static func paceLabel(_ pace: PaceStatus, _ l: AppLanguage) -> String? {
        switch pace {
        case .underPace:
            switch l {
            case .portuguese: return "Abaixo do ritmo"
            case .english: return "Under pace"
            case .spanish: return "Bajo ritmo"
            }
        case .onPace:
            switch l {
            case .portuguese: return "No ritmo"
            case .english: return "On pace"
            case .spanish: return "En ritmo"
            }
        case .overPace(let delta):
            let r = Int(delta.rounded())
            switch l {
            case .portuguese: return "+\(r)% acima do ritmo"
            case .english: return "+\(r)% over pace"
            case .spanish: return "+\(r)% sobre el ritmo"
            }
        case .exhausted:
            switch l {
            case .portuguese: return "Limite atingido"
            case .english: return "Limit reached"
            case .spanish: return "Límite alcanzado"
            }
        case .expired:
            switch l {
            case .portuguese: return "Aguardando atualização"
            case .english: return "Awaiting refresh"
            case .spanish: return "Esperando actualización"
            }
        case .unavailable:
            return nil
        }
    }

    public static func paceInline(elapsedPercent: Int, paceText: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "\(elapsedPercent)% tempo · \(paceText)"
        case .english: return "\(elapsedPercent)% elapsed · \(paceText)"
        case .spanish: return "\(elapsedPercent)% tiempo · \(paceText)"
        }
    }

    // MARK: - Window Labels
    public static func windowLabel(id: String, rawLabel: String, _ l: AppLanguage) -> String {
        switch id.lowercased() {
        case "seven_day", "primary", "gemini-weekly":
            switch l {
            case .portuguese, .spanish: return "Semanal"
            case .english: return "Weekly"
            }
        case "seven_day_fable":
            switch l {
            case .portuguese, .spanish: return "Fable · Semanal"
            case .english: return "Fable · Weekly"
            }
        case "seven_day_sonnet":
            switch l {
            case .portuguese, .spanish: return "Sonnet · Semanal"
            case .english: return "Sonnet · Weekly"
            }
        case "seven_day_opus":
            switch l {
            case .portuguese, .spanish: return "Opus · Semanal"
            case .english: return "Opus · Weekly"
            }
        case "five_hour", "gemini-5h":
            switch l {
            case .portuguese: return "Sessão 5h"
            case .english: return "5h Session"
            case .spanish: return "Sesión 5h"
            }
        case "3p-5h":
            return "Claude & GPT · 5h"
        case "3p-weekly":
            switch l {
            case .portuguese, .spanish: return "Claude & GPT · Semanal"
            case .english: return "Claude & GPT · Weekly"
            }
        default:
            switch rawLabel.lowercased() {
            case "weekly":
                return l == .english ? "Weekly" : "Semanal"
            case "session":
                switch l {
                case .portuguese: return "Sessão"
                case .english: return "Session"
                case .spanish: return "Sesión"
                }
            case "claude and gpt session":
                return "Claude & GPT · 5h"
            case "claude and gpt weekly":
                return l == .english ? "Claude & GPT · Weekly" : "Claude & GPT · Semanal"
            default:
                return rawLabel
            }
        }
    }

    // MARK: - Countdown & Relative Time
    public static func ready(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Pronto"
        case .english: return "Ready"
        case .spanish: return "Listo"
        }
    }

    public static func resetting(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese, .spanish: return "Reiniciando…"
        case .english: return "Resetting…"
        }
    }

    public static func resetUnavailable(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Reset indisponível"
        case .english: return "Reset unavailable"
        case .spanish: return "Reinicio no disponible"
        }
    }

    public static func today(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "hoje"
        case .english: return "today"
        case .spanish: return "hoy"
        }
    }

    public static func todayCapitalized(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Hoje"
        case .english: return "Today"
        case .spanish: return "Hoy"
        }
    }

    public static func tomorrow(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "amanhã"
        case .english: return "tomorrow"
        case .spanish: return "mañana"
        }
    }

    public static func justNow(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "agora"
        case .english: return "just now"
        case .spanish: return "ahora"
        }
    }

    public static func ago(value: Int, unit: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "há \(value)\(unit)"
        case .english: return "\(value)\(unit) ago"
        case .spanish: return "hace \(value)\(unit)"
        }
    }

    // MARK: - Reset Bank
    public static func resetBankZero(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese, .spanish: return "Banco: 0"
        case .english: return "Bank: 0"
        }
    }

    public static func resetBankStale(_ count: Int, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese, .spanish: return "Banco: ~\(count)"
        case .english: return "Bank: ~\(count)"
        }
    }

    public static func resetBankCount(_ count: Int, _ l: AppLanguage) -> String {
        count == 1 ? "1 reset" : "\(count) resets"
    }

    public static func resetBankTooltip(count: Int, expiryLine: String?, isStale: Bool, _ l: AppLanguage) -> String {
        var text: String
        switch l {
        case .portuguese:
            text = "Banco de reset semanal: \(count) crédito(s) reportado(s)."
        case .english:
            text = "Weekly reset bank: \(count) credit(s) reported."
        case .spanish:
            text = "Banco de reinicio semanal: \(count) crédito(s) reportado(s)."
        }
        if isStale {
            switch l {
            case .portuguese: text += "\nValidade anterior já expirou — aguardando atualização do T3."
            case .english: text += "\nPrevious expiry has passed — awaiting T3 refresh."
            case .spanish: text += "\nLa validez anterior expiró — esperando actualización de T3."
            }
        } else if let expiryLine {
            switch l {
            case .portuguese: text += "\nPróxima expiração: \(expiryLine)."
            case .english: text += "\nNext expiry: \(expiryLine)."
            case .spanish: text += "\nPróximo vencimiento: \(expiryLine)."
            }
        }
        return text
    }

    // MARK: - Account & Window Details
    public static func noActiveWindows(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Nenhuma janela de limite ativa"
        case .english: return "No active limit windows"
        case .spanish: return "Sin ventanas de límite activas"
        }
    }

    public static func windowTooltip(
        label: String,
        usedPct: String,
        remPct: String,
        countdown: String,
        schedule: String?,
        elapsedPct: Int?,
        paceText: String?,
        _ l: AppLanguage
    ) -> String {
        var parts: [String] = []
        switch l {
        case .portuguese:
            parts.append("\(label): \(usedPct) usado (\(remPct) restante)")
            if let schedule { parts.append("Reset em \(countdown) (\(schedule))") }
            if let elapsedPct, let paceText { parts.append("Janela \(elapsedPct)% decorrida · \(paceText)") }
        case .english:
            parts.append("\(label): \(usedPct) used (\(remPct) left)")
            if let schedule { parts.append("Resets in \(countdown) (\(schedule))") }
            if let elapsedPct, let paceText { parts.append("Window \(elapsedPct)% elapsed · \(paceText)") }
        case .spanish:
            parts.append("\(label): \(usedPct) usado (\(remPct) restante)")
            if let schedule { parts.append("Reinicio en \(countdown) (\(schedule))") }
            if let elapsedPct, let paceText { parts.append("Ventana \(elapsedPct)% transcurrida · \(paceText)") }
        }
        return parts.joined(separator: "\n")
    }

    // MARK: - Weekly Tab
    public static func tokens7d(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Tokens (7d)"
        case .english: return "Tokens (7d)"
        case .spanish: return "Tokens (7d)"
        }
    }

    public static func apiEquivalent(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Equiv. API"
        case .english: return "API Equiv."
        case .spanish: return "Equiv. API"
        }
    }

    public static func cacheSavings(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Economia cache"
        case .english: return "Cache savings"
        case .spanish: return "Ahorro caché"
        }
    }

    public static func dailyActivityUTC(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Atividade diária (UTC)"
        case .english: return "Daily activity (UTC)"
        case .spanish: return "Actividad diaria (UTC)"
        }
    }

    public static func partialPricing(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese, .spanish: return "parcial"
        case .english: return "partial"
        }
    }

    // MARK: - Settings Menu
    public static func sectionAutoRefresh(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Atualização automática"
        case .english: return "Auto refresh"
        case .spanish: return "Actualización automática"
        }
    }

    public static func sectionMenuBarIcon(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Ícone da barra de menu"
        case .english: return "Menu bar style"
        case .spanish: return "Estilo de barra de menú"
        }
    }

    public static func sectionWarningThreshold(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Aviso amarelo (até X% restante)"
        case .english: return "Yellow warning (at or below)"
        case .spanish: return "Aviso amarillo (hasta X% restante)"
        }
    }

    public static func warningThresholdOption(_ pct: Int, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "≤ \(pct)% restante"
        case .english: return "≤ \(pct)% left"
        case .spanish: return "≤ \(pct)% restante"
        }
    }

    public static func sectionClockFormat(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Formato de hora"
        case .english: return "Time format"
        case .spanish: return "Formato de hora"
        }
    }

    public static func clockFormatLabel(_ pref: ClockFormatPreference, _ l: AppLanguage) -> String {
        switch pref {
        case .h24: return "24h (22:00)"
        case .h12: return "12h (10:00 PM)"
        }
    }

    public static func sectionLanguage(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Idioma"
        case .english: return "Language"
        case .spanish: return "Idioma"
        }
    }

    public static func systemLanguage(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Automático (Sistema)"
        case .english: return "Automatic (System)"
        case .spanish: return "Automático (Sistema)"
        }
    }

    public static func sectionDataSource(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Fonte de dados"
        case .english: return "Data source"
        case .spanish: return "Fuente de datos"
        }
    }

    public static func dataSourcePreferenceLabel(_ pref: DataSourcePreference, _ l: AppLanguage) -> String {
        switch pref {
        case .auto:
            switch l {
            case .portuguese: return "Automático (T3 → Local)"
            case .english: return "Automatic (T3 → Local)"
            case .spanish: return "Automático (T3 → Local)"
            }
        case .t3Only:
            return "T3 Code"
        case .standalone:
            switch l {
            case .portuguese: return "Standalone (sem T3)"
            case .english: return "Standalone (no T3)"
            case .spanish: return "Standalone (sin T3)"
            }
        }
    }

    public static func standaloneFallbackNotice(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Modo local ativo (sessões Codex, hook Claude e Antigravity CLI)."
        case .english: return "Standalone local mode active (Codex sessions, Claude hook & Antigravity CLI)."
        case .spanish: return "Modo local activo (sesiones Codex, hook Claude y Antigravity CLI)."
        }
    }

    public static func standaloneNoSourcesError(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Nenhuma fonte local encontrada. Abra o T3 Code, rode uma sessão Codex, configure o hook do Claude ou ative o Antigravity CLI."
        case .english: return "No local quota sources found. Open T3 Code, run a Codex session, install the Claude hook, or enable Antigravity CLI."
        case .spanish: return "No se encontraron fuentes locales. Abre T3 Code, ejecuta una sesión Codex, instala el hook de Claude o activa Antigravity CLI."
        }
    }

    public static func weeklyRequiresT3(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "A atividade detalhada de 7 dias usa `t3 usage tokens` com o T3 Code em execução."
        case .english: return "Detailed 7-day token activity uses `t3 usage tokens` while T3 Code is running."
        case .spanish: return "La actividad detallada de 7 días usa `t3 usage tokens` con T3 Code en ejecución."
        }
    }

    public static func sectionAdvanced(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Opções avançadas"
        case .english: return "Advanced"
        case .spanish: return "Avanzado"
        }
    }

    public static func agyFallbackOption(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Fallback Antigravity CLI se T3 offline"
        case .english: return "Antigravity CLI fallback if T3 offline"
        case .spanish: return "Fallback Antigravity CLI si T3 offline"
        }
    }

    public static func footerSettingsHelp(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Intervalo de atualização, alertas, idioma e barra de menu"
        case .english: return "Refresh interval, warnings, language, and menu bar style"
        case .spanish: return "Intervalo de actualización, avisos, idioma y barra de menú"
        }
    }

    // MARK: - States, Status & Tooltips
    public static func statusLastCheck(_ age: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Última verificação T3: \(age)"
        case .english: return "Last T3 check: \(age)"
        case .spanish: return "Última verificación T3: \(age)"
        }
    }

    public static func syncing(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Sincronizando…"
        case .english: return "Syncing…"
        case .spanish: return "Sincronizando…"
        }
    }

    public static func staleCacheNotice(_ age: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Cache do T3 atualizado \(age)."
        case .english: return "T3 cache updated \(age)."
        case .spanish: return "Caché de T3 actualizado \(age)."
        }
    }

    public static func offlineTitle(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Sem conexão com os limites locais"
        case .english: return "Unable to reach local limits"
        case .spanish: return "Sin conexión con los límites locales"
        }
    }

    public static func retry(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Tentar novamente"
        case .english: return "Try again"
        case .spanish: return "Reintentar"
        }
    }

    public static func emptyTitle(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Nenhuma assinatura conectada"
        case .english: return "No subscriptions connected"
        case .spanish: return "Sin suscripciones conectadas"
        }
    }

    public static func emptySubtitle(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Conecte suas contas no T3 Code ou use o modo Standalone (sessões Codex, hook do Claude Code ou Antigravity CLI)."
        case .english: return "Connect accounts in T3 Code or use Standalone mode (Codex sessions, Claude Code hook, or Antigravity CLI)."
        case .spanish: return "Conecta tus cuentas en T3 Code o usa el modo Standalone (sesiones Codex, hook de Claude Code o Antigravity CLI)."
        }
    }

    public static func menuTooltipLoading(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "QuotaBar — carregando limites…"
        case .english: return "QuotaBar — loading limits…"
        case .spanish: return "QuotaBar — cargando límites…"
        }
    }

    public static func menuTooltipEmpty(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "QuotaBar — nenhuma conta conectada"
        case .english: return "QuotaBar — no accounts connected"
        case .spanish: return "QuotaBar — sin cuentas conectadas"
        }
    }

    public static func menuTooltipUnavailable(name: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "\(name): limite indisponível"
        case .english: return "\(name): limit unavailable"
        case .spanish: return "\(name): límite no disponible"
        }
    }

    public static func menuTooltipAccount(
        name: String,
        pct: String,
        isUsed: Bool,
        reset: String,
        bankCount: Int?,
        severityBadge: String?,
        _ l: AppLanguage
    ) -> String {
        let modeWord: String
        switch l {
        case .portuguese: modeWord = isUsed ? "usado" : "rest."
        case .english: modeWord = isUsed ? "used" : "left"
        case .spanish: modeWord = isUsed ? "usado" : "rest."
        }
        let resetWord = l == .spanish ? "reinicio" : "reset"
        let bankWord = l == .english ? "bank" : "banco"
        let bank = bankCount.map { " · \(bankWord): \($0)" } ?? ""
        let sev = severityBadge.map { " [\($0)]" } ?? ""
        return "\(name): \(pct) \(modeWord) (\(resetWord) \(reset))\(bank)\(sev)"
    }

    public static func accessibilityAccountUnavailable(name: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "\(name) indisponível"
        case .english: return "\(name) unavailable"
        case .spanish: return "\(name) no disponible"
        }
    }

    // MARK: - CLI & Parse Errors
    public static func binaryNotFound(_ name: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "CLI '\(name)' não encontrado. Verifique se o T3 Code está instalado."
        case .english: return "CLI '\(name)' not found. Make sure T3 Code is installed."
        case .spanish: return "CLI '\(name)' no encontrado. Verifica que T3 Code esté instalado."
        }
    }

    public static func timedOut(_ cmd: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Tempo esgotado ao consultar \(cmd)."
        case .english: return "Timed out while querying \(cmd)."
        case .spanish: return "Tiempo agotado al consultar \(cmd)."
        }
    }

    public static func outputTooLarge(_ cmd: String, mb: Int, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Resposta de \(cmd) excedeu o limite seguro de \(mb) MB."
        case .english: return "Output from \(cmd) exceeded the safe \(mb) MB limit."
        case .spanish: return "La respuesta de \(cmd) superó el límite seguro de \(mb) MB."
        }
    }

    public static func t3OfflineDiagnostic(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Servidor local do T3 Code offline. Abra o T3 Code para sincronizar."
        case .english: return "Local T3 Code server is offline. Open T3 Code to sync."
        case .spanish: return "Servidor local de T3 Code sin conexión. Abre T3 Code para sincronizar."
        }
    }

    public static func cliNotSignedIn(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Sessão do CLI não autenticada."
        case .english: return "CLI session is not signed in."
        case .spanish: return "Sesión del CLI no autenticada."
        }
    }

    public static func cliFailedCode(_ exitCode: Int32, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Falha ao consultar limites locais (código \(exitCode))."
        case .english: return "Failed to read local limits (exit code \(exitCode))."
        case .spanish: return "Error al consultar los límites locales (código \(exitCode))."
        }
    }

    public static func agyFallbackNotice(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "T3 Code offline — exibindo dados sob demanda via Antigravity CLI."
        case .english: return "T3 Code offline — showing on-demand data via Antigravity CLI."
        case .spanish: return "T3 Code sin conexión — mostrando datos bajo demanda vía Antigravity CLI."
        }
    }

    public static func skippedAccountsNotice(_ count: Int, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "\(count) conta(s) ignorada(s) por formato inválido."
        case .english: return "Skipped \(count) account(s) with invalid format."
        case .spanish: return "\(count) cuenta(s) omitida(s) por formato inválido."
        }
    }

    public static func parseInvalidJSON(_ detail: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Resposta inválida do CLI: \(detail)"
        case .english: return "Invalid CLI response: \(detail)"
        case .spanish: return "Respuesta inválida del CLI: \(detail)"
        }
    }

    public static func parseMissingField(_ field: String, _ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "Resposta incompleta do CLI (campo '\(field)' ausente)."
        case .english: return "Incomplete CLI response (missing '\(field)' field)."
        case .spanish: return "Respuesta incompleta del CLI (falta el campo '\(field)')."
        }
    }

    public static func parseEmptyOutput(_ l: AppLanguage) -> String {
        switch l {
        case .portuguese: return "O CLI não retornou dados."
        case .english: return "CLI returned empty output."
        case .spanish: return "El CLI no devolvió datos."
        }
    }
}
