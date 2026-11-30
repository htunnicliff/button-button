#!/bin/bash
# Refreshes Resources/Localizable.xcstrings from the source code, like Xcode does on build:
# Apple's Swift compiler lists every localizable string (SwiftUI literals and String(localized:)),
# and xcstringstool merges them into the catalog, keeping translations and marking removed keys stale.
# Run it after changing user-facing text; commit the catalog.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# xcrun picks Xcode's toolchain; open-source toolchains can't emit strings data.
xcrun swift build --scratch-path "$WORK/build" \
    -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$WORK/strings"

CATALOG="Resources/Localizable.xcstrings"
[[ -f "$CATALOG" ]] || echo '{ "sourceLanguage" : "en", "strings" : { }, "version" : "1.0" }' > "$CATALOG"
xcrun xcstringstool sync "$CATALOG" --stringsdata "$WORK"/strings/*.stringsdata
echo "Updated $CATALOG ($(python3 -c "import json; print(len(json.load(open('$CATALOG'))['strings']))") strings)"
