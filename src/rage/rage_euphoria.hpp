#pragma once

#include "rage_types.hpp"
#include <array>

namespace rage {

struct VerletNode {
    Vec3 pos;
    Vec3 prev;
    float inv_mass = 1.0f;
};

struct RopePull {
    int32_t actor_id = -1;
    Vec2 anchor;
    float max_len = 80.0f;
    float strength = 320.0f;
    float ttl = 0.20f;
};

struct RageActor {
    int32_t id = 0;
    int32_t faction = 0;
    float courage = 0.5f;
    float mass = 1.0f;
    int32_t hp = 3;
    ActorState state = STATE_GROUNDED_WALK;

    Vec2 grounded_pos;
    Vec2 grounded_vel;
    Vec2 facing = {0.0f, 1.0f};
    float torso_rot = 0.0f;
    float fall_angle = 0.0f;
    float state_timer = 0.0f;
    float settle_timer = 0.0f;
    float step_phase = 0.0f;
    float ledge_hang_limit = 2.2f;
    Vec2 ledge_pin;
    Vec2 ledge_water_norm;
    bool ledge_left_hand = true;
    int32_t boarded_vehicle_id = -1;
    bool carried = false;

    // 0=torso, 1=head, 2=hand_l, 3=hand_r, 4=foot_l, 5=foot_r
    std::array<VerletNode, 6> nodes{};
};

class EuphoriaSystem {
public:
    static constexpr int kActorSnapshotStride = 24;

    void clear();
    int32_t spawn_actor(int32_t id, float x, float y, int32_t faction, float courage, float mass, int32_t hp);
    RageActor* find_actor(int32_t id);
    const RageActor* find_actor(int32_t id) const;

    void sync_grounded_actor(int32_t id, float x, float y, float vx, float vy);
    void apply_impulse(int32_t id, float ix, float iy, float iz);
    void apply_rope_tether(int32_t actor_id, float anchor_x, float anchor_y, float max_len, float pull_strength);
    void set_actor_carried(int32_t id, bool active, float x, float y, float z, float vx, float vy, float vz);

    void step(float dt, const WorldCollisionEnv& env, float wetness);
    void pack_snapshot(std::vector<float>& out) const;
    int32_t count_active_ragdolls() const;

    std::vector<RageActor>& actors() { return actors_; }
    const std::vector<RageActor>& actors() const { return actors_; }

private:
    std::vector<RageActor> actors_;
    std::vector<RopePull> active_ropes_;

    void reset_nodes_upright(RageActor& a, const Vec2& pos, const Vec2& vel, float dt_ref);
    void solve_constraints(RageActor& a);
    void enforce_dist(VerletNode& n0, VerletNode& n1, float target_dist, float stiffness);
    void step_stumble(RageActor& a, float dt, const WorldCollisionEnv& env, float wetness);
    void step_ragdoll(RageActor& a, float dt, const WorldCollisionEnv& env);
    void step_ledge_hang(RageActor& a, float dt, const WorldCollisionEnv& env);
    void step_getting_up(RageActor& a, float dt);
};

} // namespace rage
