import Foundation
import Security

enum Trust {
    static let team = "2DC432GLL2"
    static func valid(_ url: URL, identifier: String) -> Bool {
        let rule = "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\""
        var requirement: SecRequirement?
        var code: SecStaticCode?
        guard SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
              let requirement,
              SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess,
              let code else { return false }
        return SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess
    }

    static func host(_ url: URL) -> Bool {
        valid(url, identifier:"com.openai.codex")
    }

    static func page(_ text: String) -> Bool {
        guard let url = URL(string:text), url.scheme == "app", url.host == "-",
              url.port == nil, url.user == nil, url.password == nil else { return false }
        return true
    }
}
