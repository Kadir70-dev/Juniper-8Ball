# Premium render/device QA
This validation branch adds two GitHub Actions jobs to exercise the real Godot renderer on 1040×690 and 2340×1080 software-rendered displays, and a debuggable x86_64/arm64 APK in an API-35 Android virtual device. The desktop run captures localized home, venues, shop, missions, settings and live 8/9-ball frames; records frame-time percentiles. The Android run uses ADB touches to open local play and shoot while collecting real emulator screenshots and in-process frame metrics. The Android QA script activates only on debug builds with a test flag. These metrics are not physical mobile GPU benchmarks.

Local environment has no Android SDK, adb, /dev/kvm or display socket access. Headless renderer guard and debug probe parsing verified locally, but no real display or device test can run here. CI artifacts and logs are the source of actual execution evidence; do not represent a queued or failed job as a pass. Physical device testing still requires a connected phone (ARM Android and iPhone separately).


## Release-candidate polishing
- Desktop render evidence from 9f85a22: 30 actual captures. Found cue-shop footer overlap, washed-out felt and wide gutters. Android APK built but the emulator step stopped at `adb: command not found`; no device FPS was verified.
- Corrected SDK tool PATH, added a fast adb check and bounded boot queries. Full-bleed original lounge, cached gradient, hue-preserving cloth weave, cached shadows/panels and compact shop grid; physics and input coordinates remain unchanged.
- The next workflow run must pass rendered screenshots and Android launch/touch/shot checks. 60 FPS on representative physical devices, thermals, haptics, and iOS remain release gates. Do not claim AAA certification before these checks.
