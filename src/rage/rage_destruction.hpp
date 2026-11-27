#pragma once

#include "rage_types.hpp"

namespace rage {

class EuphoriaSystem;
class VehicleSystem;

struct DestructibleProp {
    int32_t id = 0;
    MaterialKind mat_kind = MAT_WOOD_CRATE;
    Vec2 pos;
    Vec2 vel;
    float z = 0.0f;
    float yield_impulse = 120.0f;
    bool explosive = false;
    bool intact = true;
    float burning_t = 0.0f;
    float fuse_t = -1.0f;
    float hp = 100.0f;
};

struct DebrisSplinter {
    bool active = false;
    Vec3 pos;
    Vec3 vel;
    float rot = 0.0f;
    float vrot = 0.0f;
    float scale = 1.0f;
    float life = 0.0f;
    float max_life = 2.6f;
    int32_t mat_kind = MAT_WOOD_CRATE;
    bool in_water = false;
};

struct PendingBlast {
    Vec2 pos;
    float radius = 125.0f;
    float impulse = 280.0f;
    bool ignite = true;
};

struct FireZone {
    bool active = false;
    Vec2 pos;
    float radius = 48.0f;
    float life = 0.0f;
    float max_life = 7.5f;
    float intensity = 1.0f;
};

class DestructionSystem {
public:
    static constexpr int kPropSnapshotStride = 8;
    static constexpr int kSplinterSnapshotStride = 8;
    static constexpr int kFireSnapshotStride = 5;
    static constexpr int kMaxSplinters = 256;
    static constexpr int kMaxFireZones = 16;

    DestructionSystem();
    void clear();
    int32_t spawn_destructible(int32_t id, int32_t mat_kind, float x, float y, float yield_impulse, bool explosive);
    bool check_vehicle_ram(const Vec2& veh_pos, float veh_r, const Vec2& veh_vel, float veh_mass);
    int32_t trigger_shockwave(float x, float y, float radius, float impulse, bool ignite, EuphoriaSystem& euphoria, VehicleSystem& vehicles);
    int32_t apply_directional_gust(float ox, float oy, float dx, float dy, float range, float cone_cos, float impulse, EuphoriaSystem& euphoria, VehicleSystem& vehicles);
    void spawn_fire(float x, float y, float radius, float life);
    void emit_splinters(const Vec2& origin, int count, int32_t mat_kind, const Vec2& bias_vel, float burst_speed);
    void step(float dt, const WorldCollisionEnv& env, float rain_intensity, EuphoriaSystem& euphoria, VehicleSystem& vehicles);

    void pack_props_snapshot(std::vector<float>& out) const;
    void pack_splinters_snapshot(std::vector<float>& out) const;
    void pack_fires_snapshot(std::vector<float>& out) const;
    int32_t active_splinter_count() const;
    int32_t active_fire_count() const;

private:
    std::vector<DestructibleProp> props_;
    std::vector<DebrisSplinter> splinters_;
    std::vector<FireZone> fires_;
    int32_t splinter_cursor_ = 0;
    int32_t fire_cursor_ = 0;
    uint32_t rng_state_ = 0x13579BDFu;

    float rand_f(float lo, float hi);
    void fracture_prop(DestructibleProp& p, const Vec2& hit_vel, EuphoriaSystem& euphoria, VehicleSystem& vehicles);
};

} // namespace rage
