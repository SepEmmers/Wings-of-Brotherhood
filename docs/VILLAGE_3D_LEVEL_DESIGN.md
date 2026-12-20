# Heverlee-aan-de-Dijle — 3D Medieval Flanders Countryside & Village Level Design

## 1. Settlement Concept & Scale
- **Setting:** Authentic 15th-century Flemish parish village (*dorp*) nestled in a broad rolling countryside valley inspired by Damme, Lissewege, and Old Heverlee.
- **Playable Valley Basin:** `304m × 304m` (`X ∈ [-152, +152]`, `Z ∈ [-152, +152]`), sculpted terrain out to `±162m`, surrounded seamlessly by rolling Flanders wheat hills out to `r = 420m`.
- **Design Intent (Intimate Core + Purposeful Spread):** The entire cozy village core (`r < 42m`: Marktplein, De Gouden Gans, Smithy, Stalls, Guildhall, Kerkstraat with recipe-built `rowhouse_step_a.glb`, Stone Arch Bridge, Quay Warehouse, Timber Footbridge, South cottages, Canal Watermill, East Hamlet) remains **100% intact and dense**. Outlying rural and parish landmarks sit further out with generous breathing room, distinct elevation, and winding country roads (*Kerkpad*, *Steenweg*, farm tracks, canal towpaths).
- **Scope Note (Current Pass):** All **new** outlying buildings and landmarks use clean, readable **color-coded architectural blockout placeholders** with real `StaticBody3D` colliders and zero Z-fighting so spacing, sightlines, and Drone Camera angles can be playtested before sculpting final Blender assets.

## 2. Elevation Tiers (Single Source of Truth: `sample_ground_y(x, z)`)
| Tier | Elevation | Location | Purpose |
|---|---:|---|---|
| Canal Waterline | `-0.46m` | `X ∈ [12.35, 19.65]` | Sinuous stone-quayed Flemish canal (`324m` long) |
| Core Basin / Market | `0.00m` | `r < 22m` around `(0, 0)` | Marktplein, De Gouden Gans, Smithy, Stone Bridge |
| North Village Green (*Lindeplein*) | `+0.45m` | Centered `(-2, -46)` | Market Cross, ancient Linden oak & Kerkstraat vista |
| West Valley Farmstead Knoll | `+1.85m` | Centered `(-100, +24)` | Working Flemish farm, pastures & golden grain fields |
| NW *Steenweg* Rise | `+2.20m` | Centered `(-86, -92)` | Outer trade-road Toll-Gate & Wayside Shrine |
| SE Oak Woodlot Rise | `+3.20m` | Centered `(+86, +78)` | Coppiced woodlot & Woodcutter's Camp |
| St. Martin's Church Hill (*Kerkberg*) | `+6.50m` | Centered `(-16, -112)` | Elevated Parish Church, 29m Belfry & Walled Graveyard |
| Windmill Ridge (*Molenberg*) | `+8.50m` | Centered `(+112, -24)` | Iconic hilltop Flemish post-windmill overlook |

## 3. ASCII Valley Layout Map (Top-Down, North = `-Z`)
```text
           -X (Far West)             X = 0                 X = +16 (Canal)         +X (Far East)
  -Z ----------------------------------------------------------------------------------------------
  -120 |  [NW Toll-Gate]     [St. Martin's Church Hill &    |   |
       |  & Wayside Shrine   Walled Graveyard (-16, -117)]  | ~ |
   -90 |    (-82, -88)       [Parsonage]  (Lychgate) [Tithe | ~ |     (Golden Wheat Fields)
       |      \              (-44,-92)    (-16,-97)   Barn] | ~ |         (+92, -52)
   -46 |       \              [North Village Green Cross]   | ~ |
       |        \                     (-2, -45)             | ~ |       [Miller]    [POST-WINDMILL]
   -24 |         \            [Kerkstraat Row Houses]       | ~ |       (+74,-10)     (+112, -24)
     0 |  [Grain]  [West Farm] [Guildhall] (WELL) ==[Stone]=|===|== Track ===>        (y = +8.50m)
       | (-118,-4)  (-98,+16)  (-18,+1.5) Marktplein (16,0) | ~ |
   +24 | [Pastures & Granary]  [Artisan & South Cottages]   |===|== [Footbridge]
       |  (-100..80, +28..48)       (-26..+2, +11..+35)     | ~ |   [Watermill (+22,+33)]
   +78 |                                                    | ~ |                  [Woodcutter's
   +92 |                      [Boatbuilder]                 |===|== [South Lock]    Camp (+85,+78)]
       |                        (+5, +96)                   | ~ |   [Lockkeeper]
  +Z ----------------------------------------------------------------------------------------------
```

## 4. Key Sightlines & Outlying Landmarks
1. **Marktplein → North through Kerkstraat → Village Green Cross → Distant Church Hill:** Standing by the well, Kerkstraat opens onto the cozy North Village Green market cross, lifting the eye north along *Kerkpad* straight up to St. Martin's 29m spire silhouetted atop `+6.5m` *Kerkberg*.
2. **Marktplein → East over Stone Arch Bridge → Distant Windmill Ridge:** The cart road winds past East Hamlet cottages and the Miller's Cottage up to the rotating 4-sail Flemish post-windmill on the `+8.5m` ridge surrounded by golden wheat fields.
3. **Artisan Lane → West Valley Farmstead:** A hedgerow dirt road leaves the bakery/cooperage edge out to a sprawling *Langgevelboerderij*, livestock barn, fenced pastures, orchard trees, well trough, haystacks, and golden barley/loam strips.
4. **West Quay Towpath → Watermill → South Canal Lock:** Follow the canal past the warehouse hoist crane, timber footbridge, and rotating waterwheel down to the mitered oak South Canal Lock, Lockkeeper's Cottage, and Boatbuilder's Shed.
5. **NW *Steenweg* Approach → Toll-Gate & Shrine:** Outer entrance landmark welcoming travelers long before they reach the tavern.

## 5. Placeholder Color-Coding Legend
| Function | Wall / Mass Color | Roof Color |
|---|---|---|
| **Civic / Sacred** (Church, Graveyard Walls, Guildhall, Shrine, Cross) | Warm limestone `(0.76, 0.72, 0.64)` | Dark Flemish slate `(0.22, 0.25, 0.30)` |
| **Artisan / Commercial** (Warehouse, Bakery, Cooperage, Watermill, Lockhouse) | Brick-ochre `(0.58, 0.32, 0.23)` | Weathered oak / slate |
| **Residential** (Row houses, Parsonage, Weaver, Miller, Granary) | Cream plaster `(0.80, 0.75, 0.66)` | Terracotta `(0.58, 0.29, 0.20)` / Slate |
| **Agricultural / Fringe** (Tithe Barn, Long Barn, Windmill, Woodlot) | Aged oak `(0.38, 0.29, 0.21)` | Golden thatch `(0.62, 0.52, 0.30)` |

## 6. Future Blender Replacement Tracker
| # | Placeholder Structure | District | Target GLB |
|---:|---|---|---|
| 1 | St. Martin Parish Church, Apse & 29m Spire | Church Hill | `parish_church_3d.glb` |
| 2 | Lychgate, Gravestones & Chest Tomb | Church Hill | `graveyard_kit.glb` |
| 3 | North Village Green Market Cross | Lindeplein | `market_cross_3d.glb` |
| 4 | Guildhall / *Schepenhuis* & Pillory | Marktplein | `guildhall_bailiff.glb` |
| 5 | Parsonage (*Pastorie*) & Tithe Barn | Church Hill Slope | `parsonage_house.glb`, `tithe_barn.glb` |
| 6 | Quay Warehouse & Hoist Crane | Canal Quay | `quay_warehouse_crane.glb` |
| 7 | Canal Watermill (*Watermolen*) | East Canal | `canal_watermill.glb` |
| 8 | South Canal Lock & Lockkeeper's Cottage | South Canal | `canal_lock_kit.glb` |
| 9 | Village Bakery, Cooperage & Stables | Artisan Lane | `bakery_brewhouse.glb`, `cooper_shed.glb` |
| 10 | Kerkstraat & South Lane Row Houses | Village Core | `rowhouse_step_a.glb` (built), `rowhouse_step_b.glb` |
| 11 | Flemish Post-Windmill (*Standaardmolen*) | Windmill Ridge | `post_windmill.glb` |
| 12 | West Farmstead Long Barn, Livestock Barn & Granary | West Farmstead | `flemish_long_barn.glb`, `livestock_barn.glb` |
| 13 | NW Timber Toll-Gate, Watch Hut & Wayside Shrine | Steenweg | `tollgate_shrine.glb` |
| 14 | Woodcutter's Cabin & Timber Lean-To | SE Woodlot | `woodcutter_camp.glb` |
