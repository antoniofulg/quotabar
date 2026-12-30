import Darwin
import Foundation

public enum UsageFetchError: Error, LocalizedError, Sendable {
    case binaryNotFound(String)
    case processFailed(command: String, exitCode: Int32, summary: String)
    case timedOut(String)
    case outputTooLarge(String, limitBytes: Int)

    public var isAvailabilityFailure: Bool {
        switch self {
        case .binaryNotFound:
            return true
        case .processFailed(_, _, let summary):
            return summary.localizedCaseInsensitiveContains("offline")
                || summary.localizedCaseInsensitiveContains("not running")
                || summary.localizedCaseInsensitiveContains("connect")
        case .timedOut, .outputTooLarge:
            return false
        }
    }

    public var errorDescription: String? {
        let lang = AppLanguage.resolve()
        switch self {
        case .binaryNotFound(let name):
            return L10n.binaryNotFound(name, lang)
        case .processFailed(_, _, let summary):
            return summary
        case .timedOut(let cmd):
            return L10n.timedOut(cmd, lang)
        case .outputTooLarge(let cmd, let limit):
            let mb = max(1, limit / (1024 * 1024))
            return L10n.outputTooLarge(cmd, mb: mb, lang)
        }
    }
}

public protocol UsageDataProviding: Sendable {
    func fetchLimits(
        sourcePreference: DataSourcePreference,
        allowAgyFallback: Bool
    ) async throws -> UsageLimitsSnapshot
    func fetchWeeklyActivity(days: Int) async throws -> WeeklyActivitySnapshot
}

public extension UsageDataProviding {
    func fetchLimits(allowAgyFallback: Bool = false) async throws -> UsageLimitsSnapshot {
        try await fetchLimits(sourcePreference: .auto, allowAgyFallback: allowAgyFallback)
    }
}

/// Safe, non-blocking subprocess runner with concurrent stdout/stderr draining,
/// strict byte caps, SIGTERM -> SIGKILL escalation, FD cleanup, and Swift concurrency cancellation.
public struct SubprocessRunner: Sendable {
    public struct Limits: Sendable {
        public let maxStdoutBytes: Int
        public let maxStderrBytes: Int
        public let timeoutSeconds: TimeInterval
        public let killGraceSeconds: TimeInterval
        public let inheritedEOFGraceSeconds: TimeInterval

        public init(
            maxStdoutBytes: Int = 4 * 1024 * 1024,
            maxStderrBytes: Int = 64 * 1024,
            timeoutSeconds: TimeInterval = 12.0,
            killGraceSeconds: TimeInterval = 1.5,
            inheritedEOFGraceSeconds: TimeInterval = 0.5
        ) {
            self.maxStdoutBytes = maxStdoutBytes
            self.maxStderrBytes = maxStderrBytes
            self.timeoutSeconds = timeoutSeconds
            self.killGraceSeconds = killGraceSeconds
            self.inheritedEOFGraceSeconds = inheritedEOFGraceSeconds
        }
    }

    public struct Output: Sendable {
        public let stdout: Data
        public let stderr: Data
        public let exitCode: Int32
    }

    private let limits: Limits

    public init(limits: Limits = Limits()) {
        self.limits = limits
    }

    public static func sanitizedEnvironment() -> [String: String] {
        let current = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPaths = "\(home)/.t3/bin:\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

        var env: [String: String] = [
            "HOME": home,
            "PATH": extraPaths,
            "LANG": current["LANG"] ?? "en_US.UTF-8",
            "LC_ALL": current["LC_ALL"] ?? current["LANG"] ?? "en_US.UTF-8"
        ]
        for key in ["USER", "LOGNAME", "TMPDIR", "T3CODE_HOME"] {
            if let value = current[key], !value.isEmpty {
                env[key] = value
            }
        }
        return env
    }

    public func run(
        executable: String,
        arguments: [String],
        environment: [String: String]? = nil
    ) async throws -> Output {
        try Task.checkCancellation()

        let box = ExecutionBox(
            executable: executable,
            arguments: arguments,
            environment: environment ?? Self.sanitizedEnvironment(),
            limits: limits
        )

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                box.start(continuation: continuation)
            }
        } onCancel: {
            box.cancelFromTask()
        }
    }
}

/// Coordinates a single subprocess lifecycle on a dedicated serial queue so
/// stdout/stderr reading, timeout escalation, cancellation, and FD closing never race or deadlock.
private final class ExecutionBox: @unchecked Sendable {
    private let executable: String
    private let arguments: [String]
    private let environment: [String: String]
    private let limits: SubprocessRunner.Limits
    private let queue = DispatchQueue(label: "dev.quotabar.subprocess", qos: .utility)

    private var continuation: CheckedContinuation<SubprocessRunner.Output, Error>?
    private var process: Process?
    private var stdoutSource: DispatchSourceRead?
    private var stderrSource: DispatchSourceRead?
    private var timeoutTimer: DispatchSourceTimer?
    private var killTimer: DispatchSourceTimer?
    private var eofGraceTimer: DispatchSourceTimer?

    private var stdoutFD: Int32 = -1
    private var stderrFD: Int32 = -1
    private var stdoutData = Data()
    private var stderrData = Data()
    private var stdoutClosed = false
    private var stderrClosed = false
    private var stdoutOverflowed = false
    private var processExited = false
    private var exitCode: Int32 = -1
    private var finished = false
    private var cancelledBeforeStart = false
    private var launchedPID: pid_t = 0

    init(
        executable: String,
        arguments: [String],
        environment: [String: String],
        limits: SubprocessRunner.Limits
    ) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.limits = limits
    }

    func start(continuation: CheckedContinuation<SubprocessRunner.Output, Error>) {
        queue.async {
            self.continuation = continuation
            if self.cancelledBeforeStart {
                self.finish(.failure(CancellationError()))
                return
            }
            self.launchOnQueue()
        }
    }

    func cancelFromTask() {
        queue.async {
            if self.continuation == nil {
                self.cancelledBeforeStart = true
                return
            }
            guard !self.finished else { return }
            self.terminateChildAndFinish(with: CancellationError())
        }
    }

    private func launchOnQueue() {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        proc.environment = environment
        proc.standardInput = FileHandle.nullDevice

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        // Set non-blocking mode on both read ends so DispatchSourceRead never blocks.
        let outFD = outPipe.fileHandleForReading.fileDescriptor
        let errFD = errPipe.fileHandleForReading.fileDescriptor
        _ = fcntl(outFD, F_SETFL, fcntl(outFD, F_GETFL) | O_NONBLOCK)
        _ = fcntl(errFD, F_SETFL, fcntl(errFD, F_GETFL) | O_NONBLOCK)
        self.stdoutFD = outFD
        self.stderrFD = errFD
        self.process = proc

        // Install terminationHandler BEFORE running to prevent races with fast exits.
        proc.terminationHandler = { [weak self] finishedProc in
            guard let self else { return }
            self.queue.async {
                self.processExited = true
                self.exitCode = finishedProc.terminationStatus
                self.killTimer?.cancel()
                self.killTimer = nil
                self.checkCompletionOrArmEOFGrace()
            }
        }

        // Start concurrent readers for stdout and stderr.
        self.stdoutSource = makeReader(
            fd: outFD,
            isStdout: true,
            handleToRetain: outPipe.fileHandleForReading
        )
        self.stderrSource = makeReader(
            fd: errFD,
            isStdout: false,
            handleToRetain: errPipe.fileHandleForReading
        )
        self.stdoutSource?.resume()
        self.stderrSource?.resume()

        // Arm timeout timer on the same serial queue.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + limits.timeoutSeconds)
        timer.setEventHandler { [weak self] in
            guard let self, !self.finished else { return }
            let cmd = URL(fileURLWithPath: self.executable).lastPathComponent
            self.terminateChildAndFinish(with: UsageFetchError.timedOut(cmd))
        }
        self.timeoutTimer = timer
        timer.resume()

        do {
            try proc.run()
            self.launchedPID = proc.processIdentifier
            // Close parent's copy of write ends immediately so EOF propagates as soon as child exits.
            try? outPipe.fileHandleForWriting.close()
            try? errPipe.fileHandleForWriting.close()
        } catch {
            try? outPipe.fileHandleForWriting.close()
            try? errPipe.fileHandleForWriting.close()
            self.finish(.failure(error))
        }
    }

    private func makeReader(
        fd: Int32,
        isStdout: Bool,
        handleToRetain: FileHandle
    ) -> DispatchSourceRead {
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            self.drainFD(fd: fd, isStdout: isStdout, source: source)
        }
        source.setCancelHandler {
            // Keep FileHandle alive until source cancels, then close cleanly once.
            try? handleToRetain.close()
        }
        return source
    }

    private func drainFD(fd: Int32, isStdout: Bool, source: DispatchSourceRead) {
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while true {
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count > 0 {
                if isStdout {
                    if !stdoutOverflowed {
                        if stdoutData.count + count > limits.maxStdoutBytes {
                            stdoutOverflowed = true
                            stdoutData.removeAll(keepingCapacity: false)
                            let cmd = URL(fileURLWithPath: executable).lastPathComponent
                            terminateChildAndFinish(
                                with: UsageFetchError.outputTooLarge(cmd, limitBytes: limits.maxStdoutBytes)
                            )
                            return
                        } else {
                            stdoutData.append(contentsOf: buffer[0..<count])
                        }
                    }
                } else {
                    // Always keep draining stderr so child never blocks on a full pipe,
                    // but cap retained bytes to maxStderrBytes.
                    if stderrData.count < limits.maxStderrBytes {
                        let remaining = limits.maxStderrBytes - stderrData.count
                        stderrData.append(contentsOf: buffer[0..<min(count, remaining)])
                    }
                }
            } else if count == 0 {
                // EOF
                if isStdout { stdoutClosed = true } else { stderrClosed = true }
                source.cancel()
                checkCompletionOrArmEOFGrace()
                return
            } else {
                if errno == EAGAIN || errno == EWOULDBLOCK {
                    return
                }
                if errno == EINTR {
                    continue
                }
                if isStdout { stdoutClosed = true } else { stderrClosed = true }
                source.cancel()
                checkCompletionOrArmEOFGrace()
                return
            }
        }
    }

    private func checkCompletionOrArmEOFGrace() {
        guard !finished, processExited else { return }
        if stdoutClosed && stderrClosed {
            let output = SubprocessRunner.Output(
                stdout: stdoutData,
                stderr: stderrData,
                exitCode: exitCode
            )
            finish(.success(output))
            return
        }
        // Guard against grandchild processes holding inherited pipe FDs open after parent exit.
        if eofGraceTimer == nil {
            let grace = DispatchSource.makeTimerSource(queue: queue)
            grace.schedule(deadline: .now() + limits.inheritedEOFGraceSeconds)
            grace.setEventHandler { [weak self] in
                guard let self, !self.finished else { return }
                let output = SubprocessRunner.Output(
                    stdout: self.stdoutData,
                    stderr: self.stderrData,
                    exitCode: self.exitCode
                )
                self.finish(.success(output))
            }
            eofGraceTimer = grace
            grace.resume()
        }
    }

    private func terminateChildAndFinish(with error: Error) {
        if let proc = process, proc.isRunning {
            let pid = launchedPID
            proc.terminate()
            if pid > 0 {
                // Escalate to SIGKILL if the child ignores SIGTERM.
                let killer = DispatchSource.makeTimerSource(queue: queue)
                killer.schedule(deadline: .now() + limits.killGraceSeconds)
                killer.setEventHandler { [weak self] in
                    guard let self else { return }
                    if let p = self.process, p.isRunning, p.processIdentifier == pid {
                        _ = Darwin.kill(pid, SIGKILL)
                    }
                    self.killTimer?.cancel()
                    self.killTimer = nil
                }
                self.killTimer = killer
                killer.resume()
            }
        }
        finish(.failure(error))
    }

    private func finish(_ result: Result<SubprocessRunner.Output, Error>) {
        guard !finished else { return }
        finished = true

        timeoutTimer?.cancel()
        timeoutTimer = nil
        eofGraceTimer?.cancel()
        eofGraceTimer = nil

        if let out = stdoutSource, !out.isCancelled {
            out.cancel()
        }
        if let err = stderrSource, !err.isCancelled {
            err.cancel()
        }
        stdoutSource = nil
        stderrSource = nil

        let cont = continuation
        continuation = nil
        cont?.resume(with: result)
    }
}

public struct CLIUsageService: UsageDataProviding {
    private let runner: SubprocessRunner

    public init(timeoutSeconds: TimeInterval = 12.0) {
        self.runner = SubprocessRunner(
            limits: SubprocessRunner.Limits(timeoutSeconds: timeoutSeconds)
        )
    }

    public static func resolveBinary(_ name: String) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var candidates: [String] = []
        if name == "t3" {
            candidates.append("\(home)/.t3/bin/t3")
        }
        candidates.append(contentsOf: [
            "\(home)/.local/bin/\(name)",
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)"
        ])

        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    public static func sanitizeDiagnostic(_ raw: String, exitCode: Int32, language: AppLanguage = .resolve()) -> String {
        let trimmed = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.localizedCaseInsensitiveContains("not running")
            || trimmed.localizedCaseInsensitiveContains("econnrefused")
            || trimmed.localizedCaseInsensitiveContains("connect")
            || trimmed.localizedCaseInsensitiveContains("server") {
            return L10n.t3OfflineDiagnostic(language)
        }
        if trimmed.localizedCaseInsensitiveContains("sign in")
            || trimmed.localizedCaseInsensitiveContains("login") {
            return L10n.cliNotSignedIn(language)
        }
        if trimmed.isEmpty {
            return L10n.cliFailedCode(exitCode, language)
        }
        let maxLen = 160
        if trimmed.count > maxLen {
            return String(trimmed.prefix(maxLen)) + "…"
        }
        return trimmed
    }

    public func fetchLimits(
        sourcePreference: DataSourcePreference = .auto,
        allowAgyFallback: Bool = false
    ) async throws -> UsageLimitsSnapshot {
        switch sourcePreference {
        case .standalone:
            return try await fetchStandaloneLimits(includeAgyCLI: allowAgyFallback, t3OfflineFallback: false)

        case .t3Only:
            return try await fetchT3LimitsOnly()

        case .auto:
            do {
                return try await fetchT3LimitsOnly()
            } catch is CancellationError {
                throw CancellationError()
            } catch let fetchError as UsageFetchError where fetchError.isAvailabilityFailure {
                // T3 Code is not installed or offline: gracefully fall back to passive local providers
                // (Claude statusline snapshots + Codex local sessions + opt-in Antigravity CLI).
                if let standalone = try? await fetchStandaloneLimits(
                    includeAgyCLI: allowAgyFallback,
                    t3OfflineFallback: true
                ) {
                    return standalone
                }
                throw fetchError
            } catch {
                throw error
            }
        }
    }

    private func fetchT3LimitsOnly() async throws -> UsageLimitsSnapshot {
        guard let t3Path = Self.resolveBinary("t3") else {
            throw UsageFetchError.binaryNotFound("t3")
        }
        let output = try await runner.run(executable: t3Path, arguments: ["usage", "limits"])
        guard output.exitCode == 0 else {
            let stderrText = String(data: output.stderr, encoding: .utf8) ?? ""
            throw UsageFetchError.processFailed(
                command: "t3",
                exitCode: output.exitCode,
                summary: Self.sanitizeDiagnostic(stderrText, exitCode: output.exitCode)
            )
        }
        return try T3LimitsParser.parse(data: output.stdout)
    }

    private func fetchStandaloneLimits(
        includeAgyCLI: Bool,
        t3OfflineFallback: Bool
    ) async throws -> UsageLimitsSnapshot {
        try Task.checkCancellation()

        // Passive local disk reads (zero network, zero credentials)
        var accounts: [AccountUsage] = StandaloneLocalReader.readClaudeSnapshots()
        if let codex = StandaloneLocalReader.readLatestCodexAccount() {
            accounts.append(codex)
        }

        var usedAgy = false
        if includeAgyCLI, let agyAccount = await fetchAgyFallback() {
            accounts.append(agyAccount)
            usedAgy = true
        }

        guard !accounts.isEmpty else {
            throw UsageFetchError.processFailed(
                command: "standalone",
                exitCode: 1,
                summary: L10n.standaloneNoSourcesError(.resolve())
            )
        }

        let source: DataSourceKind
        if usedAgy && accounts.count == 1 {
            source = .agyCLI
        } else {
            source = .standalone
        }

        var notices: [String] = []
        if t3OfflineFallback {
            notices.append(
                usedAgy && accounts.count == 1
                    ? L10n.agyFallbackNotice(.resolve())
                    : L10n.standaloneFallbackNotice(.resolve())
            )
        }

        return UsageLimitsSnapshot(
            readAt: Date(),
            cached: false,
            source: source,
            accounts: accounts,
            notices: notices
        )
    }

    public func fetchWeeklyActivity(days: Int = 7) async throws -> WeeklyActivitySnapshot {
        guard let t3Path = Self.resolveBinary("t3") else {
            throw UsageFetchError.binaryNotFound("t3")
        }
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let untilDay = QuotaFormatter.utcDayString(for: now)
        let sinceDate = calendar.date(byAdding: .day, value: -(max(days - 1, 0)), to: now) ?? now
        let sinceDay = QuotaFormatter.utcDayString(for: sinceDate)

        let output = try await runner.run(
            executable: t3Path,
            arguments: ["usage", "tokens", "--since", sinceDay, "--until", untilDay]
        )
        guard output.exitCode == 0 else {
            let stderrText = String(data: output.stderr, encoding: .utf8) ?? ""
            throw UsageFetchError.processFailed(
                command: "t3",
                exitCode: output.exitCode,
                summary: Self.sanitizeDiagnostic(stderrText, exitCode: output.exitCode)
            )
        }
        return try T3TokensParser.parse(data: output.stdout, fallbackNow: now)
    }

    private func fetchAgyFallback() async -> AccountUsage? {
        guard !Task.isCancelled, let agyPath = Self.resolveBinary("agy") else { return nil }
        guard let output = try? await runner.run(executable: agyPath, arguments: ["usage", "--json"]),
              output.exitCode == 0 else {
            return nil
        }
        return AgyUsageParser.parse(data: output.stdout)
    }
}
