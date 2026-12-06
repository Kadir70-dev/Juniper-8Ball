# UX audit (G1/G4)

Reference behaviour from public Miniclip help pages ([S3]–[S5] in feature-matrix.md); Juniper behaviour from
screenshots rendered under Xvfb (docs/research/shots/, docs/ux-premium/) and the fixture tests. Not checked on a phone.

## Findings and actions

| # | Area | Observation | Action this cycle |
| --- | --- | --- | --- |
| U1 | Modes | The reference groups special modes (9-ball, no guidelines, tournaments) behind one entry. Juniper had only 8-ball. | 9-Ball vs computer and 9-Ball two players on the venue screen (`nine_venues.png`). |
| U2 | HUD in 9-ball | Solids/stripes chips mean nothing in 9-ball. | Shows "Ball on: N" with the ball drawn next to the active player (`nine_midrack.png`). |
| U3 | Fine aim | The reference offers slow/normal/fast cue sensitivity. Juniper's fine aim speed was fixed. | Aim sensitivity setting; normal keeps the old speed (`settings_aim_sensitivity.png`). |
| U4 | Power input | The reference uses a pull-back power bar placeable left/right, horizontal or vertical. Juniper has a fixed horizontal slider at the bottom. | Backlog B2 (left-handed placement and pull-back gesture need phone testing first). |
| U5 | Aiming wheel | Reference has a side wheel for sub-degree aim. Juniper has ‹ › buttons with hold-to-repeat. | Backlog B3. |
| U6 | Tutorial replay | Reference can replay the controls tutorial from settings. Juniper's coach marks run once. | Backlog B4 (small). |
| U7 | Feedback effects | FOUL callout fades over ~1.3 s; when shots follow quickly (CPU), the previous callout can overlap the next note (visible in `nine_midrack.png`). | Noted; acceptable in real time, revisit with phone video. |
| U8 | RTL | Arabic/Urdu notes render right-to-left; new 9-ball strings render (`nine_midrack_ar.png`). | Translations are drafts; native review still needed. |
| U9 | Money | Reference tables charge coin entry fees and sell stat cues and random boxes. | Not copied: free entry, cosmetic-only cues, no random items (product rule). |

## Match-screen HUD pass (2026-12-06)

Reference: two owner-supplied screenshots of a commercial pool game's match screen (not stored in the repository). Adopted as
layout ideas only: player cards with avatars and pocketed-ball trays across the top, a coin chip between them, a vertical
power control on the right, a round cue-ball spin control, a long tapered cue and a shaded cloth. Not copied: artwork, icons,
avatars, rail ornaments, colours or text. Everything is drawn in code (client/hud.gd) and can be restyled or replaced.
Open: phone aspect ratios other than 1040x690 letterbox; no sound or animation change in this pass; avatars are generated
silhouettes until real profile pictures exist (needs a moderation decision before uploads).
