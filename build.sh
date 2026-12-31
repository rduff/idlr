#!/bin/bash
# Builds idlr.app, for Apple silicon and Intel, in build/.
#
#   ./build.sh             signed ad hoc, for this Mac
#   ./build.sh --release   signed with a Developer ID, notarized by Apple, and zipped as
#                          build/idlr.zip, ready to attach to a GitHub release
#   ./build.sh --release --skip-notarize
#                          the same without Apple's check, to test signing. Don't publish it:
#                          Macs that download it will refuse to open it.
#
# Notarizing needs credentials saved once in the keychain:
#   xcrun notarytool store-credentials idlr
# SIGN_IDENTITY and NOTARY_PROFILE override which identity and credentials are used.
set -euo pipefail

cd "$(dirname "$0")"

RELEASE=0
NOTARIZE=1
for arg in "$@"; do
  case "$arg" in
    --release) RELEASE=1 ;;
    --skip-notarize) NOTARIZE=0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

NOTARY_PROFILE=${NOTARY_PROFILE:-idlr}
APP=build/idlr.app
ZIP=build/idlr.zip

if [ $RELEASE = 1 ]; then
  IDENTITY=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)}
  [ -n "$IDENTITY" ] || { echo "no Developer ID Application identity in the keychain" >&2; exit 1; }
fi

echo "==> compiling"
rm -rf "$APP" "$ZIP"
xcodebuild -quiet -project idlr.xcodeproj -scheme idlr -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/DerivedData \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- build
ditto build/DerivedData/Build/Products/Release/idlr.app "$APP"

if [ $RELEASE = 0 ]; then
  codesign --verify --strict "$APP"
  echo "==> built $APP, for this Mac only"
  exit 0
fi

echo "==> signing with $IDENTITY"
codesign --force --timestamp --options runtime --entitlements idlr/idlr.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"

ditto -c -k --keepParent "$APP" "$ZIP"
if [ $NOTARIZE = 0 ]; then
  echo "==> built $ZIP, NOT notarized: don't publish it"
  exit 0
fi

echo "==> notarizing (usually a few minutes)"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"

# Zip again so the download carries the stapled ticket and opens without a network check.
rm "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
spctl --assess --type execute --verbose "$APP"
echo "==> built $ZIP"
