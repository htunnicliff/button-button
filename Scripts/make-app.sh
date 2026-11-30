#!/bin/bash
# Builds KeyTuner.app (release) in the repository root.
#
# Signing:
#   - By default the app is ad-hoc signed, which is enough to run it on this Mac.
#   - To share it, set CODESIGN_IDENTITY to a "Developer ID Application: …" identity. The app is then
#     signed with the Hardened Runtime and a secure timestamp, as notarization requires, and
#     Scripts/notarize.sh can submit it. KeyTuner is not sandboxed (notarization doesn't need it).
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck source=../Config/version.env
source Config/version.env
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/KeyTuner"

APP="KeyTuner.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/KeyTuner"
# Ship the third-party license notices inside the bundle (kle-serial's MIT license requires it).
cp THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"
# Strings: compile the String Catalog into <language>.lproj/Localizable.strings for Bundle.main.
xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory "$APP/Contents/Resources" >/dev/null
# Privacy manifest: declares UserDefaults use (reason CA92.1) and no tracking or data collection.
cp Resources/PrivacyInfo.xcprivacy "$APP/Contents/Resources/"
# The Icon Composer icon (Liquid Glass on macOS 26) compiles into Assets.car, plus a flat AppIcon.icns
# for older systems. Fall back to the checked-in .icns if actool isn't available.
if ! xcrun actool Resources/AppIcon.icon --compile "$APP/Contents/Resources" --platform macosx \
        --minimum-deployment-target "$MINIMUM_MACOS" --app-icon AppIcon \
        --output-partial-info-plist "$(mktemp)" >/dev/null 2>&1; then
    echo "actool couldn't compile AppIcon.icon; using the flat AppIcon.icns." >&2
    cp Resources/AppIcon.icns "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>KeyTuner</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string></array>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIconName</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_IDENTIFIER}</string>
    <key>CFBundleName</key><string>KeyTuner</string>
    <key>CFBundleDisplayName</key><string>KeyTuner</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key><string>${MINIMUM_MACOS}</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
    codesign --force --options runtime --timestamp --sign "$CODESIGN_IDENTITY" "$APP"
    echo "Signed with $CODESIGN_IDENTITY (Hardened Runtime)."
else
    codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $(pwd)/$APP (version $MARKETING_VERSION, build $BUILD_NUMBER)"
