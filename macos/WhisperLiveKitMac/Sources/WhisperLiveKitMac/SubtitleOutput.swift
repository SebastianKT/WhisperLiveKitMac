import AppKit
import SwiftUI

@MainActor
final class SubtitleOutput: ObservableObject {
    private static let styleKey = "subtitleStyle.v1"
    @Published var style: SubtitleStyle {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(style), forKey: Self.styleKey)
            if oldValue.partials != style.partials || oldValue.hold != style.hold {
                refresh()
            } else {
                render()
            }
        }
    }
    @Published private(set) var frame: SubtitleFrame?
    @Published private(set) var visible = false
    @Published private(set) var sending = false
    @Published private(set) var receivers: Int?
    @Published private(set) var problem: String?
    @Published var source = UserDefaults.standard.string(forKey: "ndiSource") ?? "WhisperLiveKit Subtitles"
    @Published var testing = false { didSet { render() } }

    private let sender = NDISender()
    private let imageView = NSImageView()
    private var panel: NSPanel?
    private var confirmed = ""
    private var pending = ""
    private var displayed = ""
    private var expiry: Task<Void, Never>?
    private var generation = UUID()

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.styleKey)
        style = saved.flatMap { try? JSONDecoder().decode(SubtitleStyle.self, from: $0) } ?? SubtitleStyle()
        render()
    }

    func update(lines: [TranscriptLine], pending: String) {
        let last = lines.last(where: { $0.speaker != -2 && !($0.text ?? "").isEmpty })
        let text = String((last?.text ?? "").suffix(600)).trimmingCharacters(in: .whitespacesAndNewlines)
        let tail = String(pending.suffix(600)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard text != confirmed || tail != self.pending else { return }
        let changed = text != confirmed
        confirmed = text
        self.pending = tail
        if changed || style.partials { refresh() }
    }

    private func refresh() {
        expiry?.cancel()
        displayed = [confirmed, style.partials ? pending : ""].filter { !$0.isEmpty }.joined(separator: " ")
        render()
        guard !displayed.isEmpty else { return }
        expiry = Task { [weak self, delay = style.hold] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.blank()
        }
    }

    func blank() {
        expiry?.cancel()
        displayed = ""
        if testing { testing = false } else { render() }
    }

    func reset() {
        confirmed = ""
        pending = ""
        blank()
    }

    private func render() {
        let text = testing ? "Live captions • Æ Ø Å\nWhisperLiveKit on Apple Silicon" : displayed
        frame = SubtitleFrame(text: text, style: style)
        guard let frame else { return }
        imageView.image = NSImage(cgImage: frame.image, size: NSSize(width: 1920, height: 1080))
        if sending { sender.update(frame) }
    }

    func toggleWindow() {
        if visible {
            panel?.orderOut(nil)
        } else {
            if panel == nil {
                let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
                                     styleMask: [.borderless, .resizable, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
                window.title = "Subtitle Output"
                window.isReleasedWhenClosed = false
                window.level = .floating
                window.isOpaque = false
                window.backgroundColor = .clear
                window.hasShadow = false
                window.hidesOnDeactivate = false
                window.isMovableByWindowBackground = true
                window.contentAspectRatio = NSSize(width: 16, height: 9)
                window.minSize = NSSize(width: 320, height: 180)
                imageView.imageScaling = .scaleProportionallyUpOrDown
                window.contentView = imageView
                window.center()
                window.setFrameAutosaveName("SubtitleOutputFrame")
                panel = window
            }
            panel?.orderFrontRegardless()
        }
        visible.toggle()
    }

    func toggleNDI() {
        generation = UUID()
        if sending {
            sender.stop()
            sending = false
            receivers = nil
            return
        }
        let name = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let frame, !name.isEmpty else { return }
        UserDefaults.standard.set(name, forKey: "ndiSource")
        problem = nil
        sending = true
        sender.start(name: name, frame: frame) { [weak self, generation] count in
            Task { @MainActor in
                guard let self, self.generation == generation else { return }
                self.receivers = count
                if count == nil {
                    self.sending = false
                    self.problem = "Could not start NDI. Install the Apple Silicon NDI Runtime and try again."
                }
            }
        }
    }
}
