#!/usr/bin/env bash
# Archive KERNEL and upload it to TestFlight in one command.
#
# Signing uses the Apple account signed in to Xcode (Settings › Accounts): the account holder
# can use Apple's cloud-managed distribution certificate, which an App Manager API key cannot.
# The upload to App Store Connect uses the API key below.
#
#   ASC_KEY_ID=XXXXXXXXXX ASC_ISSUER_ID=xxxxxxxx-xxxx-... scripts/testflight.sh
#
# Credentials come only from the environment (never written to the repo):
#   ASC_KEY_ID      App Store Connect API key ID (10 characters)
#   ASC_ISSUER_ID   App Store Connect issuer ID (UUID)
#   ASC_KEY_PATH    optional; defaults to ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8
#
# Options:
#   --no-bump       keep the current build number (default: increment it by 1 before archiving)
#   --export-only   sign and export the .ipa into build/export instead of uploading
set -euo pipefail

cd "$(dirname "$0")/.."

BUMP=1
DESTINATION=upload
for arg in "$@"; do
  case "$arg" in
    --no-bump) BUMP=0 ;;
    --export-only) DESTINATION=export ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $arg" >&2; exit 2 ;;
  esac
done

: "${ASC_KEY_ID:?Falta ASC_KEY_ID (Key ID de la API de App Store Connect)}"
: "${ASC_ISSUER_ID:?Falta ASC_ISSUER_ID (Issuer ID de la API de App Store Connect)}"
ASC_KEY_PATH="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
[[ -f "$ASC_KEY_PATH" ]] || { echo "No encuentro la clave en $ASC_KEY_PATH" >&2; exit 1; }

PROJECT=Kernel.xcodeproj
SCHEME=Kernel
BUILD_DIR=build
ARCHIVE="$BUILD_DIR/Kernel.xcarchive"

setting() {
  xcodebuild -project "$PROJECT" -target "$SCHEME" -showBuildSettings 2>/dev/null \
    | awk -v k="$1" '$1 == k { print $3; exit }'
}

# 1 · Build number
if [[ "$BUMP" == 1 ]]; then
  current="$(setting CURRENT_PROJECT_VERSION)"
  next=$(( current + 1 ))
  # Every target shares the build number, so bump them all.
  sed -i '' -E "s/\"CURRENT_PROJECT_VERSION\": \"[0-9]+\"/\"CURRENT_PROJECT_VERSION\": \"$next\"/g" "$PROJECT/project.xcproj"
  echo "› Build number: $current → $next"
fi
VERSION="$(setting MARKETING_VERSION)"
BUILD="$(setting CURRENT_PROJECT_VERSION)"
TEAM="$(setting DEVELOPMENT_TEAM)"
[[ -n "$TEAM" ]] || { echo "El proyecto no tiene DEVELOPMENT_TEAM" >&2; exit 1; }
echo "› KERNEL $VERSION ($BUILD) · equipo $TEAM"

# 2 · Archive for any iOS device (arm64), unsigned.
# Automatic signing would sign the archive for development first, which needs a registered
# device. Instead the archive is left unsigned and the export below signs it for distribution
# (Apple Distribution certificate + App Store profile, created by Xcode with its account);
# App Store profiles need no devices.
rm -rf "$ARCHIVE"
echo "› Archivando…"
xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  CODE_SIGNING_ALLOWED=NO archive -quiet

# 3 · Sign for distribution and export the .ipa (Xcode account session, cloud signing)
mkdir -p "$BUILD_DIR"
OPTIONS="$BUILD_DIR/ExportOptions.plist"
cat > "$OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>testFlightInternalTestingOnly</key><false/>
</dict>
</plist>
PLIST

echo "› Firmando y exportando…"
rm -rf "$BUILD_DIR/export"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OPTIONS" \
  -exportPath "$BUILD_DIR/export" -allowProvisioningUpdates
IPA="$(ls "$BUILD_DIR"/export/*.ipa | head -1)"

if [[ "$DESTINATION" != upload ]]; then
  echo "✓ .ipa en $IPA"
  exit 0
fi

# 4 · Upload to App Store Connect with the API key (altool reads the .p8 from its directory)
echo "› Subiendo a App Store Connect…"
API_PRIVATE_KEYS_DIR="$(dirname "$ASC_KEY_PATH")" xcrun altool --upload-app --type ios --file "$IPA" \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
echo "✓ KERNEL $VERSION ($BUILD) subido. App Store Connect lo procesa en unos minutos y aparece en TestFlight."
