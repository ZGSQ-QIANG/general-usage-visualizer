import Foundation

enum PortDiscovery {
    private static func output(_ path: String, _ args: [String]) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath:path)
        process.arguments = args
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(data:data, encoding:.utf8) : nil
    }

    // Only inspect the selected Codex main process. Never try arbitrary local ports.
    static func find(pid: pid_t) -> FrontendSettings? {
        guard pid > 0, let command = output("/bin/ps", ["-ww","-p",String(pid),"-o","command="]),
              command.contains("--remote-debugging-port=") else { return nil }
        var active: String?
        if command.contains("--remote-debugging-port=0") {
            var folder = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Codex")
            if let flag = command.range(of:"--user-data-dir=") {
                let path = command[flag.upperBound...].components(separatedBy:" --")[0]
                    .trimmingCharacters(in:.whitespacesAndNewlines)
                guard path.hasPrefix("/") else { return nil }
                folder = URL(fileURLWithPath:path)
            }
            let file = folder.appendingPathComponent("DevToolsActivePort")
            guard let data = try? String(contentsOf:file,encoding:.utf8) else { return nil }
            active = data.components(separatedBy:.newlines).first
        }
        guard let listeners = output("/usr/sbin/lsof", ["-nP","-a","-p",String(pid),"-i4TCP","-sTCP:LISTEN","-Fn"]) else { return nil }
        return FrontendSettings.resolve(command:command, activePort:active, listeners:listeners)
    }
}
