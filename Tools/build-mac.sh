#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="$PWD/build/Komet.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -module-cache-path "${TMPDIR:-/tmp}/komet-cache" -O Komet/*.swift -o "$app/Contents/MacOS/Komet"
configs=(Signing.xcconfig)
if [ -f Signing.local.xcconfig ]; then configs+=(Signing.local.xcconfig); fi
bundle_id=$(awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" { id = $3 } END { print id }' "${configs[@]}")
[[ "$bundle_id" =~ ^[a-zA-Z0-9.-]+$ ]] || exit 1
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Komet</string>
<key>CFBundleIdentifier</key><string>${bundle_id}</string>
<key>CFBundleName</key><string>Komet</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleIconFile</key><string>Komet.icns</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
mkdir -p build/Komet.iconset
for size in 16 32 128 256 512; do
    for factor in 1 2; do
        suffix=""
        if [ "$factor" = 2 ]; then suffix="@2x"; fi
        sips -Z "$((size*factor))" Komet/Assets.xcassets/AppIcon.appiconset/Komet.png --out "build/Komet.iconset/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
python3 - "$app/Contents/Resources/Komet.icns" <<'PYICON'
import sys, struct
from pathlib import Path

def chunk(tag, data):
    return tag.encode() + struct.pack(">I", 8+len(data)) + data

icons = []
for size, tags in [(16, ("icp4","ic11")), (32, ("icp5","ic12")), (128, ("ic07","ic13")),
                   (256, ("ic08","ic14")), (512, ("ic09","ic10"))]:
    for tag, suffix in zip(tags, ("", "@2x")):
        path = Path(f"build/Komet.iconset/icon_{size}x{size}{suffix}.png")
        icons.append(chunk(tag, path.read_bytes()))
Path(sys.argv[1]).write_bytes(chunk("icns", b"".join(icons)))
PYICON
codesign --force --sign - "$app"
codesign --verify --strict "$app"
