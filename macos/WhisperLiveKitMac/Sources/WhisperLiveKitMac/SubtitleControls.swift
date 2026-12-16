import SwiftUI

struct SubtitleControls: View {
    @ObservedObject var output: SubtitleOutput
    private static let fonts = NSFontManager.shared.availableFontFamilies.sorted()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Subtitles", systemImage: "captions.bubble").font(.headline)
                Spacer()
                Button("Clear") { output.blank() }
            }
            ZStack {
                Color(white: 0.17)
                if let frame = output.frame {
                    Image(decorative: frame.image, scale: 1)
                        .resizable()
                        .scaledToFit()
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 7))

            HStack {
                Button(output.visible ? "Hide window" : "Show window") { output.toggleWindow() }
                Spacer()
                Toggle("Test card", isOn: $output.testing).toggleStyle(.switch)
                    .help("Show sample text on the output window and NDI")
            }
            DisclosureGroup("Appearance") {
                appearance
            }
            Toggle("Include live drafts", isOn: $output.style.partials)
            Stepper("Clear after \(Int(output.style.hold)) s", value: $output.style.hold, in: 1...20)
            Divider()
            Label("NDI · 1080p30", systemImage: "antenna.radiowaves.left.and.right")
                .font(.headline)
            TextField("NDI source name", text: $output.source)
                .textFieldStyle(.roundedBorder)
                .disabled(output.sending)
            HStack {
                Button(output.sending ? "Stop NDI" : "Start NDI") { output.toggleNDI() }
                    .disabled(output.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if output.sending {
                    if let count = output.receivers {
                        Text("On air · \(count) connected").foregroundStyle(.green)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            if let problem = output.problem {
                Text(problem).foregroundStyle(.secondary)
                Link("Get NDI SDK for Mac", destination: URL(string: "https://ndi.video/for-developers/ndi-sdk/")!)
            }
            Text("Sends subtitle video with alpha to receivers on your network. No audio.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .controlSize(.small)
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Font", selection: $output.style.font) {
                ForEach(Self.fonts, id: \.self) { Text($0).tag($0) }
            }
            Toggle("Bold", isOn: $output.style.bold)
            Slider(value: $output.style.size, in: 32...120, step: 2) {
                Text("Size \(Int(output.style.size))")
            }
            HStack {
                ColorPicker("Text", selection: $output.style.text.color, supportsOpacity: false)
                ColorPicker("Box", selection: $output.style.box.color, supportsOpacity: false)
            }
            Slider(value: $output.style.opacity, in: 0...1) { Text("Box opacity") }
            Picker("Position", selection: $output.style.position) {
                ForEach(SubtitleStyle.Position.allCases, id: \.self) { position in
                    Text(position.rawValue.capitalized).tag(position)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Slider(value: $output.style.inset, in: 1...35, step: 1) { Text("Inset") }
                .disabled(output.style.position == .center)
            Stepper("Lines · \(output.style.lines)", value: $output.style.lines, in: 1...4)
            Button("Reset appearance") { output.style = SubtitleStyle() }
        }
        .padding(.top, 8)
    }
}
