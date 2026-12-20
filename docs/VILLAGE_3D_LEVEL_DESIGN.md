# Heverlee-aan-de-Dijle — 3D Medieval Flanders Village Layout & Level Design

## 1. Settlement Concept & Scale
- **Setting:** Small 15th-century Flemish canal & parish village (*dorp*), inspired by historical layouts of Damme, Lissewege, and Old Heverlee.
- **Playable Basin:** `156m × 156m` (`X ∈ [-78, +78]`, `Z ∈ [-78, +78]`), surrounded seamlessly by rolling Flanders wheat hills out to `r = 280m`.
- **Target Traversal Feel:** ~35–45 seconds to sprint corner-to-corner on foot; intimate medieval street widths (`3.5m–5.5m` alleys opening onto wider cobbled squares) so sightlines compress and release naturally.
- **Scope Note (Current Pass):** All **new** buildings and landmarks use clean, readable **color-coded architectural blockout placeholders** with real `StaticBody3D` colliders and zero Z-fighting so we can playtest spacing, flow, sightlines, and Drone Camera angles **before** sculpting final Blender meshes.

## 2. Elevation Tiers (Single Source of Truth: `sample_ground_y(x, z)`)
| Tier | Elevation | Location | Purpose |
|---|---:|---|---|
| Canal Waterline | `-0.46m` | `X ∈ [12.35, 19.65]` | Sinuous stone-quayed Flemish canal |
| Core Basin / Market | `0.00m` | `r < 24m` around `(0, 0)` | Marktplein, De Gouden Gans, Smithy, Stone Bridge |
| Kerkplein Knoll | `+1.35m` | Centered `(-2, -48)` | Elevated parish church green & churchyard |
| West Farmstead & South Green | `0.0m – +1.1m` | `X < -32` / `Z > +34` | Gentle natural meadow undulation |
| Windmill Knoll (*Molenberg*) | `+4.80m` | Centered `(+52, -6)` | Iconic hilltop Flemish post-windmill overlook |

## 3. ASCII Village Layout Map (Top-Down, North = `-Z`)
```text
             -X (West)                 X = 0                   X = +16 (Canal)         +X (East)
  -Z -------------------------------------------------------------------------------------------
  -64 |   [NW Toll-Gate & Shrine]       [St. Martin Parish      |   |
      |       (-32, -44) \               Church & 27m Spire]    | ~ |
  -48 |                   \    [Parsonage]  (-2, -50)  [Tithe   | ~ |
      |                    \    (-19,-45)   (y=+1.35)   Barn]   | ~ |
      |                     \                 ||        (+9,-46)| ~ |
  -32 |                      \  [Row House] ==||== [Row House]  | ~ |  [East Hamlet &
      |                       \  (-9,-23)  Church   (+5,-23)    | ~ |   Kitchen Gardens]
      |       [Long Barn]      \           Steps                | ~ |    (+25..+42)
  -16 |        (-47,-16)    [Stables]  [De Gouden Gans]         | ~ |
      |     [West Farmstead] (-23,-13)   Tavern (-11,-11)       | ~ |          [POST-WINDMILL]
    0 |        (-45, -1)   [Guildhall]    (WELL) ==[Stone Br.]==|===|== Track == (+52, -6)
      |                     (-18,+1.5)   Marktplein   (16, 0)   | ~ |            (y=+4.80m)
  +12 |                    [Bakery]   [Smithy]   [Quay Whse]    | ~ |   [Miller's Cottage]
      |                    (-26,+11)  (-11,+11)   (+7,+22)      | ~ |     (+40, +5.5)
  +24 |                   [Cooperage]     |                     |===|== [Timber Footbridge]
      |                    (-26,+23)  [South Row Cottages]      | ~ |      (16, +23.5)
  +34 |                               (-9,+25) (+2,+30)         | ~ |  [Canal Watermill]
      |                    [South Lane Cottage (-17,+35)]       | ~ |    (+22.6, +33.5)
  +Z -------------------------------------------------------------------------------------------
```

## 4. Key Sightlines & Landmarks
1. **Market Square → North through Kerkstraat → Parish Church Spire:** Standing by the hollow stone well, the eye is framed between De Gouden Gans and the north row houses straight up the stone steps to the limestone church facade and 27m slate belfry spire.
2. **Market Square → East over Stone Arch Bridge → Windmill Knoll:** Crossing the arched bridge leads directly along the cart track toward the rotating 4-sail Flemish post-windmill silhouetted on the `+4.8m` eastern rise.
3. **West Quay Towpath → South → Warehouse Crane, Footbridge & Watermill:** Industrial canal front linking trade cargo, moored boats, timber hoist crane, and rotating waterwheel.
4. **NW Approach Road (*Steenweg*) → Toll-Gate → Tavern:** Classic traveler's entrance funneling past the stone wayside shrine into the town heart.

## 5. Placeholder Color-Coding Legend
| Function | Wall / Mass Color | Roof Color |
|---|---|---|
| **Civic / Sacred** (Church, Guildhall, Shrine) | Warm limestone `(0.76, 0.72, 0.64)` | Dark Flemish slate `(0.22, 0.25, 0.30)` |
| **Artisan / Commercial** (Warehouse, Bakery, Cooperage, Watermill) | Brick-ochre `(0.58, 0.32, 0.23)` | Weathered oak / slate |
| **Residential** (Row houses, Parsonage, Weaver, Miller) | Cream plaster `(0.80, 0.75, 0.66)` | Terracotta `(0.58, 0.29, 0.20)` / Slate |
| **Agricultural / Fringe** (Tithe Barn, Stables, Long Barn, Windmill) | Aged oak `(0.38, 0.29, 0.21)` | Golden thatch `(0.62, 0.52, 0.30)` |

## 6. Future Blender Replacement Tracker
| # | Placeholder Structure | District | Target GLB |
|---:|---|---|---|
| 1 | St. Martin Parish Church & 27m Spire | Kerkplein | `parish_church_3d.glb` |
| 2 | Guildhall / *Schepenhuis* & Pillory | Marktplein | `guildhall_bailiff.glb` |
| 3 | Parsonage (*Pastorie*) | Kerkplein | `parsonage_house.glb` |
| 4 | Stone Tithe Barn | Kerkplein | `tithe_barn.glb` |
| 5 | Quay Warehouse & Hoist Crane | Canal Quay | `quay_warehouse_crane.glb` |
| 6 | Canal Watermill (*Watermolen*) | East Canal | `canal_watermill.glb` |
| 7 | Village Bakery & Brewhouse | Artisan Lane | `bakery_brewhouse.glb` |
| 8 | Cooper & Wheelwright Shed | Artisan Lane | `cooper_shed.glb` |
| 9 | Tavern Courtyard Stables | Tavern Rear | `courtyard_stables.glb` |
| 10 | Kerkstraat Row Houses (×2) | Kerkstraat | `rowhouse_step_a/b.glb` |
| 11 | South Lane Row Cottages (×3) | South Lane | `rowhouse_lane.glb` |
| 12 | Weaver's Cottage & Garden Beds | East Hamlet | `weaver_cottage.glb` |
| 13 | Flemish Post-Windmill (*Standaardmolen*) | Molenberg | `post_windmill.glb` |
| 14 | West Farmstead Long Barn (*Langgevelboerderij*) | West Farm | `flemish_long_barn.glb` |
| 15 | NW Timber Toll-Gate & Wayside Shrine | Steenweg | `tollgate_shrine.glb` |
