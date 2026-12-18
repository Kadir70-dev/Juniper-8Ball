# Juniper premium UI — 2026-12-16

## Design
Original graphite/emerald surfaces with brass accents, a softly lit background and cached spherical ball artwork rendered from code. The common surface system covers the home play card, menu buttons, wallet, venue/cosmetic cards, match HUD, result dialog, and online lobby. The shop has tapered cue and miniature table previews. The table frame, cue shading, power rail and spin ball were polished; physics dimensions and hit geometry are unchanged.

The canvas expands and the 1040×690 logical layout is centred in the available viewport rather than clipped or stretched. Mouse/touch positions are transformed into the logical coordinate space; landscape cut-outs and actual mobile touch comfort remain to be checked. The coach highlights now match the vertical power rail and spin ball. Debug Replay has its own top-bar target so it no longer intercepts the menu button.

## Verification
- Local: Godot 4.8 stable (the only installed engine); C++20 native fixtures and the entire offline gate passed, including the new premium UI fixture.
- The local copy of the gate accepted 4.8 temporarily; the committed gate still requires the project's pinned 4.7.2 runtime.
- Replay simulation 10 digest unchanged: `9385aa2e0f1c1817`.
- 8-ball and 9-ball racks, 42/22 rules vectors, protocol, UI, localisation, progression and effects passed.
- New fixture checks aspect offsets, cached art, home navigation, online entry, shop and debug back navigation.
- No live online server test, visual screenshot review, phone install, asset comparison, APK, AAB or iOS export was performed. X11 was unavailable in this environment. The existing server and physics files are unchanged.
- Before release: run pinned Godot 4.7.2/Android CI; review all screens at 1040×690 and 2340×1080, including Arabic; test real phones, safe areas and frame pacing.
