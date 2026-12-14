import AppKit
import CryptoKit

@MainActor final class Frontend {
    private var helper: Process?
    private var stream: FileHandle?
    private var buffer = Data()
    private var last: [Double]?
    private var pid: pid_t?
    private var received = 0.0
    private var ready = false
    var onStatus: ((String)->Void)?
    var status: String {
        if stream == nil { return "私有管道未连接 · 使用辅助功能" }
        return ready ? "私有管道已连接 · 等待对话区" : "正在连接私有管道…"
    }
    var inheritedStream: FileHandle? { stream }

    init() {
        if CommandLine.arguments.contains("--layout-stream") {
            watch(FileHandle.standardInput)
        }
    }

    func launch(_ executable:URL) throws {
        let task = Process()
        let pipe = Pipe()
        let binary = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("LayoutPipe")
        let hash = SHA256.hash(data:try Data(contentsOf:binary)).map { String(format:"%02x",$0) }.joined()
        guard hash == helperDigest else { throw CocoaError(.fileReadCorruptFile) }
        task.executableURL = binary
        task.arguments = [executable.path]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        try task.run()
        helper = task
        watch(pipe.fileHandleForReading)
    }

    private func watch(_ file:FileHandle) {
        stream?.readabilityHandler = nil
        stream = file
        buffer.removeAll()
        last = nil
        ready = false
        pid = nil
        file.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            DispatchQueue.main.async {
                guard let self, self.stream === handle else { return }
                if data.isEmpty {
                    self.stream = nil
                    self.last = nil
                    self.helper = nil
                    self.onStatus?("管道已断开 · 重新以私有管道启动 Codex")
                    return
                }
                guard data.count <= 65536 - self.buffer.count else {
                    self.buffer.removeAll()
                    self.last = nil
                    return
                }
                self.buffer.append(data)
                while let end = self.buffer.firstIndex(of:10) {
                    let line = Data(self.buffer[..<end])
                    self.buffer.removeSubrange(...end)
                    guard let v = try? JSONDecoder().decode([Double].self,from:line),
                          let first = v.first, let id = Int32(exactly:first) else { continue }
                    self.pid = id
                    if v.count == 1 { continue }
                    self.ready = true
                    self.last = v.count == 9 ? Array(v.dropFirst()) : nil
                    self.received = ProcessInfo.processInfo.systemUptime
                }
            }
        }
    }

    func read(_ frame:CGRect, now:Double, owner:pid_t?) -> [Double]? {
        guard let pid, pid == owner, now-received < 0.35, let v=last, v.count==8, v.allSatisfy(\.isFinite),
              abs(v[0]-frame.minX)<4, abs(v[1]-frame.minY)<4, abs(v[2]-frame.width)<4, abs(v[3]-frame.height)<4,
              v[4]>=0, v[5]<=frame.width+1, v[5]-v[4]>=270, abs(v[6])<=frame.width+1,
              abs(v[7])<=frame.width+1 else { return nil }
        return v
    }
}
