#!/bin/bash
# Notarizes and staples ButtonButton.app so other Macs open it without a warning.
#
# One-time setup: store App Store Connect credentials in the keychain, e.g.
#   xcrun notarytool store-credentials ButtonButton --apple-id <you> --team-id <TEAMID>
# Then: CODESIGN_IDENTITY="Developer ID Application: …" Scripts/make-app.sh && Scripts/notarize.sh
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${NOTARY_PROFILE:-ButtonButton}"
APP="ButtonButton.app"
ZIP="$(mktemp -d)/ButtonButton.zip"

if ! codesign --display --verbose=2 "$APP" 2>&1 | grep -q "flags=.*runtime"; then
    echo "ButtonButton.app isn't signed with the Hardened Runtime. Build it with CODESIGN_IDENTITY set first." >&2
    exit 1
fi

ditto -c -k --keepParent "$APP" "$ZIP"
# NOTARY_KEYCHAIN points at a non-default keychain holding the profile (the release workflow uses one).
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" ${NOTARY_KEYCHAIN:+--keychain "$NOTARY_KEYCHAIN"} --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose "$APP"
