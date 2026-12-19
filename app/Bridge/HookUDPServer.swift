import Foundation
import Darwin

/// Zero-overhead loopback UDP listener (127.0.0.1:47831) receiving fire-and-forget
/// lifecycle events from Antigravity's hooks.json. Uses GCD DispatchSourceRead so
/// idle CPU usage is literally 0%.
final class EventServer {
    static let port: UInt16 = 47831
    private var sockFD: Int32 = -1
    private var readSource: DispatchSourceRead?
    private let queue = DispatchQueue(label: "io.prismpet.udp", qos: .utility)
    var onEvent: ((AgentHookEvent) -> Void)?

    func start() {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return }

        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = Self.port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                Darwin.bind(fd, ptr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            close(fd)
            return
        }

        // Non-blocking
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        self.sockFD = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.drainSocket()
        }
        source.setCancelHandler { [fd] in
            close(fd)
        }
        self.readSource = source
        source.resume()
    }

    func stop() {
        readSource?.cancel()
        readSource = nil
        sockFD = -1
    }

    private func drainSocket() {
        var buffer = [UInt8](repeating: 0, count: 16384)
        while true {
            let n = recv(sockFD, &buffer, buffer.count, 0)
            if n <= 0 { break }
            let data = Data(buffer[0..<n])
            if let event = try? JSONDecoder().decode(AgentHookEvent.self, from: data) {
                DispatchQueue.main.async { [weak self] in
                    self?.onEvent?(event)
                }
            }
        }
    }
}
