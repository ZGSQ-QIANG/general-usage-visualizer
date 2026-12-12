import Foundation

struct FrontendSettings {
    static let key = "allowCodexFrontend"
    let port: Int
    init?(_ input: String) {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.utf8.allSatisfy({ (48...57).contains($0) }),
              let number = Int(value), (1024...65535).contains(number) else { return nil }
        port = number
    }
    static var allowed: Bool { UserDefaults.standard.bool(forKey:key) }
    var discovery: URL { URL(string: "http://127.0.0.1:\(port)/json/list")! }
    static var arguments: [String] {
        ["--remote-debugging-address=127.0.0.1", "--remote-debugging-port=0", "--force-renderer-accessibility"]
    }
    static func resolve(command: String, activePort: String?, listeners: String) -> Self? {
        let args = command.split(whereSeparator: { $0.isWhitespace })
        let prefix = "--remote-debugging-port="
        guard let arg = args.last(where: { $0.hasPrefix(prefix) }) else { return nil }
        let requested = String(arg.dropFirst(prefix.count))
        let number = requested == "0" ? activePort ?? "" : requested
        guard let settings = Self(number),
              listeners.split(separator:"\n").contains(where: { $0 == "n127.0.0.1:\(settings.port)" }) else { return nil }
        return settings
    }
    func accepts(_ url: URL) -> Bool {
        url.scheme == "ws" && url.host == "127.0.0.1" && url.port == port &&
        url.user == nil && url.password == nil && url.path.hasPrefix("/devtools/page/")
    }
}
