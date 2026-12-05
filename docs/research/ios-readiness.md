# iOS readiness (2026-12-06)

## Done and verified here (Linux)
- `client/export_presets.cfg` preset 2 "iOS": bundle id `com.kadir70dev.juniper8ball`, min iOS 15.0, export-project-only,
  privacy strings empty (no camera, microphone or photo access is used), Wi-Fi capability off.
- `Godot --headless --export-debug "iOS" ../build/ios/Juniper.zip` with the official 4.7.2 templates (sha512-checked)
  **exits 0** and writes `Juniper.xcodeproj`, `Juniper.xcframework`, `MoltenVK.xcframework`, `Juniper.pck` (2.2 MB) and
  `PrivacyInfo.xcprivacy`. Godot leaves the .ipa step to macOS, as expected.

## Blockers (need a Mac and the owner's Apple account)
1. **Native physics library for iOS arm64.** Godot warns: no "arm64" library for `pool.gdextension`. Build on macOS:
   `xcrun -sdk iphoneos clang++ -std=c++20 -O2 -ffp-contract=off -arch arm64 -miphoneos-version-min=15.0 -dynamiclib
   physics/pool.cpp physics/adapter.cpp -o libpool.dylib`, wrap it in `client/bin/ios/libpool.xcframework`
   (`xcodebuild -create-xcframework`), and add `ios.arm64="res://bin/ios/libpool.xcframework"` to `pool.gdextension`.
   Then run the replay check on a device (debug build: tap the title) and compare with digest 9385aa2e0f1c1817.
2. **Team id and signing.** `application/app_store_team_id` is a placeholder (`TEAMID0000`); the owner's Apple Developer
   team, certificates and provisioning profile are required to build and install.
3. **Device testing** on an iPhone (touch, safe areas, audio session, haptics).
4. App Store submission and the privacy nutrition label need separate approval.
