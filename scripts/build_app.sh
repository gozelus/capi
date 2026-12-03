#!/usr/bin/env bash
set -euo pipefail

CONFIG="${1:-release}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/Capi.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Building Capi ($CONFIG)..."
cd "$ROOT_DIR"
swift build -c "$CONFIG" --product Capi
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
BINARY_PATH="$BIN_DIR/Capi"

if [[ ! -f "$BINARY_PATH" ]]; then
  echo "error: built binary not found at $BINARY_PATH" >&2
  exit 1
fi

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BINARY_PATH" "$MACOS_DIR/Capi"
chmod +x "$MACOS_DIR/Capi"

echo "==> Generating Flexoki AppIcon.icns..."
TMP_ICON_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_ICON_DIR"' EXIT
ICONSET_DIR="$TMP_ICON_DIR/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let iconsetPath = CommandLine.arguments[1]
let iconsetURL = URL(fileURLWithPath: iconsetPath, isDirectory: true)

func renderIcon(size: Int) -> CGImage? {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS icon safe inset (~10% padding)
    let inset = s * 0.095
    let outerRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let outerRadius = outerRect.width * 0.225
    let outerPath = CGPath(roundedRect: outerRect, cornerWidth: outerRadius, cornerHeight: outerRadius, transform: nil)

    // Flexoki Deep Ink base (#100F0F)
    ctx.setFillColor(red: 0x10 / 255.0, green: 0x0F / 255.0, blue: 0x0F / 255.0, alpha: 1.0)
    ctx.addPath(outerPath)
    ctx.fillPath()

    // Subtle elevated charcoal inner plate (#1C1B1A)
    let plateInset = s * 0.145
    let plateRect = CGRect(x: plateInset, y: plateInset, width: s - plateInset * 2, height: s - plateInset * 2)
    let plateRadius = plateRect.width * 0.19
    let platePath = CGPath(roundedRect: plateRect, cornerWidth: plateRadius, cornerHeight: plateRadius, transform: nil)
    ctx.setFillColor(red: 0x1C / 255.0, green: 0x1B / 255.0, blue: 0x1A / 255.0, alpha: 1.0)
    ctx.addPath(platePath)
    ctx.fillPath()

    // Perimeter hairline (#343331)
    ctx.setStrokeColor(red: 0x34 / 255.0, green: 0x33 / 255.0, blue: 0x31 / 255.0, alpha: 1.0)
    ctx.setLineWidth(max(1.0, s * 0.014))
    ctx.addPath(outerPath)
    ctx.strokePath()

    // Geometric Letterpress "C" + Burnt Orange proof square (#DA702C)
    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    let arcRadius = s * 0.225
    let strokeWidth = max(2.0, s * 0.078)

    ctx.setStrokeColor(red: 0xCE / 255.0, green: 0xCD / 255.0, blue: 0xC3 / 255.0, alpha: 1.0)
    ctx.setLineWidth(strokeWidth)
    ctx.setLineCap(.round)
    ctx.addArc(
        center: center,
        radius: arcRadius,
        startAngle: .pi * 0.23,
        endAngle: .pi * 1.77,
        clockwise: false
    )
    ctx.strokePath()

    // Signature Burnt Orange proof mark dot/square (#DA702C) nested cleanly in the opening of "C"
    let markSize = s * 0.135
    let markRect = CGRect(
        x: center.x + arcRadius * 0.42 - markSize * 0.5,
        y: center.y - markSize * 0.5,
        width: markSize,
        height: markSize
    )
    let markPath = CGPath(roundedRect: markRect, cornerWidth: markSize * 0.28, cornerHeight: markSize * 0.28, transform: nil)
    ctx.setFillColor(red: 0xDA / 255.0, green: 0x70 / 255.0, blue: 0x2C / 255.0, alpha: 1.0)
    ctx.addPath(markPath)
    ctx.fillPath()

    return ctx.makeImage()
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (fileName, px) in specs {
    guard let image = renderIcon(size: px) else {
        fputs("Failed to render \(fileName)\n", stderr)
        exit(1)
    }
    let outURL = iconsetURL.appendingPathComponent(fileName)
    guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("Failed to create PNG destination for \(fileName)\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fputs("Failed to finalize \(fileName)\n", stderr)
        exit(1)
    }
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

echo "==> Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>Capi</string>
    <key>CFBundleExecutable</key>
    <string>Capi</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.capi.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Capi</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "==> Signing $APP_BUNDLE (ad-hoc)..."
xattr -cr "$APP_BUNDLE" 2>/dev/null || true
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Built and verified: $APP_BUNDLE"
