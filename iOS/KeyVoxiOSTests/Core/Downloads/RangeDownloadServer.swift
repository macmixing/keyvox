import Foundation
import Network

/// Serves one file to this machine only and honors byte ranges. Its first answer is cut off halfway.
final class RangeDownloadServer: @unchecked Sendable {
    private let content: Data
    private let listener: NWListener
    private let queue = DispatchQueue(label: "RangeDownloadServer")
    private var offsets: [Int] = []

    /// Where each request asked the file to start, in order.
    var requestedOffsets: [Int] {
        queue.sync { offsets }
    }

    init(content: Data) throws {
        self.content = content
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() async throws -> URL {
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: queue)
            receiveRequest(on: connection, received: Data())
        }
        let port = try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port?.rawValue ?? 0)
                case let .failed(error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
        return URL(string: "http://127.0.0.1:\(port)/artifact.bin")!
    }

    func stop() {
        listener.cancel()
    }

    private func receiveRequest(on connection: NWConnection, received: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self, let data else { return }
            let request = received + data
            if request.range(of: Data("\r\n\r\n".utf8)) != nil {
                answer(String(decoding: request, as: UTF8.self), on: connection)
            } else if !isComplete, error == nil {
                receiveRequest(on: connection, received: request)
            }
        }
    }

    private func answer(_ request: String, on connection: NWConnection) {
        let rangeStart = request
            .components(separatedBy: "\r\n")
            .first { $0.lowercased().hasPrefix("range: bytes=") }
            .flatMap { Int($0.dropFirst("range: bytes=".count).prefix { $0.isNumber }) }
        let offset = rangeStart ?? 0
        offsets.append(offset)

        var headers = [
            rangeStart == nil ? "HTTP/1.1 200 OK" : "HTTP/1.1 206 Partial Content",
            "Content-Length: \(content.count - offset)",
            "Accept-Ranges: bytes",
            "ETag: \"1\"",
            "Connection: close",
        ]
        if rangeStart != nil {
            headers.append("Content-Range: bytes \(offset)-\(content.count - 1)/\(content.count)")
        }
        let body = offsets.count == 1 ? content.prefix(content.count / 2) : content.dropFirst(offset)
        connection.send(
            content: Data((headers.joined(separator: "\r\n") + "\r\n\r\n").utf8) + body,
            contentContext: .finalMessage,
            isComplete: true,
            completion: .contentProcessed { _ in connection.cancel() }
        )
    }
}
