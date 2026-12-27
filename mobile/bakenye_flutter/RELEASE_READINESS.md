# Production release readiness

## Android
- Reserve and securely back up the upload keystore. Never commit it or its passwords.
- Configure GitHub Actions secrets: ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD.
- On main, verify the Android workflow reports signed-release and signature verification passes. Pull requests produce unsigned validation artifacts; do not publish those.
- Configure Play App Signing and verify the upload certificate against the Play Console registration before uploading the AAB.
- Check version and build number in pubspec.yaml before each release.

## Windows
- Verify the installer and portable ZIP were built from the same approved commit.
- Test an upgrade from a genuine previously distributed installer on a disposable Windows account or VM. Record the old and new versions, verify launch and existing user data, and test uninstall behavior.
- The existing CI smoke test uses a synthetic previous version; it does not establish compatibility with a real historical release.
- If code signing is required, obtain an appropriate certificate and verify the signed installer before distribution.

## Both platforms
- Require green Android and Windows checks on the same commit.
- Download the matching checksum artifacts and compare SHA-256 hashes of the extracted release files. Checksums detect corruption; they do not establish publisher identity.
- Test authentication, learning progress, media and notification navigation on both platforms before public release.
- Do not publish automatically from pull requests. Keep release credentials outside source control.
