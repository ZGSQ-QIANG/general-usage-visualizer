import AppKit

// Read geometry only. Never install scripts or change the host document.
@MainActor final class Frontend {
    let settings: FrontendSettings
    private let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    init(_ settings: FrontendSettings) { self.settings = settings }
    func stop() {
        timeout?.cancel()
        socket?.cancel()
        session.invalidateAndCancel()
    }
    private let expression = Bundle.main.url(forResource:"pane", withExtension:"js").flatMap { try? String(contentsOf:$0) }
    private var socket: URLSessionWebSocketTask?
    private var next = 0.0
    private var busy = false
    private var last: [Double]?
    private var received = 0.0
    private var request = 0
    private var timeout: Task<Void,Never>?
    func read(_ frame: CGRect, now: Double) -> [Double]? {
        if !busy && now >= next, let expression {
            busy = true
            next = now + 0.08
            Task {
                defer { busy = false; timeout?.cancel() }
                do {
                    if socket == nil {
                        var query = URLRequest(url: settings.discovery)
                        query.timeoutInterval = 1
                        let (data,_) = try await session.data(for:query)
                        let pages = try JSONSerialization.jsonObject(with:data) as? [[String:Any]] ?? []
                        guard let page = pages.first(where: {
                            let url = $0["url"] as? String ?? ""
                            return $0["type"] as? String == "page" && (url.hasPrefix("app://") || url.hasPrefix("codex://") || url.hasPrefix("file://"))
                        }), let raw = page["webSocketDebuggerUrl"] as? String,
                        let url = URL(string:raw), settings.accepts(url) else { throw URLError(.badURL) }
                        socket = session.webSocketTask(with:url)
                        socket?.resume()
                    }
                    guard let ws = socket else { return }
                    timeout = Task {
                        do { try await Task.sleep(nanoseconds: 1_000_000_000); ws.cancel() } catch {}
                    }
                    request += 1
                    let payload:[String:Any] = ["id":request,"method":"Runtime.evaluate","params":["expression":expression,"returnByValue":true]]
                    try await ws.send(.string(String(decoding:try JSONSerialization.data(withJSONObject:payload),as:UTF8.self)))
                    while true {
                        guard case .string(let s) = try await ws.receive(),
                              let msg = try JSONSerialization.jsonObject(with:Data(s.utf8)) as? [String:Any],
                              msg["id"] as? Int == request else { continue }
                        let result = msg["result"] as? [String:Any]
                        last = (result?["result"] as? [String:Any])?["value"] as? [Double]
                        received = ProcessInfo.processInfo.systemUptime
                        break
                    }
                } catch {
                    socket?.cancel(); socket=nil; last=nil
                    next = ProcessInfo.processInfo.systemUptime + 2
                }
            }
        }
        guard now-received < 0.35, let v=last, v.count==8, v.allSatisfy(\.isFinite),
              abs(v[0]-frame.minX)<4, abs(v[1]-frame.minY)<4, abs(v[2]-frame.width)<4, abs(v[3]-frame.height)<4,
              v[4]>=0, v[5]<=frame.width+1, v[5]-v[4]>=270 else { return nil }
        return v
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
