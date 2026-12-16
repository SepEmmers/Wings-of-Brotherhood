# Hard-Won Blender 4.5 -> Godot 4.3 (`gl_compatibility`) 3D Craft Guide

Concrete engineering & visual-craft lessons discovered and verified through live multi-iteration Blender-to-Godot production work on *Wings of the Brotherhood* (`Village3DPoC`). Follow every rule below to avoid amateur CG traps.

---

## 1. Ground References in Canonical Game Assets First
- **NEVER generate generic AI concept art without feeding in the project's actual sprites, screenshots, and lore rules.** Generic prompts produce off-canon medieval outfits, wrong palettes, and hallucinated anatomy.
- Always pass existing canonical sprites/screenshots (`assets/sprites/*.png`, `tools/audit_shots/*.png`, `.agents/rules/story-and-lore-continuity.md`) as direct visual references before authoring 3D models.

## 2. Blender Linear Color Space Trap (HUGE!)
- Blender's `Principled BSDF` `Base Color` and `Emission Color` sockets expect **LINEAR RGB**, NOT sRGB!
- Passing sRGB values directly (e.g., `(0.82, 0.63, 0.50)` for skin or `(0.15, 0.37, 0.25)` for emerald cloth) washes characters out into ghost-pale pastels and turns rich amber windows into flat cream-white.
- **Rule:** Always convert intuitive sRGB palette colors through `srgb_to_linear(c) = c/12.92 if c <= 0.04045 else ((c+0.055)/1.055)**2.4` before setting `Base Color` or `Emission Color` in Python!

## 3. Coordinate Axis, Collision Suffixes & Multi-Material Binding
- **Forward Axis (Verified):** With `export_yup=True`, Blender **`-Y`** front maps to Godot **`+Z`** front (`+Z` up -> `+Y` up). Facing a direction `dir` in Godot uses `atan2(dir.x, dir.z)`.
- **Collision Suffixes:** Use **`-colonly`** for invisible static collision proxies inside `.glb` (NEVER `-col`, which renders the collision box visibly on top of your mesh!).
- **Multi-Material Preservation:** Always append all materials to `mesh.materials` **BEFORE** calling `bm.to_mesh(mesh)` and NEVER call `obj.data.materials.clear()` afterwards, otherwise Blender resets every polygon's `material_index` to `0`.
- **Clean glTF Tangents:** Always apply a `TRIANGULATE` modifier (`quad_method='BEAUTY'`, `ngon_method='BEAUTY'`) before export so Godot computes tangents with zero n-gon warnings.

## 4. Zero-Cost Crevice Depth in `gl_compatibility`: BVH Raycast Vertex-Color AO
- Godot 4.3's `gl_compatibility` renderer has NO real-time SSAO. Un-occluded 3D buildings and props look flat and "floating" on the ground.
- **Solution (`bake_collection_vertex_ao`):**
  1. Collapse/apply modifiers cleanly onto mesh data (`meshes.new_from_object`).
  2. Build one unified world-space `mathutils.bvhtree.BVHTree.FromPolygons(...)` across all solid meshes in the asset (~0.08s in C!).
  3. Cast a 16–24-ray Fibonacci hemisphere around each vertex normal + add gentle ground-contact darkening near `Z = 0.0` and downward-facing underside darkening (`wn.z < -0.25`).
  4. Write results into a `BYTE_COLOR` `CORNER` color attribute named `"Col"`.
  5. Wire `ShaderNodeVertexColor("Col") -> ShaderNodeMix(MULTIPLY) -> Principled BSDF Base Color` and export with `export_vertex_color="MATERIAL"`, `export_all_vertex_colors=True`.
  6. In Godot's asset loader, auto-enable `bmat.vertex_color_use_as_albedo = true` and `bmat.vertex_color_is_srgb = true` on every mesh surface containing `Mesh.ARRAY_FORMAT_COLOR`.

## 5. Stylized Foliage: Alpha Leaf-Cluster Cards + Radial Normals (Never Balloon Spheres!)
- Stacked icospheres read immediately as cheap toy trees.
- **Production Recipe:**
  1. Build organic gnarled trunks & branching limbs with continuous swept `bm_add_loft_tube` profiles + furrowed bark PBR texture.
  2. Generate **alpha-cutout multi-leaf spray cards** (50–70 small distinct leaves arranged in airy sub-clusters with visible sky gaps — NEVER 3 giant leaves per card, and ALWAYS dilate leaf RGB outward into transparent pixels so mipmapping never bleeds black halos!).
  3. Place 100–160 gently curved 2×2-quad leaf cards across billowing canopy pads.
  4. Override vertex normals with **outward radial normals** (`mesh.normals_split_custom_set`) pointing away from each canopy pad center (slightly biased `+Z` upward) + paint an inner-shade-to-sunlit-tip vertex color gradient (`paint_foliage_vertex_gradient`).
  5. In Godot, force `TRANSPARENCY_ALPHA_SCISSOR` (`alpha_scissor_threshold = 0.44`) + `CULL_DISABLED` so foliage renders crisp with zero transparency-sorting artifacts.

## 6. Organic Sculpted Characters & Creatures (No Peg-Legs, No Subsurf Gear Blur!)
- **Never assemble characters from isolated cylinders & box feet.**
- **Continuous Lofted Anatomy:** Build torsos, heads, continuous arms (shoulder -> elbow -> forearm -> wrist), continuous legs (hip -> thigh -> knee -> calf -> boot), and sinuous dragon bodies/necks/tails/digitigrade limbs using multi-station `bm_add_loft_tube` with subtle `SUBSURF` (level 1).
- **Separate Hard-Surface Gear from Subsurf:** Never put belts, brass buckles, leather cuirasses, kettle helms, halberd blades, lanterns, or dragon forehead crests inside a `SUBSURF` mesh — Subsurf shrinks and rounds crisp weapons/buckles into soft ovals/blobs and pinches gaps between shafts and blades! Keep crisp gear as child objects with `subsurf_levels=0` and tight `BEVEL` (`0.002m–0.005m`).
- **Tailored Shoulders & Wing Roots:** Embed limb/wing pivots slightly inside the torso/shoulder boss (2–4cm overlap) with modest shoulder caps (never oversized spheres that look like puffed Tudor pads) so zero gaps open during walk/flap animation.
- **Clamped Emission Discipline:** Never put `emission_strength > 1.0` on metallic trim (gold armor, dragon wing spars, claws) or daylight windows — ACES tonemapping clips anything over `~1.2` to blinding flat white! Use rich metallic PBR (`metallic=0.86, roughness=0.26, emission_strength=0.14`) for burnished gold, and reserve stronger emission (`1.2–1.5`) strictly for tiny ember eyes, narrow ember seams, and lantern cores.

## 7. Architectural Depth & Live Godot Environment Craft
- **Architectural Checklist (What Separates Studio Assets from Flat Boxes):**
  - Dressed stone plinth + alternating corner stone quoins.
  - True overhanging jettied 2nd floor supported by carved oak corbel brackets.
  - Diagonal timber knee-braces inside half-timbered end bays.
  - Deeply recessed windows with protruding stone sills, dark timber casings, **3D cross-mullions placed strictly IN FRONT of the glass plane** (and glass placed cleanly proud of the main wall face so wall faces never occlude the glass!), and slightly angled open shutters.
  - Exposed wooden rafter tails under overhanging eaves, roof dormers, ridge caps, chimney pots, iron wall-anchors, flowerboxes, and climbing alpha-cutout ivy cards.
- **Godot 4.3 `gl_compatibility` Environment Checklist:**
  - **Unified Terrain Splatmap Shader:** Blend small realistic-scale cobblestones (`~2.2m` UV repeat), trodden dirt paths, and muted olive meadow grass with macro FBM brightness variation so tiling disappears.
  - **Triplanar Masonry (`uv1_triplanar = true`)** on long quay walls and coping stones to prevent stretched box UVs.
  - **Non-Axis-Aligned Water Waves:** Combine 4 rotated wave vectors (`dot(world_pos.xz, dir)`) instead of `sin(x)*cos(y)` (which produces obvious polka-dot grids!), plus Fresnel sky sheen and shoreline edge foam.
  - **Rolling Horizon Ring & Counter-Clockwise Winding:** Always verify `SurfaceTool` triangle winding (`[a, c, b, a, d, c]`) so terrain normals point `+Y` upward into the sun (inverted winding turns hills pitch-dark!). Frame the skyline with rolling hills, distant trees, and a focal landmark silhouette (e.g., church spire) fading into warm atmospheric fog.
  - **Gracefully Splayed Grass Clumps (`MultiMeshInstance3D`):** Fan 6–7 curved grass blades outward at `30°–55°` strictly on grass verges (never vertical needle cones poking through cobblestones!).

---

## 7. Skinned Blender 4.5 Armatures & NLA `AnimationPlayer` Export to Godot 4.3

1. **Always sculpt living characters in a relaxed ~35–38° A-pose (NEVER rigid primitive dolls with shoulder spheres):**
   - Start upper sleeves *flush inside* a continuous sloped shoulder yoke so there are zero protruding ball-joint seams from behind (3rd-person camera check!).
   - Bake geometry modifiers (`Subsurf`, `Triangulate`) and Vertex AO *before* attaching the `ARMATURE` modifier.
   - Keep razor-sharp hard-surface gear & creature crests (halberds, lanterns, dragon jaw, gold tail spearheads) in separate **un-Subsurfed** sibling meshes bound to the same `Armature` so Subsurf never shrinks blades or stretches teeth/mouth strings across joints.
2. **Character-Space Bone Animation (`R_local = R_rest.inv() @ R_char @ R_rest`):**
   - Converting intuitive character-space Euler deltas (`+X` Left, `-Y` Forward, `+Z` Up) through each bone's rest matrix eliminates bone-roll sign bugs across arms, knees, dragon inner/outer wings, and tail chains.
   - Split dragon wings into `WingInnerL/R` + `WingOuterL/R` with ~22% phase lag so outer wings tuck on upstroke and whip wide on downstroke.
3. **Mandatory Blender 4.5 Rigged GLB Export Flags:**
   - **NEVER set `export_apply=True`** when exporting an `Armature` + skinned `MESH` — it bakes away the `ARMATURE` modifier and destroys skinning!
   - Use `export_apply=False`, `export_skins=True`, `export_animations=True`, `export_animation_mode="NLA_TRACKS"`, `export_nla_strips=True`, `export_nla_strips_merged_animation_name=""`, `export_frame_step=1`.
   - Mute all NLA tracks while rendering isolated single-action studio QA previews (otherwise Blender blends all stacked NLA strips simultaneously!), then unmute all tracks before exporting.
4. **Godot 4.3 `AnimationPlayer` Loop & Crossfade Rules:**
   - Imported glTF NLA clips default to `Animation.LOOP_NONE`! On scene setup, explicitly set `anim.loop_mode = Animation.LOOP_LINEAR` on all locomotion/idle loops (`Idle`, `Walk`, `Run`, `Jump`, `CarryIdle`, `CarryWalk`, `Flee`, `FlyHover`, `FlyFast`, `GroundIdle`), keeping one-shots (`Roll`, `Greet`, `Shove`, `FlameBreath`) at `LOOP_NONE`.
   - Always use smooth crossfades (`play(clip, 0.16)`), scale `speed_scale` by ground velocity to prevent foot-sliding, randomize NPC start `seek()`, and layer subtle procedural turning bank + landing squash on `visual_root`.
5. **Seamless Procedural Horizon Rings (Zero Polar Wrap Seam):**
   - Never rely on `SurfaceTool.generate_normals()` across a wrapped polar ring (`ang = 0` vs `TAU`) — it splits normals along a sharp straight seam line! Use modular vertex indexing `(si + 1) % segs` and set exact analytical central-difference normals directly from the continuous heightfield `h(x, z)`.
6. **True Hollow Wells & Full-Height Building Stairs:**
   - Wells must use a watertight hollow annular masonry ring (`_add_hollow_stone_ring`) descending to recessed dark glossy water inside the shaft — never solid capped cylinders.
   - Exterior doors resting on stone foundation plinths (`0.60–0.68m`) must have multi-riser stepped stone staircases reaching flush to the door sill, with surrounding props kept clear of the steps.
