import DesktopBridge
import Foundation

/// The sender and the currently published frame are owned by one serial queue.
final class NDISender: @unchecked Sendable {
    private let queue = DispatchQueue(label: "org.whisperlivekit.ndi", qos: .userInitiated)
    private var handle: OpaquePointer?
    private var timer: DispatchSourceTimer?
    private var pixels = Data()

    private static var libraries: [String] {
        let env = ProcessInfo.processInfo.environment
        let dirs = [env["NDI_RUNTIME_DIR_V6"], env["NDI_RUNTIME_DIR_V5"],
                    "/usr/local/lib", "/Library/NDI SDK for Apple/lib/macOS", "/opt/homebrew/lib"]
        return dirs.compactMap { $0 }.flatMap { dir in
            ["libndi.dylib", "libndi.6.dylib", "libndi.5.dylib"].map { dir + "/" + $0 }
        }
    }

    func start(name: String, frame: SubtitleFrame, status: @escaping @Sendable (Int?) -> Void) {
        queue.async { [self] in
            for library in Self.libraries {
                if let sender = wlk_ndi_open(library, name) {
                    handle = sender
                    break
                }
            }
            guard handle != nil else { status(nil); return }
            pixels = frame.bgra
            let clock = DispatchSource.makeTimerSource(queue: queue)
            var tick = 0
            clock.setEventHandler { [weak self] in
                guard let self, let handle = self.handle else { return }
                self.pixels.withUnsafeBytes { raw in
                    wlk_ndi_send(handle, raw.bindMemory(to: UInt8.self).baseAddress,
                                 Int32(SubtitleFrame.width), Int32(SubtitleFrame.height))
                }
                if tick % 30 == 0 { status(Int(wlk_ndi_receivers(handle))) }
                tick += 1
            }
            clock.schedule(deadline: .now(), repeating: .nanoseconds(1_000_000_000 / 30))
            timer = clock
            clock.resume()
        }
    }

    func update(_ frame: SubtitleFrame) {
        queue.async { [self] in pixels = frame.bgra }
    }

    func stop() {
        queue.async { [self] in
            timer?.cancel()
            timer = nil
            if let handle { wlk_ndi_close(handle) }
            handle = nil
            pixels = Data()
        }
    }
}
