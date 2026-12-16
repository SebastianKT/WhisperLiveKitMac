#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $(uname -sm) == "Darwin arm64" ]] || { echo "Build on an Apple Silicon Mac." >&2; exit 1; }
export MACOSX_DEPLOYMENT_TARGET=15.0
root="$(cd ../.. && pwd)"
mkdir -p dist
stage="$(mktemp -d "$PWD/.build-package.XXXXXX")"
app="$stage/WhisperLiveKit.app"
contents="$app/Contents"
runtime="$contents/Resources/python"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Resources/Info.plist "$contents/"
cp "$root/LICENSE" "$contents/Resources/WhisperLiveKit-LICENSE.txt"

# Keep CPython relocatable. A virtual environment would depend on the build Mac.
uv python install --no-bin --install-dir "$stage/runtime" 3.12.16
cp -R "$stage"/runtime/cpython-3.12.16-macos-aarch64-none "$runtime"
site="$runtime/lib/python3.12/site-packages"
uv export --directory "$root" --frozen --no-dev --extra mlx-whisper --no-emit-project \
    --output-file "$stage/deps.txt" >/dev/null
uv pip install --python "$runtime/bin/python3.12" --target "$site" --link-mode copy \
    --no-deps --require-hashes --only-binary :all: -r "$stage/deps.txt"
cp -R "$root/whisperlivekit" "$site/"
cp Resources/wlk_desktop.py "$site/"
find "$runtime" -name '*.pyc' -delete
test -f "$site/mlx/lib/mlx.metallib"

flags=(-c release --arch arm64 -Xcc -DWLK_EMBED -Xcc "-I$runtime/include/python3.12"
       -Xlinker "-L$runtime/lib" -Xlinker -lpython3.12
       -Xlinker -rpath -Xlinker '@executable_path/../Resources/python/lib')
swift build "${flags[@]}"
bin="$(swift build "${flags[@]}" --show-bin-path)/WhisperLiveKitMac"
cp "$bin" "$contents/MacOS/"
lipo -verify_arch arm64 "$contents/MacOS/WhisperLiveKitMac"
otool -L "$contents/MacOS/WhisperLiveKitMac" | grep '@rpath/libpython3.12.dylib'

# Sign native wheel extensions and libraries before the enclosing bundle.
find "$runtime" -type f \( -name '*.so' -o -name '*.dylib' -o -name python3.12 \) \
    -exec codesign --force --sign - --timestamp=none {} +
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
"$runtime/bin/python3.12" -I -B -c 'import wlk_desktop, importlib.util as u
for name in ("mlx.core", "mlx_whisper", "whisperlivekit", "torch", "onnxruntime"):
    assert u.find_spec(name), name'
archive="$PWD/dist/WhisperLiveKit-arm64.zip"
ditto -c -k --keepParent --sequesterRsrc "$app" "$archive"
unzip -tq "$archive"
shasum -a 256 "$archive"
echo "App: $app"
