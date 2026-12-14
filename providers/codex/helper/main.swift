import Foundation
import Darwin

// Keep both CDP descriptors open until Codex exits. Electron may quit on EOF.
signal(SIGPIPE, SIG_IGN)
guard CommandLine.arguments.count == 2 else { exit(2) }
let executable = URL(fileURLWithPath:CommandLine.arguments[1]).resolvingSymlinksInPath()
let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
guard Trust.host(app), Bundle(url:app)?.executableURL?.resolvingSymlinksInPath() == executable else { exit(3) }
let child = Process()
let input = Pipe(), output = Pipe()
child.executableURL = URL(fileURLWithPath:"/bin/sh")
child.arguments = ["-c", "exec 3<&0 4>&1 </dev/null >/dev/null; exec \"$1\" --remote-debugging-pipe --force-renderer-accessibility", "launch", executable.path]
child.standardInput = input
child.standardOutput = output
child.standardError = FileHandle.nullDevice
try child.run()
let pid = child.processIdentifier
var connected = true
var session: String?
var buffer = Data()
var request = 0
var deadline = 0.0
var nextDiscovery = 0.0
var pending = ""
let clock = ProcessInfo.processInfo
func publish(_ values: [Double]) {
    guard connected else { return }
    guard var line = try? JSONEncoder().encode([Double(pid)] + values) else { return }
    line.append(10)
    do { try FileHandle.standardOutput.write(contentsOf:line) }
    catch { connected = false }
}
func send(_ method:String, _ params:[String:Any] = [:], to target:String? = nil) {
    guard ["Target.getTargets","Target.attachToTarget","Runtime.evaluate"].contains(method) else { return }
    request += 1
    var message:[String:Any] = ["id":request,"method":method,"params":params]
    if let target { message["sessionId"] = target }
    guard var data = try? JSONSerialization.data(withJSONObject:message) else { return }
    data.append(0)
    pending = method
    deadline = clock.systemUptime + 2
    do { try input.fileHandleForWriting.write(contentsOf:data) }
    catch { connected = false }
}
func receive(_ packet:Data) {
    guard let obj = try? JSONSerialization.jsonObject(with:packet) as? [String:Any] else { return }
    if obj["method"] as? String == "Target.detachedFromTarget",
       let params = obj["params"] as? [String:Any], params["sessionId"] as? String == session {
        session = nil
    }
    guard obj["id"] as? Int == request, !pending.isEmpty else { return }
    let method = pending
    pending = ""
    let result = obj["result"] as? [String:Any]
    switch method {
    case "Target.getTargets":
        let pages = result?["targetInfos"] as? [[String:Any]] ?? []
        let page = pages.first { item in
            let url = item["url"] as? String ?? ""
            return item["type"] as? String == "page" && Trust.page(url)
        }
        if let id = page?["targetId"] as? String {
            send("Target.attachToTarget", ["targetId":id,"flatten":true])
        }
    case "Target.attachToTarget":
        session = result?["sessionId"] as? String
    case "Runtime.evaluate":
        if result == nil { session = nil }
        let value = (result?["result"] as? [String:Any])?["value"] as? [Double]
        if let value, value.count == 8, value.allSatisfy(\.isFinite) { publish(value) }
        else { publish([1]) }
    default: break
    }
}
let reader = output.fileHandleForReading
var lastStatus = 0.0
var nextFrame = 0.0
while child.isRunning && connected {
    let now = clock.systemUptime
    if !pending.isEmpty && now > deadline { pending = "" }
    if pending.isEmpty {
        if let session, now >= nextFrame {
            nextFrame = now + 0.08
            send("Runtime.evaluate",["expression":script,"returnByValue":true],to:session)
        } else if session == nil && now >= nextDiscovery {
            nextDiscovery = now + 0.6
            send("Target.getTargets")
        }
    }
    if now-lastStatus > 1 {
        publish([])
        lastStatus = now
    }
    var fd = pollfd(fd:reader.fileDescriptor,events:Int16(POLLIN),revents:0)
    if poll(&fd,1,20) > 0 {
        let bytes = reader.availableData
        if bytes.isEmpty { break }
        guard bytes.count <= 2_097_152 - buffer.count else { break }
        buffer.append(bytes)
        while let end = buffer.firstIndex(of:0) {
            receive(Data(buffer[..<end]))
            buffer.removeSubrange(...end)
        }
    }
}
if child.isRunning {
    // The companion quit. Drain outstanding replies without issuing more requests.
    while !reader.availableData.isEmpty {}
}
child.waitUntilExit()
