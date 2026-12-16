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
mkdir "$stage/AppIcon.iconset"
swift Resources/Icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$contents/Resources/AppIcon.icns"
cp "$root/LICENSE" "$contents/Resources/WhisperLiveKit-LICENSE.txt"

# Keep CPython relocatable. A virtual environment would depend on the build Mac.
site="$runtime/lib/python3.12/site-packages"
model="$site/whisper_base"
if [[ -d "$root/OfflineRuntime" ]]; then
    cp -R "$root/OfflineRuntime" "$runtime"
else
    uv python install --no-bin --install-dir "$stage/runtime" 3.12.16
    cp -R "$stage/runtime/cpython-3.12.16-macos-aarch64-none" "$runtime"
    uv export --directory "$root" --frozen --no-dev --extra mlx-whisper --no-emit-project \
        --output-file "$stage/deps.txt" >/dev/null
    uv pip install --python "$runtime/bin/python3.12" --target "$site" --link-mode copy \
        --no-deps --require-hashes --only-binary :all: -r "$stage/deps.txt"
    mkdir -p "$model"
    for file in config.json weights.npz; do
        curl -fsSL --retry 3 -o "$model/$file" \
            "https://huggingface.co/mlx-community/whisper-base-mlx/resolve/1e3e249fb8d01c655324bd6841b1deadffd6d04c/$file"
    done
fi
(cd "$model" && shasum -a 256 -c "$root/macos/WhisperLiveKitMac/Resources/base.sha256")
cp Resources/Whisper-LICENSE.txt "$model/LICENSE.txt"
cp -R "$root/whisperlivekit" "$site/"
cp Resources/wlk_desktop.py "$site/"
find "$runtime" -name '*.pyc' -delete
test -f "$site/mlx/lib/mlx.metallib"

# uv sets an absolute install name. Restore it before Swift links the app.
install_name_tool -id '@rpath/libpython3.12.dylib' "$runtime/lib/libpython3.12.dylib"

# Some locked wheels are universal2. Keep only arm64 before signing.
while IFS= read -r -d '' library; do
    if [[ "$(lipo -archs "$library")" != arm64 ]]; then
        lipo "$library" -thin arm64 -output "$library"
    fi
done < <(find "$runtime" -type f \( -name '*.so' -o -name '*.dylib' \) -print0)

flags=(-c release --arch arm64 -Xcc -DWLK_EMBED -Xcc "-I$runtime/include/python3.12"
       -Xlinker "-L$runtime/lib" -Xlinker -lpython3.12
       -Xlinker -rpath -Xlinker '@executable_path/../Resources/python/lib')
swift build "${flags[@]}"
bin="$(swift build "${flags[@]}" --show-bin-path)/WhisperLiveKitMac"
cp "$bin" "$contents/MacOS/"
lipo "$contents/MacOS/WhisperLiveKitMac" -verify_arch arm64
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
echo "Archive: $archive"
