# Sprite Asset Tracker (Active Queue)

> **Purpose:** Lightweight active queue of `- [ ]` simple-box placeholders awaiting bespoke pixel art.
> Completed (`- [x]`) sprites (151 entries) live in `docs/archive/SPRITE_TRACKER_DONE.md`.
> `sprite_placeholders.py` checks **both** this file and `docs/archive/SPRITE_TRACKER_DONE.md`, so finished art is always protected.

## Workflow
1. **Feature agents:** Prefer modular kits (`kit_buildings.py`, `kit_npcs.py`, `kit_boy_carry.py` + `PlayerBoy.CARRY_PROPS`) first. For unique assets, add a `- [ ]` entry below (`filename`, `WxH`, callers, brief), add a box spec to `.agents/skills/pixel-art-generator/scripts/sprite_placeholders.py`, and run `generate_pixel_assets.py`.
2. **Sprite-Making Agent:** Replace `- [ ]` with finished art, remove its placeholder spec, flip to `- [x]`, and periodically move completed `- [x]` batches to `docs/archive/SPRITE_TRACKER_DONE.md`.

---

## Active Queue (`- [ ]`)

*(No unchecked placeholder sprites currently queued. Add new `- [ ]` entries here.)*
