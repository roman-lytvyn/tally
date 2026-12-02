#!/bin/bash
# Builds the checked-out app for the iPhone, signs it for the App Store and
# uploads it to App Store Connect, where it appears in TestFlight.
#
# Signing is done by Xcode with the App Store Connect API key: certificates
# and provisioning profiles are created and kept by Apple, none live here.
# Needs APP_STORE_CONNECT_KEY (path to the .p8 key file),
# APP_STORE_CONNECT_KEY_ID and APP_STORE_CONNECT_ISSUER_ID, and the app's
# profile loaded (APP_GAME), with VERSION and BUILD_NUMBER set.
set -euo pipefail

auth=(-allowProvisioningUpdates
  -authenticationKeyPath "$APP_STORE_CONNECT_KEY"
  -authenticationKeyID "$APP_STORE_CONNECT_KEY_ID"
  -authenticationKeyIssuerID "$APP_STORE_CONNECT_ISSUER_ID")

flutter build ios --release --config-only --no-codesign --build-name="$VERSION" --build-number="$BUILD_NUMBER" \
  --dart-define=GAME="$APP_GAME" --dart-define=APP_VERSION="$VERSION"

xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/ios/Runner.xcarchive \
  DEVELOPMENT_TEAM=DN53BLD85T CODE_SIGNING_ALLOWED=NO "${auth[@]}" -quiet archive

xcodebuild -exportArchive -archivePath build/ios/Runner.xcarchive \
  -exportOptionsPlist devops/apple/ExportOptions.plist -exportPath build/ios/export "${auth[@]}"
