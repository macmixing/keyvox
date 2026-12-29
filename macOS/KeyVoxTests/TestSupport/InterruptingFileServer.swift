import Foundation
import Network

/// Serves one file on the loopback interface and honours range requests. The first reply stops in
/// the middle and stays open until the client or `disconnect()` ends it.
nonisolated final class InterruptingFileServer: @unchecked Sendable {
    private let payload: Data
    private let firstReplyByteCount: Int
    private let queue = DispatchQueue(label: "InterruptingFileServer")
    private let listener: NWListener
    private var connections: [NWConnection] = []
    private var offsets: [Int?] = []

    /// Where each request asked to start, or `nil` for the whole file.
    var requestedOffsets: [Int?] { queue.sync { offsets } }

    init(payload: Data, firstReplyByteCount: Int) throws {
        self.payload = payload
        self.firstReplyByteCount = firstReplyByteCount
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() async throws -> URL {
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            self.connections.append(connection)
            connection.start(queue: self.queue)
            self.receiveRequest(on: connection, after: Data())
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume()
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
        guard let port = listener.port, let url = URL(string: "http://127.0.0.1:\(port.rawValue)/model.bin") else {
            throw URLError(.badURL)
        }
        return url
    }

    func disconnect() {
        queue.sync { connections.forEach { $0.cancel() } }
    }

    func stop() {
        listener.cancel()
        disconnect()
    }

    private func receiveRequest(on connection: NWConnection, after received: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            let request = received + (data ?? Data())
            if request.range(of: Data("\r\n\r\n".utf8)) != nil {
                self.reply(to: String(decoding: request, as: UTF8.self), on: connection)
            } else if error == nil, !isComplete {
                self.receiveRequest(on: connection, after: request)
            }
        }
    }

    private func reply(to request: String, on connection: NWConnection) {
        let offset = request.components(separatedBy: "\r\n")
            .first { $0.lowercased().hasPrefix("range:") }
            .flatMap { Int($0.filter(\.isNumber)) }
        offsets.append(offset)

        let body = payload.dropFirst(offset ?? 0)
        var head = "HTTP/1.1 \(offset == nil ? "200 OK" : "206 Partial Content")\r\nContent-Length: \(body.count)\r\n"
        if let offset {
            head += "Content-Range: bytes \(offset)-\(payload.count - 1)/\(payload.count)\r\n"
        }
        head += "Connection: close\r\n\r\n"

        let isInterrupted = offsets.count == 1
        let sentBody = isInterrupted ? body.prefix(firstReplyByteCount) : body
        connection.send(
            content: Data(head.utf8) + sentBody,
            contentContext: isInterrupted ? .defaultMessage : .finalMessage,
            isComplete: !isInterrupted,
            completion: .idempotent
        )
    }
}
