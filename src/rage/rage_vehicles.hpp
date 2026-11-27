#pragma once

#include "rage_types.hpp"
#include <array>

namespace rage {

class EuphoriaSystem;
class DestructionSystem;

struct DetachedPart {
    bool active = false;
    DetachedPartKind kind = DPART_WHEEL;
    Vec3 pos;
    Vec3 vel;
    float heading = 0.0f;
    float pitch = 0.0f;
    float roll = 0.0f;
    float spin = 0.0f;
    float v_spin = 0.0f;
    float life = 0.0f;
    float max_life = 9.0f;
    bool in_water = false;
};

struct RageVehicle {
    int32_t id = 0;
    VehicleKind kind = VEH_HORSE_CART;
    Vec2 pos;
    Vec2 vel;
    float heading = 0.0f;
    float ang_vel = 0.0f;
    float hx = 38.0f;
    float hy = 22.0f;
    int32_t driver_id = -1;
    float throttle = 0.0f;
    float steer = 0.0f;
    float steer_smooth = 0.0f;
    Vec2 blast_vel;
    bool handbrake = false;
    float mass = 4.8f;

    // Articulated Draft Horse & Riding Horse state (RDR2 5-gait pace & whistle AI)
    Vec2 horse_pos;
    Vec2 horse_vel;
    float horse_heading = 0.0f;
    int32_t gait_level = 0;  // -1=REVERSE, 0=HALT, 1=WALK, 2=TROT, 3=CANTER, 4=GALLOP
    float gait_phase = 0.0f;
    float rein_brake_t = 0.0f;
    float panic_t = 0.0f;
    float rear_t = 0.0f;
    float kick_t = 0.0f;
    float kick_cd = 0.0f;
    float spur_cd = 0.0f;
    float coast_t = 0.0f;
    float impact_damage_cd = 0.0f;
    bool whistle_active = false;
    Vec2 whistle_target;
    bool hitched_to_post = false;
    bool horse_detached = false;
    bool airlifted = false;
    float airlift_z = 0.0f;
    float airlift_vz = 0.0f;

    // Spring-damper wagon suspension + wheel spin
    float susp_pitch = 0.0f;
    float susp_roll = 0.0f;
    float susp_bounce = 0.0f;
    float susp_v_pitch = 0.0f;
    float susp_v_roll = 0.0f;
    float susp_v_bounce = 0.0f;
    float wheel_spin = 0.0f;
    float scrape_spark_t = 0.0f;

    // 8 individually breakable parts (3.5x tougher oak-and-iron construction)
    uint32_t parts_mask = PART_ALL_WAGON;
    std::array<float, 8> part_hp{220.0f, 220.0f, 220.0f, 220.0f, 170.0f, 170.0f, 180.0f, 340.0f};
};

class VehicleSystem {
public:
    static constexpr int kVehicleSnapshotStride = 20;
    static constexpr int kDetachedPartStride = 12;
    static constexpr int kMaxDetachedParts = 32;

    VehicleSystem();
    void clear();
    int32_t spawn_vehicle(int32_t id, int32_t kind, float x, float y, float heading, float hx, float hy);
    RageVehicle* find_vehicle(int32_t id);
    const RageVehicle* find_vehicle(int32_t id) const;
    void set_controls(int32_t id, int32_t driver_id, float throttle, float steer, bool handbrake);
    int32_t get_nearest_vehicle(float x, float y, float max_dist) const;
    int32_t whistle_horse(float tx, float ty);
    void set_horse_hitched(int32_t veh_id, bool hitched);
    bool trigger_horse_kick(int32_t veh_id, float aim_x, float aim_y, EuphoriaSystem& euphoria, DestructionSystem& destruction);
    void set_vehicle_airlifted(int32_t id, bool active, float x, float y, float z, float heading, float vx, float vy, DestructionSystem& destruction, EuphoriaSystem& euphoria);

    void damage_wagon_at(RageVehicle& v, const Vec2& world_hit, float impact_mag, const Vec2& hit_vel, DestructionSystem& destruction);
    void damage_vehicle_part(int32_t veh_id, uint32_t part_bit, DestructionSystem& destruction);
    void spawn_detached_part(DetachedPartKind kind, const Vec3& pos, const Vec3& vel, float heading, float v_spin);
    void apply_blast_impulse(const Vec2& epicenter, float radius, float peak_impulse, DestructionSystem& destruction);

    void step(float dt, const WorldCollisionEnv& env, float wetness, EuphoriaSystem& euphoria, DestructionSystem& destruction);
    void pack_snapshot(std::vector<float>& out) const;
    void pack_detached_parts(std::vector<float>& out) const;
    float consume_last_impact_mag();

    std::vector<RageVehicle>& vehicles_mut() { return vehicles_; }
    const std::vector<RageVehicle>& vehicles() const { return vehicles_; }

private:
    std::vector<RageVehicle> vehicles_;
    std::vector<DetachedPart> detached_;
    int32_t detached_cursor_ = 0;
    float last_impact_mag_ = 0.0f;

    void step_barge(RageVehicle& v, float dt, const WorldCollisionEnv& env);
    void step_riding_horse(RageVehicle& v, float dt, const WorldCollisionEnv& env);
    void step_horse_wagon(RageVehicle& v, float dt, const WorldCollisionEnv& env, float wetness, DestructionSystem& destruction);
    void step_detached_parts(float dt, const WorldCollisionEnv& env);
    int count_intact_wheels(const RageVehicle& v) const;
    void break_part(RageVehicle& v, int idx, const Vec2& impulse_vel, DestructionSystem& destruction);
};

} // namespace rage
