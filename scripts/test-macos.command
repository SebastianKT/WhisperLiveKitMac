#!/bin/bash
# Run on an Apple Silicon Mac from a checkout or the extracted offline kit.
set -euo pipefail
cd "$(dirname "$0")/../macos/WhisperLiveKitMac"
mkdir -p dist
log="$PWD/dist/build-and-test.log"
exec > >(tee "$log") 2>&1
trap 'echo "Build or test failed. See $log"' ERR
echo "Logging to $log"

if [[ $(uname -sm) != "Darwin arm64" ]]; then
    echo "Use an Apple Silicon Mac running macOS 15 or newer, with Rosetta disabled for Terminal."
    exit 1
fi
# Select Xcode only for this build. Leave the system developer directory alone.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcodebuild -version
sdk=$(xcrun --sdk macosx --show-sdk-version)
echo "macOS SDK $sdk"
if (( ${sdk%%.*} < 26 )); then
    echo "The SwiftUI client requires Xcode 26 or later."
    exit 1
fi
xcrun swift --version
xcrun swift test --arch arm64
./package.sh

# Verify the actual archive after relocation to a fresh directory.
check=$(mktemp -d "$PWD/dist/LocalTest.XXXXXX")
ditto -x -k dist/WhisperLiveKit-arm64.zip "$check"
app="$check/WhisperLiveKit.app"
codesign --verify --strict --deep "$app"
lipo "$app/Contents/MacOS/WhisperLiveKitMac" -verify_arch arm64
python="$app/Contents/Resources/python/bin/python3.12"
"$python" -I -B Tests/test_desktop.py
HF_HUB_OFFLINE=1 "$python" -I -B - <<'PY'
import platform

import mlx.core as mx
import numpy as np
import wlk_desktop

if platform.machine() != "arm64" or not mx.metal.is_available():
    raise RuntimeError("Native Apple Silicon and Metal are required")
mx.set_default_device(mx.gpu)
engine = wlk_desktop.engine_for({"model": "base", "language": "en"})
# Exercise the MLX decoder without using the microphone or any personal audio.
engine.asr.transcribe(np.zeros(16000, dtype=np.float32))
mx.synchronize()
print("Offline Whisper Base inference passed on", mx.default_device())
PY
echo "All checks passed. Opening $app"
open -R "$app"
open "$app"
