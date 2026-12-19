import Foundation
import CoreServices

struct Quota: Codable, Equatable {
    let used: Double
    let reset: Double?
    let minutes: Int?

    init?(_ object: Any, preservingResetFrom previous: Quota? = nil) {
        guard let value = object as? [String: Any],
              let used = (value["usedPercent"] ?? value["used_percent"]) as? NSNumber,
              used.doubleValue.isFinite else { return nil }
        self.used = max(0, min(100, used.doubleValue))
        minutes = ((value["windowDurationMins"] ?? value["window_minutes"]) as? NSNumber)?.intValue
        if let seconds = ((value["resetsAt"] ?? value["resets_at"]) as? NSNumber)?.doubleValue {
            reset = seconds > 1e12 ? seconds / 1000 : seconds
        } else if let seconds = ((value["resetsInSeconds"] ?? value["resets_in_seconds"]) as? NSNumber)?.doubleValue {
            reset = Date().timeIntervalSince1970 + seconds
        } else {
            reset = previous?.reset
        }
    }
}

struct QuotaSnapshot: Codable {
    var short: Quota?
    var week: Quota?
    var source = "waiting"
    var active = false
}

final class QuotaMonitor {
    var onChange: ((QuotaSnapshot) -> Void)?
    private let executable: URL
    private let logReader = SessionQuotaReader()
    private let queue = DispatchQueue(label: "usage.sessions")
    private var timer: Timer?
    private var child: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var buffer = Data()
    private var snapshot = QuotaSnapshot()
    private var latestEvent: TimeInterval = 0
    private var lastRequest: TimeInterval = 0
    private var pendingSince: TimeInterval?
    private var restartAfter: TimeInterval = 0
    private var initialized = false
    private var stopped = true
    private var scanning = false
    private var scanAgain = false
    private var events: FSEventStreamRef?

    private let sessionsEnabled: Bool
    init(executable: URL, sessionsEnabled: Bool) {
        self.executable = executable
        self.sessionsEnabled = sessionsEnabled
    }

    func start() {
        stopped = false
        if sessionsEnabled { watchSessions() }
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in self?.tick() }
    }

    func stop() {
        stopped = true
        timer?.invalidate()
        if let events {
            FSEventStreamStop(events)
            FSEventStreamInvalidate(events)
            FSEventStreamRelease(events)
            self.events = nil
        }
        disconnect()
    }

    private func tick() {
        guard !stopped else { return }
        let now = Date().timeIntervalSince1970
        if let pendingSince, now - pendingSince > 12 { disconnect() }
        if child == nil, now >= restartAfter { connect() }
        if initialized, pendingSince == nil, now - lastRequest >= 15 { requestSnapshot() }
        scanSessions()
    }

    private func watchSessions() {
        var context = FSEventStreamContext(version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let monitor = Unmanaged<QuotaMonitor>.fromOpaque(info).takeUnretainedValue()
            monitor.scanSessions()
        }
        guard let stream = FSEventStreamCreate(nil, callback, &context,
                    [SessionQuotaReader.directory.path] as CFArray,
                    FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.05,
                    FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer)) else { return }
        FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
        if FSEventStreamStart(stream) {
            events = stream
        } else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }

    private func scanSessions() {
        guard sessionsEnabled, !stopped else { return }
        if scanning {
            scanAgain = true
            return
        }
        scanning = true
        queue.async { [weak self] in
            guard let self else { return }
            let result = self.logReader.latest()
            DispatchQueue.main.async {
                self.scanning = false
                guard !self.stopped else { return }
                let wasActive = self.snapshot.active
                self.snapshot.active = result.active
                if let (value, timestamp) = result.quota, timestamp > self.latestEvent {
                    self.accept(value, at: timestamp, source: "session")
                }
                if result.active != wasActive {
                    self.onChange?(self.snapshot)
                    if wasActive && !result.active && self.initialized && self.pendingSince == nil {
                        self.requestSnapshot()
                    }
                }
                if self.scanAgain {
                    self.scanAgain = false
                    self.scanSessions()
                }
            }
        }
    }

    private func connect() {
        let process = Process()
        let stdin = Pipe()
        let stdout = Pipe()
        process.executableURL = executable
        process.arguments = ["app-server"]
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            restartAfter = Date().timeIntervalSince1970 + 10
            return
        }
        child = process
        input = stdin.fileHandleForWriting
        output = stdout.fileHandleForReading
        output?.readabilityHandler = { [weak self, weak process] handle in
            let data = handle.availableData
            DispatchQueue.main.async {
                guard let self, let process, self.child === process else { return }
                if data.isEmpty { self.disconnect() } else { self.receive(data) }
            }
        }
        process.terminationHandler = { [weak self] process in
            DispatchQueue.main.async {
                guard let self, self.child === process else { return }
                self.disconnect()
            }
        }
        pendingSince = Date().timeIntervalSince1970
        send(["id": 1, "method": "initialize", "params": ["clientInfo": [
            "name": "general-usage-visualizer", "title": "Codex Usage Visualizer", "version": "0.1.0"
        ]]])
    }

    private func disconnect() {
        let process = child
        child = nil
        output?.readabilityHandler = nil
        try? input?.close()
        try? output?.close()
        input = nil
        output = nil
        if process?.isRunning == true { process?.terminate() }
        initialized = false
        pendingSince = nil
        buffer.removeAll()
        restartAfter = Date().timeIntervalSince1970 + 5
    }

    private func send(_ message: [String: Any]) {
        guard var data = try? JSONSerialization.data(withJSONObject: message) else { return }
        data.append(10)
        do { try input?.write(contentsOf: data) } catch { disconnect() }
    }

    private func requestSnapshot() {
        lastRequest = Date().timeIntervalSince1970
        pendingSince = lastRequest
        send(["id": 2, "method": "account/rateLimits/read"])
    }

    private func receive(_ data: Data) {
        guard data.count <= 4_194_304 - buffer.count else { disconnect(); return }
        buffer.append(data)
        while let end = buffer.firstIndex(of: 10) {
            let line = Data(buffer[..<end])
            buffer.removeSubrange(...end)
            guard let message = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
            let method = message["method"] as? String
            let id = message["id"] as? Int
            if method == "account/rateLimits/updated", let params = message["params"] as? [String: Any] {
                accept(params, at: Date().timeIntervalSince1970, source: "push")
            } else if method == nil, id == 1, message["result"] != nil {
                initialized = true
                send(["method": "initialized"])
                requestSnapshot()
            } else if method == nil, id == 2 {
                pendingSince = nil
                if latestEvent <= lastRequest, let result = message["result"] as? [String: Any] {
                    accept(result, at: lastRequest, source: "read")
                }
            } else if let method, let id = message["id"] {
                send(["id": id, "error": ["code": -32601, "message": "Unsupported request: " + method]])
            }
        }
        if buffer.count > 4_000_000 { disconnect() }
    }

    private func accept(_ raw: [String: Any], at: TimeInterval, source: String) {
        let limits = ((raw["rateLimits"] ?? raw["rate_limits"]) as? [String: Any]) ?? raw
        var accepted = false
        for key in ["primary", "secondary"] {
            guard let value = limits[key], let quota = Quota(value) else { continue }
            if quota.minutes == 300 || (quota.minutes == nil && key == "primary") {
                snapshot.short = Quota(value, preservingResetFrom: snapshot.short)
                accepted = true
            } else if quota.minutes == 10080 || (quota.minutes == nil && key == "secondary") {
                snapshot.week = Quota(value, preservingResetFrom: snapshot.week)
                accepted = true
            }
        }
        guard accepted else { return }
        latestEvent = at
        snapshot.source = source
        onChange?(snapshot)
    }
}

// Desktop and companion may use separate App Server processes. Read only quota
// events from recently changed local session files, with no transcript output.
private final class SessionQuotaReader {
    private let fm = FileManager.default
    private struct SessionState {
        var modification: Date
        var size: UInt64
        var running: Bool
        var skipping: Bool
    }

    private var sessions: [URL: SessionState] = [:]
    private let iso = ISO8601DateFormatter()
    private let basicISO = ISO8601DateFormatter()

    init() {
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    static var directory: URL {
        let configured = ProcessInfo.processInfo.environment["CODEX_HOME"]
        return (configured.map { URL(fileURLWithPath: $0) } ??
                FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")).appendingPathComponent("sessions")
    }

    func latest() -> (quota: ([String: Any], TimeInterval)?, active: Bool) {
        let root = Self.directory
        let now = Date()
        // Codex appends to the original rollout even when a conversation is
        // resumed days later. Use the file's modification time for recency.
        let directoryKeys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        var directories = [root]
        for _ in 0..<3 {
            directories = directories.flatMap { parent in
                ((try? fm.contentsOfDirectory(at:parent,
                    includingPropertiesForKeys:Array(directoryKeys), options:[.skipsHiddenFiles])) ?? []).filter { entry in
                    guard let values = try? entry.resourceValues(forKeys:directoryKeys) else { return false }
                    return values.isDirectory == true && values.isSymbolicLink != true
                }
            }
        }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        var newest: ([String: Any], TimeInterval)?
        var liveFiles = Set<URL>()
        for directory in Set(directories) {
            guard directory.resolvingSymlinksInPath().path == directory.standardizedFileURL.path else { continue }
            for file in (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))) ?? [] {
                guard file.pathExtension == "jsonl",
                      let info = try? file.resourceValues(forKeys: keys),
                      info.isRegularFile == true, let modified = info.contentModificationDate,
                      now.timeIntervalSince(modified) < 3600 else { continue }
                liveFiles.insert(file)
                let previous = sessions[file]
                guard previous?.modification != modified else { continue }
                let fd = open(file.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
                guard fd >= 0 else { continue }
                let handle = FileHandle(fileDescriptor:fd, closeOnDealloc:true)
                var metadata = stat()
                guard fstat(fd, &metadata) == 0, metadata.st_uid == getuid(),
                      metadata.st_mode & S_IFMT == S_IFREG, metadata.st_nlink == 1 else {
                    try? handle.close()
                    continue
                }
                defer { try? handle.close() }
                guard let size = try? handle.seekToEnd() else { continue }

                // Never discard a known turn when compaction or media adds a large record.
                let limit: UInt64 = 2_097_152
                let prior = previous.flatMap { $0.size <= size ? $0 : nil }
                var offset = prior?.size ?? (size > limit ? size - limit : 0)
                var running = prior?.running ?? false
                var skipping = prior?.skipping ?? false
                // Limit work per poll. Resume unread chunks even if mtime stays unchanged.
                var pending = false
                for _ in 0..<8 where offset < size {
                    guard (try? handle.seek(toOffset:offset)) != nil,
                          let data = try? handle.read(upToCount:Int(min(limit,size-offset))),
                          !data.isEmpty else { pending = true; break }
                    if skipping {
                        if let newline = data.firstIndex(of:10) {
                            offset += UInt64(newline + 1)
                            skipping = false
                        } else { offset += UInt64(data.count) }
                        pending = offset < size
                        continue
                    }
                    guard let newline = data.lastIndex(of:10) else {
                        // Retry partial lines on append. Skip oversized payloads until their newline.
                        if UInt64(data.count) == limit {
                            skipping = true
                            offset += limit
                            pending = offset < size
                            continue
                        }
                        pending = false
                        break
                    }
                    let committedEnd = newline + 1
                    offset += UInt64(committedEnd)
                    pending = offset < size
                    for line in data.prefix(committedEnd).split(separator: 10).reversed() {
                        guard line.range(of: Self.quotaMarker) != nil,
                              let event = Self.event(line), event.payload["type"] as? String == "token_count",
                              let limits = event.payload["rate_limits"] as? [String: Any],
                              let date = iso.date(from: event.timestamp) ?? basicISO.date(from: event.timestamp) else { continue }
                        let t = date.timeIntervalSince1970
                        if t > (newest?.1 ?? 0) { newest = (limits, t) }
                        break
                    }
                    for line in data.prefix(committedEnd).split(separator: 10).reversed() {
                        guard Self.lifecycleMarkers.contains(where: { line.range(of: $0) != nil }),
                              let event = Self.event(line),
                              let kind = event.payload["type"] as? String,
                              Self.lifecycleKinds.contains(kind) else { continue }
                        running = kind == "task_started"
                        break
                    }
                }
                sessions[file] = SessionState(modification: pending ? .distantPast : modified,
                                              size:offset, running:running, skipping:skipping)
            }
        }
        sessions = sessions.filter { liveFiles.contains($0.key) }
        return (newest, sessions.values.contains { $0.running })
    }

    private static let quotaMarker = Data("rate_limits".utf8)
    private static let lifecycleKinds: Set<String> = ["task_started", "task_complete", "turn_aborted"]
    private static let lifecycleMarkers = lifecycleKinds.map { Data($0.utf8) }

    private static func event(_ line: Data.SubSequence) -> (payload: [String: Any], timestamp: String)? {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
              object["type"] as? String == "event_msg",
              let payload = object["payload"] as? [String: Any],
              let timestamp = object["timestamp"] as? String else { return nil }
        return (payload, timestamp)
    }
}
