# WhisperLiveKit for Apple Silicon

The packaged app runs a SwiftUI control window, WhisperLiveKit, Python 3.12, MLX and subtitle video in one process on macOS 15 or later. Microphone and file audio go directly to the embedded engine as 16 kHz mono PCM. Local mode opens no HTTP or WebSocket listener. The optional Server mode retains the upstream remote client.

## Install and transcribe

Download **WhisperLiveKit-Apple-Silicon** from a successful [Apple Silicon desktop build](https://github.com/SebastianKT/WhisperLiveKitMac/actions/workflows/macos.yml). Sign in to GitHub to download the artifact. Unzip the artifact and the enclosed `WhisperLiveKit-arm64.zip`, then move **WhisperLiveKit.app** to Applications. The build is ad hoc signed. It has no Apple Developer ID or notarization. If macOS blocks opening the download, review the source and use **System Settings → Privacy & Security → Open Anyway** only if you trust the build.

1. Leave **On Mac · MLX** and **Base · Built in** selected for offline transcription. The multilingual [Whisper Base weights converted by MLX Community](https://huggingface.co/mlx-community/whisper-base-mlx) ship in the app under the [Whisper MIT license](Resources/Whisper-LICENSE.txt). Other sizes download from Hugging Face on first use and use its local cache.
2. Set the language or use automatic detection. Models ending in `.en` use English.
3. Click the record button and grant microphone access, or use the file button to stream an audio file in real time. Stop to drain the remaining speech. The app uses WhisperLiveKit LocalAgreement with MLX encoding and decoding.

## Subtitle output and NDI

1. In **Subtitles**, turn on **Test card** before going live. The card appears on both outputs. Click **Show window** to open a transparent floating panel. Drag the caption to move it and resize from an edge. An empty panel is transparent. Use **Hide window** to remove it.
2. Expand **Appearance** to set the typeface, weight, size, colors, background opacity, position, inset and line limit. Choose whether to show unconfirmed words and how long captions stay visible. Settings persist between launches. **Clear** blanks the output without deleting the transcript.
3. For network video, install the Apple Silicon NDI runtime on the sending Mac. The [NDI SDK for Apple](https://ndi.video/for-developers/ndi-sdk/) provides the library. The app looks for `libndi.dylib` in `/Library/NDI SDK for Apple/lib/macOS`, `/usr/local/lib`, `/opt/homebrew/lib` and the NDI v6/v5 runtime directories. The proprietary runtime is loaded in process only when sending.
4. Choose a source name, click **Start NDI** and allow Local Network access. On the receiving computer, choose **Mac name (source name)** in NDI Studio Monitor, OBS with DistroAV or a compatible mixer. Enable alpha on the receiver for overlay use. The receiver count appears in the app. If discovery fails, check the firewall and Bonjour/mDNS on both machines, or add the sender's IP in NDI Access Manager.
5. Verify the test card and transparency, then turn off the card and start recording. **Stop NDI** ends publication. The window and NDI can run independently. NDI sends 1920 × 1080 progressive video at 30 fps with straight alpha and no audio. The stream can be seen by receivers on the network. Use a trusted network.

## Build on a Mac

Use an Apple Silicon Mac with the macOS 26 SDK, Swift 6.2 or later, and uv 0.13.9. From the repository root run

```bash
cd macos/WhisperLiveKitMac
python3 Tests/test_desktop.py
swift test
./package.sh
```

The packaging script checks the locked arm64 dependencies and model checksums, embeds the relocatable Python runtime, signs the application and verifies the ZIP in `dist/`. A prepared offline kit supplies the same dependencies at `OfflineRuntime/` and skips the uv and download steps.

For development, plain `swift run` builds the client without the embedded runtime. In that mode start a separate server with `wlk --model base --language auto --pcm-input` and connect to `ws://localhost:8000/asr`. Only the packaged target uses the embedded Python bridge.
