# Wings of the Brotherhood — World Topology & Gate Reference

> **Full-3D Main Game Pivot (Current `main`):** `scenes/Main.tscn` now boots natively into Full-3D (Forward+) using `scripts/world3d/WorldAtlas3D.gd` (`2400m x 1600m` metric world). The complete legacy HD-2D game is archived intact on git branch `legacy-hd2d` / tag `v1.0-hd2d-archive`.
> - **Active Playable 3D Regions (All 4 NavMesh-Baked, Diegetic-Prompted & Seamlessly Linked):**
>   - `port_of_bruges` (*Port of Bruges — Chapter I*, `world_origin = Vector3(260, 0, 380)`, **canonical default boot region**): *De Zwaan* cog arrival & Clove Hitch mooring, Harbor Noticeboard, Bruges Ropewalk, Baker Pieter, Church Inquisitor pulpit, walk-in **Uncle Willem & Clara's Cottage** (GTA push-door), dawn watchman patrols, Brotherhood Ambush (*Virelai*), and **Zwin Canal Barge Bell-Post** (`[-9.8, 18.0]`) sailing to `ghent_city` (`barge_landing`) or `brabant_fens` (`smuggler`).
>   - `ghent_city` (*Grand City of Ghent — Korenlei & Gravensteen*, `280m x 280m`, `world_origin = Vector3(920, 0, 610)`): Twin Flemish stepped-gable guildhouse quays (Korenlei & Graslei) across the River Leie, arched **Sint-Michielsbrug** (`z = 0`), fortified **Gravensteen Castle Keep & Moat** (`[-56, -54]`, portcullis gatehouse, Stage-1 Moat Drainage Culvert `[-44, -44]`, Toll-Master's Gilded Silk Coffer `[-56, -56]`), **Vrijdagmarkt Bazaar** (`[54, -8]`), **Canal Toll-Chain & Winch** (`[13.5, -34.0]`) blocking the Brotherhood Smuggler Barge, 2 walk-in interiors (*The Crooked Loom Tavern* `[-44, 16]` & *Gravensteen Bailiff's Hall* `[64, -8]`), **Brabantpoort East Gate** (`[108, 4]` → `brabant_fens` `west_gate`), and **Korenlei River Barge Quay** (`[-15.5, 46]` → `brabant_fens` `smuggler` or `port_of_bruges` `barge_landing`).
>   - `brabant_fens` (*Brabant Mill-Weir & Reed-Fens — Flagship 3D Sandbox*, `384m x 384m`, `world_origin = Vector3(1140, 0, 910)`):
>     - **5 Sculpted Elevation Tiers (`-0.50m` to `+9.60m`)** carved by a sinuous NE→SW river + curving West Millrace loop (`BrabantTerrainMath3D.gd`, `data/brabant_fens_layout.json`).
>     - **Seamless Walk-In Interiors (GTA Push-Doors):** `Brabant Water-Mill Hall` (`[-54, 14]`, Dragon Shiny Hoard Mound, Homestead Ledger Desk, Rest Cot), `The Reed & Flagon Tavern` (`[26, -14]`, NPC shelter/gossip hub), `Bailiff's Guildhouse` (`[56, 6]`, Confiscated Evidence Chest & Bailiff bribery).
>     - **Key Landmarks & Translated Systems:** Water-Mill Homestead Island (`[-58, 14]`, 8 `FarmHomesteadManager` crop beds, 3 animated livestock pens, spinning Waterwheel, Dragon-Fired Copper Boiler Still, Overhead Rope-Pulley Chute, Lazy Hendrik, 4 Rube Goldberg Causeway Traps & Tax-Collector Raid Bell), Mill-Weir Crossroads (`[34, 10]`, Campfire & Butcher Roost `[18, 30]`, Ropewalk Knot Post `[12, 22]`, Timber Hoist Crane `[52, -34]`, rideable Flemish Warhorse `[32, 24]`, Cloak Dye Tub `[44, 22]`, Wanted Posters & Alarm Bells), Inquisitor Weir-Bastion & Blood-Barge Quay (`[64, -84]`, Caper #1 Weir Sluice Winch + Stage-1 Culvert + Blood Reliquary), NW Noble Pasture (`[-90, -82]`, Caper #2 Prize Flemish Bull), SW Smuggler's Reed Quay (`[-56, 88]`, Caper #3 Moonshine Run & inter-region River Barge travel to `ghent_city`, `port_of_bruges`, or `heverlee_valley`), SE St. Dymphna's Ridge (`[102, 86]`, Parish Church, Post-Windmill & Ancient Golden Dragon Shrine `[92, 74]`), **East Steenweg Archway** (`[122, 10]` → `heverlee_valley` `west_gate`), and **West Ghent Causeway Archway** (`[-104, 14]` → `ghent_city` `brabant_gate`).
>   - `heverlee_valley` (*Heverlee Mill-Crossroads*, `304m x 304m`, `world_origin = Vector3(1340, 0, 820)`):
>     - **Seamless Walk-In Interiors (GTA Push-Doors):** `Boy's Cottage` (`[27.0, -18.5]`, Hoard Alcove), `The Golden Goose Tavern` (`[-11.2, -10.8]`, Rain/Evening shelter).
>     - **Key Landmarks & Portal:** Market Square (`[0, 0]`), West Farmstead (`[-98, 16]`, 4 crop beds + Copper Still pad), Windmill Ridge (`[82, -18]`), Church Hill (`[-16, -110]`), South Canal Lock (`[16, 88]`), Tithe-Cart Camp (`[28.5, 62]`), and **West Steenweg Archway** (`[-71.5, 17.2]` → `brabant_fens` `east_gate`).
> - **Reserved Kingdom Atlas Slots:** `bruges_city`, `louvain_city`, `old_heverlee_woods`, `meuse_crossroads`, `namur_citadel`, `sanctuary_cliffs`.

> **Purpose:** Authoritative spatial map and **1:1 bidirectional gate registry** for all interconnected regions, interiors, and aerial routes. Consult and update this file whenever adding a region, shifting a gate coordinate, or extending the overworld.

---

## 1. Macro Geography (ASCII World Layout)

All connected Flemish coast regions sit in strict compass alignment: walking out through Gate $X$ from Region $A$ into Region $B$ places you just outside Gate $X$'s return trigger in Region $B$, and walking straight back returns to Region $A$ (never to a third region).

```text
               ZWIN ESTUARY / NORTH SEA (West)
                         ~  ~  ~
    +-------------------------------+       +-------------------------------+       +------------------------+
    |    WALLED CITY OF BRUGES      |       |       BRUGES OUTSKIRTS        |       |  BROTHERHOOD SANCTUARY |
    |         "bruges_city"         |       |          "outskirts"          |       |       "sanctuary"      |
    |         2880 x 2160           |       |          2400 x 1140          |       |       1800 x 1140      |
    |                               |       |                               |       |                        |
    |               [East Gate] ===>+=====> | [West Gate]  == [Zwin Bridge] | ====> | [West Cliff Trail]     |
    |                 (x=2768,1258) |       |  (x=0,504)     (Tollhouse)    |       |  (x=0,416..624)        |
    |                               |       |       |                       |       |                        |
    |       [South Port Gate]       |       |   (Towpath)                   |       |      (Virelai Wing     |
    |         (x=1386,1996)         |       |       v                       |       |       Sorties)         |
    +---------------+---------------+       | [SW Port Towpath]             |       +-----------+------------+
                    ^                       |   (x=320,1056)                |                   |
                    |                       +---------------+---------------+                   | (airborne
                    v                                       ^                                   |  sortie:
    +---------------+---------------------------------------+---------------+                   |  "flight")
    | [NW City Gate] (x=676,0)              [NE Towpath Gate] (x=1484,0)    |                   v
    |                          PORT OF BRUGES ("bruges")                    |       +------------------------+
    |                               1600 x 1040                             |       |   WHISPERING PINES     |
    |                                                                       |       |        "wilds"         |
    |   ~ De Zwaan ~   Quay & Warehouse    Ropewalk      [Cottage Door]     |       |      2880 x 2160       |
    |                                                     (x=1280,846)      |       |                        |
    |                                                          |            |       |  [Watchtower Outpost]  |
    +----------------------------------------------------------+------------+       |    (x=2620,255)        |
                                                               v                    +-----------+------------+
                                                +--------------+------------+                   |
                                                | WILLEM'S COTTAGE ("house")|                   v
                                                |   Interior (346..934 x    |       +-----------+------------+
                                                |    148..554 / 1280x720)   |       |  WATCHTOWER HEARTH     |
                                                +---------------------------+       | ("hearth", 1280x720)   |
                                                                                    +------------------------+
```

### 1.2 Kingdom Campaign Charter Overview (Flanders → Brabant → Meuse)

Charted in View Mode `2` (**Kingdom Charter**) of the `[M]` chart via `WorldRealmChartData.gd` + `WorldRealmChartDraw.gd`, connecting Book I Flanders seamlessly into Book II+ inland Belgium:

```text
  [COUNTY OF FLANDERS]            [SCHELDT / LEIE]               [DUCHY OF BRABANT]               [HESBAYE & NAMUR]             [MEUSE BORDERLANDS]
  Port & City of Bruges           Grand Metropolis of Ghent      Brabant Reed-Fens                Meuse Crossroads & Hesbaye    Ardennes Mist-Gorges
    ↔ Bruges Outskirts      ──►     ("ghent_city", 5760×4320) ──►  ("brabant_fens")        ──►      ("meuse_crossroads")  ──►     ("ardennes_ridge")
    ↔ Sanctuary Cliffs              ↔ 8 Cutaway Interiors            │                                │                           │
    ↔ Whispering Pines                ("ghent_interiors")            ▼                                ▼                           ▼
                                                                 Louvain (Dijle)                  Namur Cliff-Citadel           Meuse Blood-Citadel
                                                                   ("louvain")                      ("namur_citadel")             ("blood_citadel")
                                                                     │
                                                                     ▼
                                                                 Old Heverlee Woods & Shrine
                                                                   ("old_heverlee")
```

- **Overland & Aerial Links:** Solid ink roads follow Flanders coast -> Brabant Fens -> Louvain -> Old Heverlee -> Hesbaye -> Namur -> Ardennes -> Blood-Citadel; teal dashed corridors mark Virelai wing sorties; silver dotted curves track Kestrel courier dispatches between Captain Anna and the Boy.
- **Discovery State:** Visiting any region (`ForestMapPanel.set_player_location`) automatically unlocks its `REALM_NODES` pin via `GameState.unlock_realm_node(node_id)`, while later Book II frontier provinces remain faint uncharted mist seals until reached or unlocked in the campaign.

### 1.3 Unified Seamless Open-World Coordinate Atlas (`19,670 × 7,812 px`)

Canonical source of truth: `scripts/world/WorldAtlasData.gd` (see also `docs/OPEN_WORLD_ARCHITECTURE.md`). All **10 Tier-1 Overworld regions** occupy non-overlapping rectangles inside a single global 2D coordinate plane (`OVERWORLD_BOUNDS = Rect2(0, 0, 19670, 7812)`, flight bounds `Rect2(-720, -720, 21110, 9252)`), mapped to the unified persistent `HD2DWorldHost` 3D space at `CANONICAL_PX_PER_M = 36.0` around `GLOBAL_3D_ORIGIN_2D = Vector2(9835, 3906)`.

| Region ID | Display Name | Global Origin `(x, y)` | Size `(w × h)` | Scale (`px/m`) | Local Default Spawn |
| :--- | :--- | :--- | :--- | ---: | :--- |
| `bruges_city` | Walled City of Bruges | `(0, 0)` | `2880 × 2160` | `36.0` | `(1440, 1960)` |
| `bruges` | Port of Bruges | `(720, 2520)` | `1600 × 1040` | `36.0` | `(720, 120)` |
| `outskirts` | Bruges Coastal Outskirts | `(2880, 744)` | `2400 × 1140` | `36.0` | `(108, 560)` |
| `sanctuary` | Brotherhood Sanctuary | `(5280, 744)` | `1800 × 1140` | `36.0` | `(235, 515)` |
| `wilds` | Whispering Pines | `(7920, 0)` | `2880 × 2160` | `36.0` | `(270, 1890)` |
| `ghent_city` | Grand Metropolis of Ghent | `(5040, 2880)` | `5760 × 4320` | `36.0` | `(2860, 1568)` |
| `brabant_fens` | Brabant Reed-Fens | `(11520, 3750)` | `2160 × 1440` | `36.0` | `(924, 706)` |
| `louvain` | Louvain | `(14400, 3420)` | `2100 × 2100` | `36.0` | `(226, 1040)` |
| `old_heverlee` | Old Heverlee Woods | `(14350, 5880)` | `2200 × 1500` | `36.0` | `(1100, 128)` |
| `meuse_crossroads` | Meuse Crossroads | `(17270, 6212)` | `2400 × 1600` | `36.0` | `(470, 740)` |

**Borderland Connectors (`C1..C9`, `scripts/world/BorderlandConnectorLayer.gd`):**

| ID | Name | Global `Rect2` | Biome | Connects / Story Gate |
| :--- | :--- | :--- | :--- | :--- |
| `C1` | Bruges South Moat Causeway | `(720, 2160, 1600, 360)` | `moat_canal` | `bruges_city` South ↔ `bruges` North |
| `C2` | Bruges SE Moat Towpath | `(2320, 1884, 1440, 1676)` | `coastal_meadow` | `bruges` NE ↔ `outskirts` SW ↔ `C3` |
| `C3` | Bruges–Ghent Canal Causeway | `(2320, 3560, 2720, 1440)` | `canal_dike` | `C2` ↔ `ghent_city` West `Brugsepoort` (`book1_ghent_toll_chain` gate) |
| `C4` | Sanctuary–Pines Gorge Trail | `(7080, 744, 840, 1140)` | `pine_gorge` | `sanctuary` East ↔ `wilds` West |
| `C5` | North Ghent Forest & Pines Spur | `(5040, 1884, 5760, 996)` | `pine_woods` | `wilds` South ↔ `ghent_city` North |
| `C6` | Scheldt–Dijle Marsh Causeway | `(10800, 3750, 720, 1440)` | `reed_fens` | `ghent_city` East `Brabantpoort` ↔ `brabant_fens` West |
| `C7` | Dijle Approach Dike Bridge | `(13680, 3420, 720, 2100)` | `river_dike` | `brabant_fens` East ↔ `louvain` West `Brusselsepoort` |
| `C8` | Naamsepoort Oak Trailhead | `(14350, 5520, 2200, 360)` | `oak_woods` | `louvain` South `Naamsepoort` ↔ `old_heverlee` North |
| `C9` | Hesbaye Woodland Highroad | `(16550, 5880, 720, 1932)` | `hesbaye_woods` | `old_heverlee` East ↔ `meuse_crossroads` West |

- **Tier-2 Cutaway Interiors** (`house`, `hearth`, `louvain_catacombs`, `old_heverlee_shrine`, `ghent_interiors`) pause `HD2DWorldHost` (`UPDATE_DISABLED`) on entry and resume it seamlessly on exit without rebuilding mounted overworld chunks.
- **Tier-3 Special/Scripted Instances** (`flight`, `anna_ch1_sanctuary`, `anna_ch1_raid`, `custom_dungeon`, `rage_proving_grounds`) run in standalone isolated region mode.

---

## 2. 1:1 Bidirectional Walk-Portal & Doorway Registry

Every seamless border walk-portal uses `RegionBase.register_walk_portal(id, rect, move_dir_hint, callback, sign_label, banner_title, banner_sub)` with `portal_cooldown` protection, proximity archway directional silhouettes, a `0.18s` camera fade-in + `BorderBannerPanel` oak signboard upon crossing, and spawns the arriving player outside the opposite trigger box. During Chapter 1 (`current_step < ACT2_SANCTUARY`), Port exit gates check `is_portal_unlocked(id)` so customs guards stop early skips cleanly before Act 4 free roam opens.

### 2.1 Bruges Coast Overworld & Interiors

| Connection | From Region | Portal ID | Trigger `Rect2` | `move_dir_hint` | Lands in Region | Spawn `Vector2` | Facing | Paired Return ID | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Port NW ↔ City South** | `bruges` | `north_city_gate` | `Rect2(676, 0, 88, 38)` | `Vector2.UP` | `bruges_city` | `(1440, 1960)` | `Vector2.UP` | `city_south_exit` | Between Warehouse & Ropewalk (`x=720`); Chapter 1 customs-locked by Gatewarden Maerten until `ACT2_SANCTUARY` |
| **City South ↔ Port NW** | `bruges_city` | `city_south_exit` | `Rect2(1386, 1996, 108, 72)` | `Vector2.DOWN` | `bruges` | `(720, 68)` | `Vector2.DOWN` | `north_city_gate` | Steenstraat / South Bastion Gate |
| **Port NE ↔ Outskirts SW** | `bruges` | `ne_outskirts_gate` | `Rect2(1482, 0, 88, 38)` | `Vector2.UP` | `outskirts` | `(380, 1018)` | `Vector2.UP` | `outskirts_south_port` | East of Ropewalk (`x=1482..1570`); Chapter 1 toll-locked by Customsman Dirk until `ACT2_SANCTUARY` |
| **Outskirts SW ↔ Port NE** | `outskirts` | `outskirts_south_port` | `Rect2(320, 1056, 120, 84)` | `Vector2.DOWN` | `bruges` | `(1528, 68)` | `Vector2.DOWN` | `ne_outskirts_gate` | Dirt towpath south from Crossroads |
| **City East ↔ Outskirts West** | `bruges_city` | `city_east_exit` | `Rect2(2768, 1258, 96, 92)` | `Vector2.RIGHT` | `outskirts` | `(96, 560)` | `Vector2.RIGHT` | `outskirts_west_city` | Crosses East Moat to Causeway |
| **Outskirts West ↔ City East** | `outskirts` | `outskirts_west_city` | `Rect2(0, 504, 84, 112)` | `Vector2.LEFT` | `bruges_city` | `(2716, 1304)` | `Vector2.LEFT` | `city_east_exit` | Cobble approach west of Tollhouse |
| **Outskirts East ↔ Sanctuary** | `outskirts` | `outskirts_east_sanctuary` | `Rect2(2308, 444, 92, 148)` | `Vector2.RIGHT` | `sanctuary` | `(132, 515)` | `Vector2.RIGHT` | `act4_west_gate` | Dune trail past Zwin Bridge |
| **Sanctuary ↔ Outskirts East** | `sanctuary` | `act4_west_gate` | `Rect2(0, 416, 108, 208)` | `Vector2.LEFT` | `outskirts` | `(2272, 520)` | `Vector2.LEFT` | `outskirts_east_sanctuary` | Active in `sanctuary_phase == 4` prior to `city_bounty_overheard` |
| **Port Cottage ↔ Inside** | `bruges` | `house_door` | `Rect2(1282, 842, 60, 36)` | `Vector2.UP` | `house` | `(640, 455)` | `Vector2.UP` | `house_exit` | Uncle Willem & Clara's cottage |
| **Cottage Inside ↔ Port** | `house` | `house_exit` | `Rect2(610, 524, 60, 34)` | `Vector2.DOWN` | `bruges` | `(1310, 902)` | `Vector2.DOWN` | `house_door` | Threshold onto cottage cobblestone step |

### 2.2 Frontier Borderlands

| Connection | From Region | Portal ID | Trigger `Rect2` | `move_dir_hint` | Lands in Region | Spawn `Vector2` | Facing | Paired Return ID | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Wilds Outpost ↔ Hearth** | `wilds` | `wilds_outpost` | `Rect2(2578, 231, 84, 52)` (`OUTPOST_POS=(2620,255)`) | `Vector2.UP` | `hearth` | Inside Watchtower | `Vector2.UP` | `hearth_door` | Triggers interior egg-warming cutscene |
| **Hearth ↔ Wilds Outpost** | `hearth` | `hearth_door` | `Rect2(610, 470, 60, 38)` | `Vector2.DOWN` | `wilds` | `(1380, 225)` | `Vector2.DOWN` | `wilds_outpost` | Active during `ACT3_EGG_TREK`; talking to Anna after warming rides Virelai to `sanctuary` `(342, 504)` |

### 2.3 Scripted Narrative & Aerial Transitions

- **`PortOfBrugesAmbush` -> `house` -> `sanctuary`:** Church betrayal / ambush capture cuts to `house` `(640, 445)` during `SNITCH_TO_CHURCH`, then rescue flies/transitions to `sanctuary` (`arrival_cutscene: true`).
- **`sanctuary` -> `flight` -> `wilds` -> `hearth` -> `sanctuary`:** Brotherhood sorties (`sortie: 1` returns to `sanctuary` `(465, 440)`; `sortie: 2` crash-lands in `wilds`; Watchtower Hearth flies back to `sanctuary` `(342, 504)` with `act4_debate_intro: true`).
- **`SanctuaryAct4` Finale -> `brabant_fens`:** Completing Kestrel's midnight Sanctuary escape advances via `"Continue to Book II: Brabant Fens"` into `brabant_fens` (`book2_intro: true`).

### 2.4 Brabant Province & Dijle Basin (Book II Act I)

| Connection | From Region | Portal ID | Trigger `Rect2` | `move_dir_hint` | Lands in Region | Spawn `Vector2` | Facing | Paired Return ID | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Brabant East ↔ Louvain West** | `brabant_fens` | `brabant_to_louvain` | `Rect2(2092, 650, 68, 128)` | `Vector2.RIGHT` | `louvain` | `(226, 1040)` | `Vector2.RIGHT` | `louvain_west_fens` | Locked behind Mill Sluice Gate until Hatchling Vent Crawl (`brabant_vent_unlocked`) |
| **Louvain West ↔ Brabant East** | `louvain` | `louvain_west_fens` | `Rect2(60, 976, 52, 128)` | `Vector2.LEFT` | `brabant_fens` | `(2040, 710)` | `Vector2.LEFT` | `brabant_to_louvain` | Exits through Brusselsepoort west onto the Dijle dike bridge |
| **Louvain Cloister ↔ Cathedral** | `louvain` | `louvain_to_catacombs` | `Rect2(1382, 462, 56, 32)` | `Vector2.UP` | `louvain_catacombs` | `(480, 732)` | `Vector2.UP` | `NAVE_EXIT_RECT` | Cathedral sits enclosed inside the 4-walled Cloister; opens after Drain Vent Crawl (`louvain_vent_opened`) |
| **Cathedral ↔ Louvain Cloister** | `louvain_catacombs` | `NAVE_EXIT_RECT` | `Rect2(444, 772, 72, 34)` | `Vector2.DOWN` | `louvain` | `(1410, 516)` | `Vector2.DOWN` | `louvain_to_catacombs` | Houses 3 floors: Nave candles -> Crypt push-graves & traps -> Hidden Library dated decrees (`louvain_archive_read`) |
| **Louvain South ↔ Old Heverlee North** | `louvain` | `louvain_south_heverlee` | `Rect2(986, 1986, 128, 70)` | `Vector2.DOWN` | `old_heverlee` | `(1100, 128)` | `Vector2.DOWN` | `hev_to_louvain` | Exits Naamsepoort south; unlocks upon winning Abbey Breakout & Golden Resonance burst (`louvain_breakout_won`) |
| **Old Heverlee North ↔ Louvain South** | `old_heverlee` | `hev_to_louvain` | `Rect2(1036, 12, 128, 66)` | `Vector2.UP` | `louvain` | `(1050, 1924)` | `Vector2.UP` | `louvain_south_heverlee` | Trailhead leading north back into Louvain's Naamsepoort gate |
| **Old Heverlee ↔ Golden Shrine** | `old_heverlee` | `hev_to_shrine` | `Rect2(1100, 1044, 80, 56)` | `Vector2.UP` | `old_heverlee_shrine` | `(328, 742)` | `Vector2.UP` | `shrine_exit_south` | Unlocks after burning dry shrine brambles with Hatchling Ember Puff (`heverlee_briar_burned`) |
| **Golden Shrine ↔ Old Heverlee** | `old_heverlee_shrine` | `shrine_exit_south` | `Rect2(288, 768, 80, 44)` | `Vector2.DOWN` | `old_heverlee` | `(1140, 1166)` | `Vector2.DOWN` | `hev_to_shrine` | Returns south outside the Shrine archway |
| **Golden Shrine Escape → Overlook** | `old_heverlee_shrine` | `shrine_escape_east` | `Rect2(1416, 444, 68, 72)` | `Vector2.RIGHT` | `old_heverlee` | `(1690, 1110)` | `Vector2.RIGHT` | `—` | Unlocks after claiming `Old Heverlee Shrine Key` (`boy_heverlee_relic_found`); emerges beside Kestrel cliffside roost |
| **Overlook Kestrel → Anna Ch. 1** | `old_heverlee` | *(dispatch handoff)* | Cliff Fire / Kestrel Rock | `—` | `anna_ch1_sanctuary` | `(460, 470)` | `Vector2.UP` | `—` | Transitions perspective to Captain Anna -> `anna_ch1_raid` (*Virelai* Blood-Barge Convoy Raid) -> Act I Finale |
| **Old Heverlee East ↔ Meuse Crossroads** | `old_heverlee` | `hev_to_meuse` | `Rect2(2124, 1020, 76, 128)` | `Vector2.RIGHT` | `meuse_crossroads` | `(128, 752)` | `Vector2.RIGHT` | `meuse_to_heverlee` | Woodland border spur east of Overlook Campfire leading onto the King's Highroad toward The Gilded Boar Inn & Meuse Toll-Bridge |
| **Meuse Crossroads ↔ Old Heverlee East** | `meuse_crossroads` | `meuse_to_heverlee` | `Rect2(0, 680, 74, 144)` | `Vector2.LEFT` | `old_heverlee` | `(2064, 1084)` | `Vector2.LEFT` | `hev_to_meuse` | West Highroad gate returning cleanly into Old Heverlee Woods east clearing |
| **Brabant West ↔ Ghent East** | `brabant_fens` | `brabant_west_ghent` | `Rect2(132, 650, 56, 120)` | `Vector2.LEFT` | `ghent_city` | `(5520, 1580)` | `Vector2.LEFT` | `ghent_east_brabant` | West landing causeway leading onto the Brabantpoort East Gate of Ghent |
| **Ghent East ↔ Brabant West** | `ghent_city` | `ghent_east_brabant` | `Rect2(5620, 1480, 100, 200)` | `Vector2.RIGHT` | `brabant_fens` | `(226, 708)` | `Vector2.RIGHT` | `brabant_west_ghent` | Brabantpoort East Gatehouse returning cleanly onto the Brabant Fens west pier |
| **RAGE Proving Grounds → Bruges South** | `rage_proving_grounds` | `proving_to_bruges` | `Rect2(1832, 550, 88, 140)` | `Vector2.RIGHT` | `bruges_city` | `(1440, 1940)` | `Vector2.UP` | `—` | `[F1]` C++20 RAGE HD-2D showcase gate transferring driven carts & pursuing guards seamlessly into Walled Bruges |

### 2.5 Grand Metropolis of Ghent (`ghent_city`, `5760 × 4320`, 10 Districts) ↔ 8 Cutaway Interiors (`ghent_interiors`, `3840 × 1440`)

Ghent spans **10 districts**: (1) Gravensteen Fortress, (2) Patershol Quarter, (3) Vrijdagmarkt Bazaar, (4) Korenlei & Graslei, (5) The Three Towers, (6) Foundry & Powder Row, (7) St. Elisabeth Beguinage, (8) Guild-Pit Arena, (9) Scheldt Docks & Ghent Vault, and (10) City Gatehouses (`Brugsepoort`, `Brabantpoort`, `Kortrijkpoort`).

| Interior Wing (`ghent_interiors`) | Entry Kind | Exterior Trigger `Rect2` (`ghent_city`) | Exterior Return Spawn | Return Facing | Interior Cell (`960 × 720`) | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **The Crooked Loom Tavern** (`tavern`) | `door` | `Rect2(2922, 594, 60, 26)` | `(2952, 662)` | `Vector2.DOWN` | Col 0, Row 0 | Patershol tavern, Fence Joris & backroom booth |
| **Gravensteen Bailiff's Hall** (`gravensteen`) | `door` | `Rect2(686, 570, 68, 28)` | `(720, 642)` | `Vector2.DOWN` | Col 1, Row 0 | Count's Keep hall & Confiscated Evidence Chest |
| **Gravensteen Bailiff's Hall** (`gravensteen`) | `culvert` | `Rect2(356, 604, 52, 44)` | `(452, 626)` | `Vector2.RIGHT` | Col 1, Row 0 | West moat drainage culvert bypass |
| **Underground Ghent Vault** (`ghent_vault`) | `door` | `Rect2(4928, 3488, 68, 24)` | `(4880, 3556)` | `Vector2.DOWN` | Col 2, Row 0 | Main north strongroom door (guarded) |
| **Underground Ghent Vault** (`ghent_vault`) | `culvert` | `Rect2(4934, 3740, 52, 40)` | `(4960, 3822)` | `Vector2.DOWN` | Col 2, Row 0 | South Hatchling vent-crawl underpass (auto-unbars gate) |
| **Underground Ghent Vault** (`ghent_vault`) | `breach` | `Rect2(4572, 3440, 44, 80)` | `(4526, 3480)` | `Vector2.LEFT` | Col 2, Row 0 | West powder-keg breachable masonry wall |
| **St. Bavo's Cathedral** (`st_bavo`) | `door` | `Rect2(3226, 2904, 28, 64)` | `(3176, 2936)` | `Vector2.LEFT` | Col 3, Row 0 | Gothic nave, god-rays, candelabras & confessional cipher |
| **Ghent Belfry** (`belfry`) | `door` | `Rect2(3284, 2396, 64, 28)` | `(3316, 2468)` | `Vector2.DOWN` | Col 0, Row 1 | Clockwork bell-chamber, Great Bell Roland & Charter Strongbox |
| **Groot Vleeshuis** (`vleeshuis`) | `door` | `Rect2(3290, 1892, 68, 26)` | `(3324, 1962)` | `Vector2.DOWN` | Col 1, Row 1 | Timber-truss meat hall & ButcherMinigamePanel carving block |
| **Master Smith's Foundry** (`foundry`) | `door` | `Rect2(804, 2106, 64, 26)` | `(836, 2178)` | `Vector2.DOWN` | Col 2, Row 1 | Blast-furnace, anvil & stealable Copper Boilers |
| **St. Elisabeth Beguinage** (`beguinage`) | `door` | `Rect2(4652, 2064, 68, 26)` | `(4686, 2136)` | `Vector2.DOWN` | Col 3, Row 1 | Infirmary chapel, apothecary & 4-hour Rest Cot |
| **St. Elisabeth Beguinage** (`beguinage`) | `culvert` | `Rect2(4808, 2816, 52, 44)` | `(4904, 2838)` | `Vector2.RIGHT` | Col 3, Row 1 | Hidden cellar culvert beneath the apothecary |

### 2.6 Diegetic River Barge Waterway Network (`RiverTravelSystem.gd` + `HD2DRiverBarge.gd`)

Six moored timber river-barges and brass quay bell-posts connect the navigable Flemish, Brabant, and Meuse waterways (`Book I`: Port of Bruges ↔ Bruges City; `Book II / Free Travel`: all 6 landings) with a scenic animated departure & arrival barge glide:

| Waterway Landing | Region ID | Pier Bell-Post (`local`) | Water Barge Dock (`local`) | Arrival Facing | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Port of Bruges — Zwin Harbor Quay** | `bruges` | `(268, 720)` | `(148, 720)` | `Vector2.RIGHT` | Open west harbor basin south of Act 1 ship (`Book I` accessible) |
| **Bruges — South Gate Canal Wharf** | `bruges_city` | `(1310, 2194)` | `(1260, 2310)` | `Vector2.RIGHT` | Walkable oak timber jetty west of Bruges South Gate Bridge over continuous C1 Canal (`Book I` accessible) |
| **Ghent — Korenlei River Landing** | `ghent_city` | `(2572, 1940)` | `(2680, 1940)` | `Vector2.LEFT` | Open Korenlei reach clear of Sint-Michielsbrug & Grasbrug |
| **Brabant Reed-Fens — Mill Weir Pier** | `brabant_fens` | `(174, 708)` | `(88, 708)` | `Vector2.RIGHT` | Western timber landing pier beside reed estuary |
| **Louvain — Dijle Vismarkt Quay** | `louvain` | `(582, 856)` | `(512, 856)` | `Vector2.RIGHT` | Vismarkt inner Dijle harbor basin, clear of bridges |
| **Meuse Crossroads — Toll-Bridge Landing** | `meuse_crossroads` | `(1002, 980)` | `(1124, 980)` | `Vector2.LEFT` | West bank river landing well south of the Stone Toll-Bridge |

---

## 3. Map Expansion Checklist (Always Follow When Adding/Moving Gates)

1. **Strict 1:1 Symmetry:** Never point two different entrances (`bruges_city` South Gate and `outskirts` South Port Towpath) into a single shared destination gate unless both exits lead to that one hub intentionally. Each road must pair **Portal A → Spawn B** cleanly outside **Portal B**, whose return leads strictly back to **Spawn A**.
2. **Spawn Margin & Cooldown:** Place landing `spawn` at least **25–40 px clear** of the return `walk_portal` rectangle (`RegionBase.portal_cooldown` provides `0.85s` safety after transition, and `enter_region` should snap `director.camera.position = player.position` + set `player.cutscene_hidden = false`).
3. **Visual Opening Alignment:** Carve matching openings in both `StaticBody2D` colliders AND `_draw_static_ground` / road rects / foreground overhang canopies so no tree or fence straddles a portal throat.
4. **Triple Sync:** Whenever layout, gates, or roads change, update:
   - The region's GDScript geometry & portals + this document (`docs/WORLD_TOPOLOGY.md`).
   - `scripts/ui/ForestMapPanel.gd` (`[M]` Connected World Map links, badges, and `_player_pin_world_map()` bounds).
   - `bruges_map_builder.html` (all **7** presets: `bruges_city`, `port_of_bruges`, `outskirts`, `sanctuary`, `frontier_wilds`, `willem_house`, `watchtower_hearth`).
   - `scripts/data/PlaytestPresets.gd` if a new beat/region jump entry is needed in `[F1]`.
