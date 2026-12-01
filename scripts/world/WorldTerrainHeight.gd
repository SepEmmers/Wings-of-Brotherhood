class_name WorldTerrainHeight
extends RefCounted

## 3D Open-World Elevation & Relief Facade for Medieval Flanders, Brabant & Meuse.
## Delegates all elevation, mesh-depression, normal, and biome queries cleanly to
## WorldTerraceField so existing callers stay 100% compatible with the Octopath-style
## stepped geological terrace system.

const TerraceField := preload("res://scripts/world/WorldTerraceField.gd")

const TIER_HEIGHT_M: float = TerraceField.TIER_HEIGHT_M
const REGION_ELEVATIONS: Dictionary = TerraceField.REGION_ELEVATIONS
const ROAD_SEGMENTS: Array[Dictionary] = TerraceField.STAIR_AND_RAMP_SPECS


static func get_region_base_elevation(rid: String) -> float:
	return TerraceField.get_region_base_elevation(rid)


static func sample_height(global_p2d: Vector2) -> float:
	return TerraceField.sample_terrace_height(global_p2d)


static func sample_terrain_mesh_height(global_p2d: Vector2) -> float:
	return TerraceField.sample_terrace_mesh_height(global_p2d)


static func sample_tier_index(global_p2d: Vector2) -> int:
	return TerraceField.sample_tier_index(global_p2d)


static func is_on_stair_or_ramp(global_p2d: Vector2) -> bool:
	return TerraceField.is_on_stair_or_ramp(global_p2d)


static func is_cliff_edge(global_p2d: Vector2, sample_step_px: float = 72.0) -> bool:
	return TerraceField.is_cliff_edge(global_p2d, sample_step_px)


static func sample_normal(global_p2d: Vector2) -> Vector3:
	return TerraceField.sample_normal(global_p2d)


static func sample_terrain_mesh_normal(global_p2d: Vector2) -> Vector3:
	return TerraceField.sample_terrace_mesh_normal(global_p2d)


static func sample_biome_color(global_p2d: Vector2, h: float, normal: Vector3 = Vector3.UP) -> Color:
	return TerraceField.sample_biome_color(global_p2d, h, normal)
