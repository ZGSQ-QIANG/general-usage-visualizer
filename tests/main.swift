import Foundation
for invalid in ["", " ", "0", "1023", "65536", "-1", "a", "12.4", "localhost:9222"] {
    precondition(FrontendSettings(invalid) == nil)
}
for port in [1024, 9123, 32123, 65535] {
    let config = FrontendSettings(" \(port) ")!
    precondition(config.discovery.absoluteString == "http://127.0.0.1:\(port)/json/list")
    precondition(FrontendSettings.arguments.contains("--remote-debugging-port=0"))
    let listener = "p12\nn127.0.0.1:\(port)\n"
    let fixed = "Codex --remote-debugging-port=\(port)"
    let dynamic = "Codex --remote-debugging-port=0"
    precondition(FrontendSettings.resolve(command:fixed, activePort:nil, listeners:listener)?.port == port)
    precondition(FrontendSettings.resolve(command:dynamic, activePort:String(port), listeners:listener)?.port == port)
    precondition(FrontendSettings.resolve(command:dynamic, activePort:"8888", listeners:listener) == nil)
    precondition(FrontendSettings.resolve(command:"Codex", activePort:String(port), listeners:listener) == nil)
    precondition(FrontendSettings.resolve(command:fixed, activePort:nil, listeners:"n*:\(port)") == nil)
    precondition(config.accepts(URL(string:"ws://127.0.0.1:\(port)/devtools/page/abc")!))
    for wrong in ["ws://127.0.0.1:8888/devtools/page/a","ws://example.org:\(port)/devtools/page/a","ws://127.0.0.1:\(port)/other"] {
        precondition(!config.accepts(URL(string:wrong)!))
    }
}
print("Port validation, discovery, launcher and WebSocket checks passed")

let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: temp) }
precondition(setenv("CODEX_HOME", temp.path, 1) == 0)
let date = DateFormatter()
date.calendar = Calendar(identifier:.gregorian)
date.locale = Locale(identifier:"en_US_POSIX")
date.dateFormat = "yyyy/MM/dd"
let folder = temp.appendingPathComponent("sessions/" + date.string(from:Date()))
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
let file = folder.appendingPathComponent("test.jsonl")
func event(_ kind: String) throws {
    let record = ["type":"event_msg","payload":["type":kind],"timestamp":ISO8601DateFormatter().string(from:Date())] as [String:Any]
    var data = (try? Data(contentsOf:file)) ?? Data()
    data.append(try JSONSerialization.data(withJSONObject:record))
    data.append(10)
    try data.write(to:file)
}
try event("task_started")
for enabled in [false,true] {
    let monitor = QuotaMonitor(executable:temp.appendingPathComponent("no-cli"), sessionsEnabled:enabled)
    var active = false
    monitor.onChange = { active = $0.active }
    monitor.start()
    RunLoop.main.run(until:Date().addingTimeInterval(1.1))
    precondition(active == enabled)
    if enabled {
        try event("task_complete")
        RunLoop.main.run(until:Date().addingTimeInterval(1.1))
        precondition(!active)
    }
    monitor.stop()
}
print("Session opt-out, start and completion checks passed")

import AppKit
let sample = QuotaSnapshot(short: Quota(["usedPercent":25,"resetsAt":1800000000]),
                           week: Quota(["usedPercent":75,"resetsAt":1800100000]))
let shortTip = PawStatus.display(sample, weekly:false)
precondition(shortTip.remaining == 75 && shortTip.tip.contains("75%") && shortTip.tip.contains("25%"))
precondition(shortTip.tip.components(separatedBy:"重置").count == 3)
precondition(PawStatus.display(sample,weekly:true).remaining == 25)
precondition(PawStatus.display(QuotaSnapshot(),weekly:false).remaining == nil)
var lastInk = 0.0
for percent in [0.0,25,75,100] {
    let icon = PawStatus.image(remaining:percent)
    precondition(icon.isTemplate && icon.size == NSSize(width:18,height:18))
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:72,pixelsHigh:72,bitsPerSample:8,
        samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
    icon.draw(in:NSRect(x:0,y:0,width:72,height:72))
    NSGraphicsContext.restoreGraphicsState()
    var ink = 0.0
    for x in 0..<72 {
        for y in 0..<72 { ink += bitmap.colorAt(x:x,y:y)!.alphaComponent }
    }
    precondition(ink > lastInk && bitmap.colorAt(x:36,y:44)!.alphaComponent > 0.9)
    lastInk = ink
}
print("Paw template size, pad, progress coverage, period and tooltip passed")
