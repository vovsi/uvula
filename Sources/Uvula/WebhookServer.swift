import Foundation
import Network

/// Tiny HTTP endpoint on the loopback interface for local services to poke the island.
/// A Docker container reaches it as `http://host.docker.internal:<port>`.
///
/// `POST /morning-news/started` — the Morning News run has started: its progress file is read right away
/// and then every second until the run ends. Optional JSON body `{"progress_file": "<path on this Mac>"}`
/// replaces the file set in Settings.
@MainActor
final class WebhookServer {
    static let shared = WebhookServer()

    nonisolated static let defaultPort: UInt16 = 47813
    nonisolated static let morningStartedPath = "/morning-news/started"

    private nonisolated static let maxRequestSize = 64 * 1024
    private nonisolated static let queue = DispatchQueue(label: "Uvula.WebhookServer")

    private var listener: NWListener?

    func start() {
        guard listener == nil, let port = NWEndpoint.Port(rawValue: AppSettings.webhookPort) else { return }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { connection in
                connection.start(queue: Self.queue)
                Self.receive(on: connection, buffer: Data())
            }
            listener.stateUpdateHandler = { state in
                if case .failed(let error) = state {
                    NSLog("Uvula webhook on port \(port) failed: \(error)")
                }
            }
            listener.start(queue: Self.queue)
            self.listener = listener
        } catch {
            NSLog("Uvula webhook not started: \(error)")
        }
    }

    // MARK: - HTTP

    private struct Request {
        let method: String
        let path: String
        let body: Data
    }

    private nonisolated static func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { data, _, isComplete, error in
            var buffer = buffer
            if let data { buffer.append(data) }
            if let request = parse(buffer) {
                let (status, body) = handle(request)
                respond(on: connection, status: status, body: body)
            } else if error != nil || isComplete || buffer.count > maxRequestSize {
                respond(on: connection, status: "400 Bad Request", body: #"{"ok":false}"#)
            } else {
                receive(on: connection, buffer: buffer)
            }
        }
    }

    /// A whole request (headers and `Content-Length` bytes of body), or nil while more is to come.
    private nonisolated static func parse(_ data: Data) -> Request? {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: data[..<headerEnd.lowerBound], encoding: .utf8)
        else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        let start = lines.first?.split(separator: " ") ?? []
        guard start.count >= 2 else { return nil }
        let length = lines.dropFirst()
            .first { $0.lowercased().hasPrefix("content-length:") }
            .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
        let body = data[headerEnd.upperBound...]
        guard body.count >= length else { return nil }
        let path = String(start[1]).split(separator: "?").first.map(String.init) ?? ""
        return Request(method: String(start[0]).uppercased(), path: path, body: Data(body.prefix(length)))
    }

    private nonisolated static func handle(_ request: Request) -> (status: String, body: String) {
        guard request.path == morningStartedPath else { return ("404 Not Found", #"{"ok":false}"#) }
        guard request.method == "POST" else { return ("405 Method Not Allowed", #"{"ok":false}"#) }
        let json = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any]
        let file = (json?["progress_file"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        DispatchQueue.main.async {
            MainActor.assumeIsolated { MorningProgressStore.shared.runStarted(progressFile: file) }
        }
        return ("200 OK", #"{"ok":true}"#)
    }

    private nonisolated static func respond(on connection: NWConnection, status: String, body: String) {
        let payload = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
