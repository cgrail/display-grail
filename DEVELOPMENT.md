# Development

You need Xcode 27 to build the app. Open `DisplayGrail.xcodeproj`, select the scheme `DisplayGrail` and run it.

Or use `make`:

- `make test` runs the tests.
- `make dmg` builds the dmg of a release.
- `make release` builds the dmg and publishes it on GitHub.

## Release

`scripts/make-dmg.sh build` builds the app and packs it into `DerivedData/DisplayGrail.dmg`.
If the Mac has a Developer ID certificate, the script signs the app and Apple notarizes the dmg. A release needs this.

To set up your Mac one time:

1. In Xcode, open **Settings > Accounts > Manage Certificates**, click **+** and select **Developer ID Application**. Only the Account Holder of the team can do this.
2. In App Store Connect, open **Users and Access > Integrations** and make a team key for the App Store Connect API with the role **Developer**. Download the `.p8` file. You can download it only one time.
3. Save the key in the keychain: `xcrun notarytool store-credentials CodeGrail --key <file.p8> --key-id <key ID> --issuer <issuer ID>`

Code Grail uses the same certificate and the same key. If your Mac can release Code Grail, it is ready.

For the release on GitHub, export the certificate with its private key from Keychain Access as a `.p12` file. Then add these secrets in **Settings > Secrets and variables > Actions** of the repository:

- `DEVELOPER_ID_CERTIFICATE`: the output of `base64 -i <file.p12>`.
- `DEVELOPER_ID_PASSWORD`: the password of the `.p12` file.
- `NOTARY_KEY`: the content of the `.p8` file.
- `NOTARY_KEY_ID` and `NOTARY_ISSUER_ID`: the IDs of the key.

If Apple rejects the dmg, `xcrun notarytool log <submission ID> --keychain-profile CodeGrail` shows the reason.

To publish a version:

1. In `CHANGELOG.md`, replace the heading `Unreleased` with the new version, like `1.1`.
2. Commit and push to `main`.
3. On GitHub, open **Actions > Release** and click **Run workflow**. It runs the tests and `scripts/make-dmg.sh`, which builds the dmg and publishes it as the GitHub release `v<version>`.

To publish from your Mac, run `make test` and then `make release`. `make release` does not run the tests.

The script publishes the version in the Xcode project. If that version is released already, the script first sets the next version, commits it and pushes it to `main`.
The next version is the newest one in `CHANGELOG.md`. If that one is released too, the script raises the middle number, like 1.1 to 1.2.

The link <https://github.com/cgrail/display-grail/releases/latest/download/DisplayGrail.dmg> always gives the newest release. Keep the file name `DisplayGrail.dmg`.

### Updates in the app

The app installs new releases itself (`AppUpdate`). It accepts only an app with the bundle ID and the Developer ID of the team. If you change one of these, the tag format (`v1.2`) or the name of the dmg, installed apps do not get the release.

`scripts/make-dmg.sh` builds the app without the App Sandbox, because an app in the sandbox cannot replace itself. A build from Xcode keeps the sandbox for the App Store, and has no updates.

To try an update, set `MARKETING_VERSION` to a version before the newest release, run `make dmg`, and install the app of the dmg. Then set the version back.
