# Linewild release checklist

## 1. Signing (once)

Android:

1. Create an upload key (keep it and its passwords somewhere safe; losing it
   means you cannot update the app on Google Play without a key reset):

   ```sh
   keytool -genkeypair -v -keystore upload.jks -alias linewild \
     -keyalg RSA -keysize 4096 -validity 10000
   ```

2. Add the repository secrets (GitHub → Settings → Secrets and variables →
   Actions): `ANDROID_KEYSTORE_BASE64` (`base64 -w0 upload.jks`),
   `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
3. Locally, `app/android/key.properties` (never commit it) with `storeFile`,
   `storePassword`, `keyAlias`, `keyPassword` signs local release builds.
4. On Google Play, enrol in Play App Signing and upload the `.aab`.

Windows: the installer is unsigned. SmartScreen warns on first runs until
the file has reputation, or until it is signed with a code-signing
certificate (not set up yet).

## 2. Cut a release

1. Set `version:` in `app/pubspec.yaml` (for example `1.0.0+1`; the build
   number must grow for every Play upload).
2. Run the full checks (README → Build).
3. Tag and push: `git tag v1.0.0 && git push concepts v1.0.0`.
4. The workflow `Linewild release` builds and publishes the release. Check
   the notes: they say "Unsigned build" if secrets were missing.

## 3. What each store needs

| Store | Needs |
| --- | --- |
| Google Play | Signed `.aab`; app id `io.github.owuorbruce.linewild`; targetSdk 36 or higher (required for new apps from 31 August 2026); title, short (≤ 80) and full (≤ 4,000) descriptions from `metadata/en-US/`; 512 px icon (`app/android/app/src/main/ic_launcher-playstore.png`); 1024 × 500 feature graphic; at least 2 phone screenshots, plus 7" and 10" tablet screenshots; privacy policy URL (`docs/privacy.md`); Data safety form ("no data collected"); content rating questionnaire; a developer account. |
| F-Droid | Builds from source with its own signing; reads `metadata/en-US/` (Fastlane layout). See blockers below. |
| Microsoft Store | Prefers MSIX (`dart run msix:create`, config in `app/pubspec.yaml` → `msix_config`); needs a Partner Center account, publisher identity in `msix_config`, screenshots and the privacy policy URL. |
| Snap Store | `app/snapcraft.yaml` (name `linewild`); register the name with `snapcraft register linewild`. |
| GitHub Releases | Done by the workflow. |

## 4. Screenshots to take (owner, from the real app)

Take them on the tablet and a phone, dark theme, with real drawings:

1. Home gallery with several drawings.
2. Editor with a finished drawing and the tool wheel open.
3. Brush Library open next to the canvas.
4. Lasso selection moving part of a drawing.
5. A floor plan with furniture objects.
6. Layers panel open.
7. Export dialog.

Save them under `metadata/en-US/images/phoneScreenshots/`,
`sevenInchScreenshots/` and `tenInchScreenshots/`, and use the best three in
README.md.

## 5. Known blockers

- **F-Droid** wants an id it does not already list (Linewild's
  `io.github.owuorbruce.linewild` is new, which is fine) and rejects
  non-free or prebuilt dependencies. Check before submitting: the Git
  dependencies in `app/pubspec.yaml`, the Rust parts (`flutter_rust_bridge`),
  `pdfrx` (prebuilt PDFium) and the camera plugins. Some may need F-Droid
  build recipes or replacements.
- **Microsoft Store** prefers MSIX over the Inno Setup `.exe`; the MSIX
  config still needs a real publisher identity.
- **Google Play** requires 12 testers for 14 days on a closed test before
  production access for new personal developer accounts.
- **Windows code signing** is not set up (see Signing).
