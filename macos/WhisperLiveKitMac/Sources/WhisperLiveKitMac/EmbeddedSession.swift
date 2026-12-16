import DesktopBridge
import Foundation

/// The audio tap never waits on Python. Only the bounded PCM queue crosses threads.
final class EmbeddedSession: @unchecked Sendable {
    static let available = wlk_embedded()
    private static let worker = DispatchQueue(label: "org.whisperlivekit.inference", qos: .userInitiated)
    private let lock = NSLock()
    private var pcm = Data()
    private var finished = false
    private var overflow = false
    private let events = AsyncThrowingStream<ServerMessage, Error>.makeStream()

    func append(_ data: Data) {
        lock.withLock {
            guard !finished && !overflow else { return }
            if pcm.count + data.count > 320_000 {
                overflow = true
            } else {
                pcm.append(data)
            }
        }
    }

    func finish() {
        lock.withLock { finished = true }
    }

    func read(_ buffer: UnsafeMutablePointer<UInt8>, capacity: Int) -> Int32 {
        lock.withLock {
            if overflow { return -2 }
            if pcm.isEmpty { return finished ? -1 : 0 }
            let count = min(pcm.count, capacity)
            pcm.copyBytes(to: buffer, count: count)
            pcm.removeFirst(count)
            return Int32(count)
        }
    }

    func start(model: String, language: String) throws -> AsyncThrowingStream<ServerMessage, Error> {
        let data = try JSONEncoder().encode(["model": model, "language": language])
        let options = String(decoding: data, as: UTF8.self)
        let home = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/python").path
        Self.worker.async { [self] in
            let context = Unmanaged.passUnretained(self).toOpaque()
            let success = wlk_run(home, options, context, { context, buffer, size in
                let session = Unmanaged<EmbeddedSession>.fromOpaque(context!).takeUnretainedValue()
                return session.read(buffer!, capacity: Int(size))
            }, { context, json in
                let session = Unmanaged<EmbeddedSession>.fromOpaque(context!).takeUnretainedValue()
                do {
                    let payload = Data(String(cString: json!).utf8)
                    session.events.continuation.yield(try ServerMessage.decode(from: payload))
                } catch {
                    session.events.continuation.finish(throwing: error)
                    session.finish()
                }
            })
            if success {
                events.continuation.finish()
            } else {
                events.continuation.finish(throwing: CocoaError(.executableLoad))
            }
        }
        return events.stream
    }
}
