import Foundation
import Network

/// Serves bundled assets at a stable origin for Web Workers and local storage.
final class StudioServer {
    static let port: UInt16 = 49321
    static let url = URL(string: "http://localhost:\(port)/")!

    private let root: URL
    private let listener: NWListener
    private let queue = DispatchQueue(label: "com.zhangkeyou.pianopad.studio")

    init(root: URL) throws {
        self.root = root.standardizedFileURL
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: Self.port)!)
        listener = try NWListener(using: parameters)
    }

    func start(onReady: @escaping () -> Void, onFailure: @escaping (String) -> Void) {
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { connection.cancel(); return }
            connection.start(queue: self.queue)
            self.receive(connection, soFar: Data())
        }
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: DispatchQueue.main.async(execute: onReady)
            case .failed(let error): DispatchQueue.main.async { onFailure(error.localizedDescription) }
            default: break
            }
        }
        listener.start(queue: queue)
    }

    deinit { listener.cancel() }

    static func owns(_ url: URL?) -> Bool {
        url?.scheme == "http" && url?.host == Self.url.host && url?.port == Int(port)
    }

    private func receive(_ connection: NWConnection, soFar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8_192) { [weak self] data, _, closed, error in
            guard let self, let data, error == nil else { connection.cancel(); return }
            let request = soFar + data
            if request.count > 16_384 {
                self.send(connection, status: "431 Request Header Fields Too Large")
            } else if let end = request.range(of: Data([13, 10, 13, 10]))?.lowerBound {
                self.respond(connection, to: String(decoding: request[..<end], as: UTF8.self))
            } else if closed {
                connection.cancel()
            } else {
                self.receive(connection, soFar: request)
            }
        }
    }

    private func respond(_ connection: NWConnection, to request: String) {
        let lines = request.components(separatedBy: "\r\n")
        let fields = (lines.first ?? "").split(separator: " ")
        guard fields.count == 3,
              lines.dropFirst().contains(where: { $0.lowercased() == "host: localhost:\(Self.port)" }) else {
            send(connection, status: "400 Bad Request")
            return
        }
        guard fields[0] == "GET" || fields[0] == "HEAD" else {
            send(connection, status: "405 Method Not Allowed")
            return
        }
        let target = String(fields[1]).components(separatedBy: "?")[0]
        guard let path = target.removingPercentEncoding, path.hasPrefix("/"), !path.contains("\0") else {
            send(connection, status: "400 Bad Request")
            return
        }
        let file = root.appendingPathComponent(path == "/" ? "index.html" : String(path.dropFirst())).standardizedFileURL
        guard file.path.hasPrefix(root.path + "/"),
              let info = try? file.resourceValues(forKeys: [.isRegularFileKey]), info.isRegularFile == true,
              let body = try? Data(contentsOf: file, options: .mappedIfSafe) else {
            send(connection, status: "404 Not Found")
            return
        }
        let types = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8",
                     "css": "text/css; charset=utf-8", "svg": "image/svg+xml", "webp": "image/webp",
                     "wav": "audio/wav"]
        send(connection, status: "200 OK", contentType: types[file.pathExtension] ?? "application/octet-stream",
             body: body, headOnly: fields[0] == "HEAD")
    }

    private func send(_ connection: NWConnection, status: String, contentType: String = "text/plain",
                      body: Data = Data(), headOnly: Bool = false) {
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\n"
            + "X-Content-Type-Options: nosniff\r\nCross-Origin-Resource-Policy: same-origin\r\n"
            + "Cache-Control: no-cache\r\nConnection: close\r\n\r\n"
        var response = Data(header.utf8)
        if !headOnly { response.append(body) }
        connection.send(content: response, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
    }
}
