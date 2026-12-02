#!/bin/bash
# Builds an unsigned Release IPA for sideloading (for example with LiveContainer).
# When git-ignored output/budget-*.sqlite exists locally, the newest export is bundled into the app for "Load my data".
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/.."

xcodegen generate
xcodebuild build \
  -project Hisaab.xcodeproj \
  -scheme Hisaab \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

rm -rf build/ipa build/Hisaab.ipa
mkdir -p build/ipa/Payload
cp -R build/DerivedData/Build/Products/Release-iphoneos/Hisaab.app build/ipa/Payload/

LATEST_DB=$(ls -1 output/budget-*.sqlite 2>/dev/null | sort | tail -1 || true)
if [[ -n "$LATEST_DB" ]]; then
  cp "$LATEST_DB" "build/ipa/Payload/Hisaab.app/$(basename "$LATEST_DB")"
  echo "Bundled $LATEST_DB into Hisaab.app"
fi

(cd build/ipa && zip -qry ../Hisaab.ipa Payload)

if [[ -d output ]]; then
  if [[ -f output/Hisaab.ipa ]]; then
    mv output/Hisaab.ipa "$HOME/.Trash/Hisaab-$(date +%Y%m%d-%H%M%S).ipa"
  fi
  cp build/Hisaab.ipa output/Hisaab.ipa
fi

echo "Built build/Hisaab.ipa"
unzip -l build/Hisaab.ipa | grep -E "Payload/Hisaab\.app/[^/]+$"

