# Cinematic premium UI pass — 2026-12-16

This is the second pass on PR #17. Original art, never a replica of an existing game interface.

## Implemented
- A real cinematic home screen using original ImageGen art, a prominent Play / Online action group, seven live navigation tiles with code-native stroke icons, an accessible labelled daily reward and wallet.
- Art is decoded from a compressed 95,886-byte WebP asset (`client/art/club_lounge.webp.bin`, 1599×900). The .bin suffix preserves raw bytes in export packs.
- Physically inspired layered highlights on 16 cached ball sprites, procedural woven felt and walnut rail textures, cue catalogue previews and miniature venue tables. The projection remains top-down 2.5D: no claim of an entirely 3D gameplay renderer.
- Cached card styles, 200 ms presentation-only navigation fade (respects reduced-motion setting), improved knockout-bracket connecting lines and result ornament. Core simulation and multiplayer protocol untouched.

ImageGen prompt: original cinematic home-screen background for Juniper Billiard Club, a luxurious modern private billiards lounge, emerald felt, dark walnut and brass, warm overhead lamps, dim charcoal left third for the live controls; no interface, logo or text. Built-in ImageGen, output compressed to WebP for the shipped project.

## Verification
- Local full offline regression with installed Godot 4.8 passed (temporary local version allowance; repository gate stays pinned to 4.7.2). Replay sim 10 digest `9385aa2e0f1c1817` unchanged.
- Expanded premium fixture validates material/asset decode, 16 cached ball sprites, original logical coordinate geometry, non-overlapping home hit areas, five language navigation routes, key screens, reduced motion, and back navigation.
- Android export PCK produced; localization and cinematic asset decoding from the exported pack passed. This is not a signed APK.
- Asset and code changes must still be reviewed in a real Godot display. This workspace denies X11 listener sockets; no actual rendered game screenshots, live online session, physical phone FPS/touch testing, signed APK or iOS build were obtained. AAA-quality is an art direction goal, not a completed external quality certification.
