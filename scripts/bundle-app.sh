#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="QuotaBar"
APP_VERSION="${APP_VERSION:-0.3.1}"
APP_BUILD="${APP_BUILD:-4}"
BUNDLE_ID="dev.quotabar.app"
APP_DIR="$ROOT_DIR/dist/${APP_NAME}.app"

cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$ROOT_DIR/.build/release/${APP_NAME}"
if [ ! -x "$BIN_PATH" ]; then
  echo "Binary not found at $BIN_PATH" >&2
  exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/${APP_NAME}"
chmod +x "$APP_DIR/Contents/MacOS/${APP_NAME}"

# Generate crisp native macOS AppIcon.icns
ICONSET_DIR="$(mktemp -d)/QuotaBar.iconset"
mkdir -p "$ICONSET_DIR"
swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit

let outDir = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

func renderIcon(px: Int) -> Data? {
    let size = CGFloat(px)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let pad = size * 0.09
    let cardRect = NSRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
    let corner = cardRect.width * 0.225

    // Deep machined graphite squircle
    let bgPath = NSBezierPath(roundedRect: cardRect, xRadius: corner, yRadius: corner)
    let grad = NSGradient(
        starting: NSColor(srgbRed: 0.145, green: 0.155, blue: 0.185, alpha: 1.0),
        ending: NSColor(srgbRed: 0.075, green: 0.080, blue: 0.098, alpha: 1.0)
    )
    grad?.draw(in: bgPath, angle: -90)

    // Subtle specular rim
    NSColor.white.withAlphaComponent(0.16).setStroke()
    bgPath.lineWidth = max(1.0, size * 0.012)
    bgPath.stroke()

    // Three signature telemetry bars (Claude terracotta, Codex emerald, Antigravity cobalt)
    let innerW = cardRect.width * 0.56
    let innerH = cardRect.height * 0.52
    let startX = cardRect.midX - innerW / 2
    let baseY = cardRect.midY - innerH / 2
    let barW = innerW * 0.24
    let gap = (innerW - barW * 3) / 2
    let specs: [(CGFloat, NSColor)] = [
        (0.92, NSColor(srgbRed: 0.851, green: 0.467, blue: 0.341, alpha: 1.0)),
        (0.56, NSColor(srgbRed: 0.114, green: 0.729, blue: 0.569, alpha: 1.0)),
        (0.76, NSColor(srgbRed: 0.298, green: 0.553, blue: 0.980, alpha: 1.0)),
    ]

    for (idx, spec) in specs.enumerated() {
        let x = startX + CGFloat(idx) * (barW + gap)
        let trackRect = NSRect(x: x, y: baseY, width: barW, height: innerH)
        NSColor.white.withAlphaComponent(0.10).setFill()
        NSBezierPath(roundedRect: trackRect, xRadius: barW * 0.38, yRadius: barW * 0.38).fill()

        let fillH = innerH * spec.0
        let fillRect = NSRect(x: x, y: baseY, width: barW, height: fillH)
        spec.1.setFill()
        NSBezierPath(roundedRect: fillRect, xRadius: barW * 0.38, yRadius: barW * 0.38).fill()
    }

    // Subtle horizontal pace line across bars
    let paceY = baseY + innerH * 0.64
    let paceRect = NSRect(x: startX - barW * 0.25, y: paceY, width: innerW + barW * 0.5, height: max(1.0, size * 0.016))
    NSColor.white.withAlphaComponent(0.78).setFill()
    NSBezierPath(roundedRect: paceRect, xRadius: paceRect.height / 2, yRadius: paceRect.height / 2).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (px, filename) in sizes {
    if let data = renderIcon(px: px) {
        try data.write(to: URL(fileURLWithPath: "\(outDir)/\(filename)"))
    }
}
SWIFT
iconutil -c icns "$ICONSET_DIR" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET_DIR")"

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>pt-BR</string>
        <string>es</string>
    </array>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_BUILD}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
echo "Packaged & verified: $APP_DIR"
