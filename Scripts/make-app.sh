#!/bin/bash
# Builds ButtonButton.app (release) in the repository root.
#
# The app is ad hoc signed: macOS runs it on the Mac that built it, and on other Macs once the
# user allows it under System Settings > Privacy & Security (see the README). It isn't notarized.
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck source=../Config/version.env
source Config/version.env
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

# Release build with Xcode's toolchain (xcrun), which can also emit the compile-time constants
# the App Intents metadata step reads.
SCRATCH=".build/app"
PROTOCOLS="$SCRATCH/const-extract-protocols.json"
mkdir -p "$SCRATCH"
echo '["AppIntent","EntityQuery","AppEntity","TransientEntity","AppEnum","AppShortcutProviding","AppShortcutsProvider","AnyResolverProviding","AppIntentsPackage","DynamicOptionsProvider","_IntentValueRepresentable","_AssistantIntentsProvider","_GenerativeFunctionExtractable","IntentValueQuery","Resolver"]' > "$PROTOCOLS"
xcrun swift build -c release --scratch-path "$SCRATCH" \
    -Xswiftc -emit-const-values \
    -Xswiftc -Xfrontend -Xswiftc -const-gather-protocols-file -Xswiftc -Xfrontend -Xswiftc "$PWD/$PROTOCOLS"
BIN="$(xcrun swift build -c release --scratch-path "$SCRATCH" --show-bin-path)/ButtonButton"

APP="ButtonButton.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ButtonButton"
# Ship the third-party license notices inside the bundle (kle-serial's MIT license requires it).
cp THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"
# Strings: compile the String Catalog into <language>.lproj/Localizable.strings for Bundle.main.
xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory "$APP/Contents/Resources" >/dev/null
# App Intents: Shortcuts and Siri only see the app's actions through Metadata.appintents, which Xcode
# normally generates; do the same here from the sources and the compiler's constant values.
find "$PWD/Sources" -name '*.swift' > "$SCRATCH/sources.txt"
# Only this module's constants from the release build (stale files from other builds would confuse it).
# Xcode 27's default build system writes them under out/…/ButtonButton.build/Release/; the older native
# one (Xcode 26) under <triple>/release/ButtonButton.build/.
find "$SCRATCH" -name '*.swiftconstvalues' \
    \( -path '*/ButtonButton.build/Release/*' -o -path '*/release/ButtonButton.build/*' \) > "$SCRATCH/constvalues.txt"
TOOLCHAIN="$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")"
if ! xcrun appintentsmetadataprocessor --output "$APP/Contents/Resources" --toolchain-dir "$TOOLCHAIN" \
        --module-name ButtonButton --sdk-root "$(xcrun --show-sdk-path)" \
        --xcode-version "$(xcodebuild -version | awk '/Build version/ { print $3 }')" \
        --platform-family macOS --deployment-target "$MINIMUM_MACOS" \
        --target-triple "$(uname -m)-apple-macos$MINIMUM_MACOS" \
        --source-file-list "$SCRATCH/sources.txt" --swift-const-vals-list "$SCRATCH/constvalues.txt" \
        --binary-file "$BIN" --force >"$SCRATCH/appintents.log" 2>&1 \
    || [[ ! -d "$APP/Contents/Resources/Metadata.appintents" ]]; then
    cat "$SCRATCH/appintents.log" >&2
    echo "App Intents metadata wasn't generated (see $SCRATCH/appintents.log); Shortcuts won't list ButtonButton's actions." >&2
fi
# Privacy manifest: declares UserDefaults use (reason CA92.1) and no tracking or data collection.
cp Resources/PrivacyInfo.xcprivacy "$APP/Contents/Resources/"
# The Icon Composer icon (Liquid Glass on macOS 26) compiles into Assets.car, plus a flat AppIcon.icns
# for older systems. Fall back to the checked-in .icns if actool isn't available.
if ! xcrun actool Resources/AppIcon.icon --compile "$APP/Contents/Resources" --platform macosx \
        --minimum-deployment-target "$MINIMUM_MACOS" --app-icon AppIcon \
        --output-partial-info-plist "$(mktemp)" >"$SCRATCH/actool.log" 2>&1 \
    || [[ ! -f "$APP/Contents/Resources/Assets.car" ]]; then
    cat "$SCRATCH/actool.log" >&2
    echo "actool couldn't compile AppIcon.icon; using the flat AppIcon.icns." >&2
    cp Resources/AppIcon.icns "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>ButtonButton</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string></array>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIconName</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_IDENTIFIER}</string>
    <key>CFBundleName</key><string>ButtonButton</string>
    <key>CFBundleDisplayName</key><string>ButtonButton</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key><string>${MINIMUM_MACOS}</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built $(pwd)/$APP (version $MARKETING_VERSION, build $BUILD_NUMBER)"
