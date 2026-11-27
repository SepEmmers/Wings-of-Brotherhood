#include "rage_euphoria.hpp"

namespace rage {

namespace {
constexpr float kGravityZ = -420.0f;
constexpr float kTorsoZ = 11.0f;
constexpr float kHeadZ = 21.0f;
constexpr float kHandZ = 13.0f;
constexpr float kFeetZ = 2.0f;
} // namespace

void EuphoriaSystem::clear() {
    actors_.clear();
    active_ropes_.clear();
}

int32_t EuphoriaSystem::spawn_actor(int32_t id, float x, float y, int32_t faction, float courage, float mass, int32_t hp) {
    if (RageActor* existing = find_actor(id)) {
        existing->faction = faction;
        existing->courage = clampf(courage, 0.05f, 1.0f);
        existing->mass = std::max(0.4f, mass);
        existing->hp = hp;
        existing->state = STATE_GROUNDED_WALK;
        existing->grounded_pos = {x, y};
        existing->grounded_vel = {0.0f, 0.0f};
        reset_nodes_upright(*existing, {x, y}, {0.0f, 0.0f}, 1.0f / 60.0f);
        return id;
    }
    RageActor a;
    a.id = id;
    a.faction = faction;
    a.courage = clampf(courage, 0.05f, 1.0f);
    a.mass = std::max(0.4f, mass);
    a.hp = hp;
    a.grounded_pos = {x, y};
    reset_nodes_upright(a, {x, y}, {0.0f, 0.0f}, 1.0f / 60.0f);
    actors_.push_back(a);
    return id;
}

RageActor* EuphoriaSystem::find_actor(int32_t id) {
    for (auto& a : actors_) {
        if (a.id == id) return &a;
    }
    return nullptr;
}

const RageActor* EuphoriaSystem::find_actor(int32_t id) const {
    for (const auto& a : actors_) {
        if (a.id == id) return &a;
    }
    return nullptr;
}

void EuphoriaSystem::reset_nodes_upright(RageActor& a, const Vec2& pos, const Vec2& vel, float dt_ref) {
    const Vec3 step_off(vel.x * dt_ref, vel.y * dt_ref, 0.0f);
    auto set_n = [&](int idx, float ox, float oy, float oz, float inv_m) {
        a.nodes[idx].pos = {pos.x + ox, pos.y + oy, oz};
        a.nodes[idx].prev = a.nodes[idx].pos - step_off;
        a.nodes[idx].inv_mass = inv_m;
    };
    set_n(0, 0.0f, 0.0f, kTorsoZ, 1.0f / a.mass);
    set_n(1, 0.0f, 0.0f, kHeadZ, 1.15f / a.mass);
    set_n(2, -8.5f, 0.0f, kHandZ, 1.4f / a.mass);
    set_n(3, 8.5f, 0.0f, kHandZ, 1.4f / a.mass);
    set_n(4, -3.2f, 0.0f, kFeetZ, 1.05f / a.mass);
    set_n(5, 3.2f, 0.0f, kFeetZ, 1.05f / a.mass);
    a.torso_rot = 0.0f;
    a.carried = false;
}

void EuphoriaSystem::sync_grounded_actor(int32_t id, float x, float y, float vx, float vy) {
    RageActor* a = find_actor(id);
    if (!a) return;
    if (a->state == STATE_GROUNDED_WALK && !a->carried) {
        a->grounded_pos = {x, y};
        a->grounded_vel = {vx, vy};
        if (vx * vx + vy * vy > 4.0f) {
            a->facing = Vec2(vx, vy).normalized(a->facing);
        }
        reset_nodes_upright(*a, a->grounded_pos, a->grounded_vel, 1.0f / 60.0f);
    }
}

void EuphoriaSystem::set_actor_carried(int32_t id, bool active, float x, float y, float z, float vx, float vy, float vz) {
    RageActor* a = find_actor(id);
    if (!a || a->state == STATE_IN_WATER) return;
    const float dt_ref = 1.0f / 60.0f;
    const Vec3 vel3(vx, vy, vz);
    if (active) {
        const bool was_carried = a->carried;
        a->carried = true;
        a->state = STATE_ACTIVE_RAGDOLL;
        a->state_timer = was_carried ? a->state_timer : 0.0f;
        a->settle_timer = 0.0f;
        a->grounded_pos = {x, y};
        a->grounded_vel = {vx, vy};
        if (vx * vx + vy * vy > 4.0f) {
            a->fall_angle = std::atan2(vy, vx);
        }
        const Vec3 torso_p(x, y, z);
        a->nodes[0].pos = torso_p;
        a->nodes[0].prev = torso_p - vel3 * dt_ref;
        if (!was_carried) {
            a->nodes[1].pos = torso_p + Vec3(0.0f, 0.0f, 7.0f);
            a->nodes[2].pos = torso_p + Vec3(-7.0f, 0.0f, 4.0f);
            a->nodes[3].pos = torso_p + Vec3(7.0f, 0.0f, 4.0f);
            a->nodes[4].pos = torso_p + Vec3(-3.2f, 0.0f, -10.0f);
            a->nodes[5].pos = torso_p + Vec3(3.2f, 0.0f, -10.0f);
            for (int i = 1; i < 6; ++i) {
                a->nodes[i].prev = a->nodes[i].pos - vel3 * dt_ref;
            }
        }
    } else if (a->carried) {
        a->carried = false;
        a->state = STATE_ACTIVE_RAGDOLL;
        a->state_timer = 0.0f;
        a->settle_timer = 0.0f;
        const Vec3 torso_p(x, y, std::max(4.0f, z));
        const Vec3 delta = torso_p - a->nodes[0].pos;
        for (int i = 0; i < 6; ++i) {
            a->nodes[i].pos += delta;
            a->nodes[i].prev = a->nodes[i].pos - vel3 * dt_ref;
        }
    }
}

void EuphoriaSystem::apply_impulse(int32_t id, float ix, float iy, float iz) {
    RageActor* a = find_actor(id);
    if (!a || a->state == STATE_IN_WATER) return;

    const float inv_m = 1.0f / std::max(0.5f, a->mass);
    const Vec3 dv(ix * inv_m, iy * inv_m, iz * inv_m);
    const float h_mag = std::sqrt(dv.x * dv.x + dv.y * dv.y);
    if (h_mag > 5.0f) {
        a->fall_angle = std::atan2(dv.y, dv.x);
    }

    if (a->state == STATE_LEDGE_HANG && (h_mag > 35.0f || iz < -20.0f)) {
        a->state = STATE_ACTIVE_RAGDOLL;
        a->state_timer = 0.0f;
    }

    if (a->state == STATE_GROUNDED_WALK || a->state == STATE_GETTING_UP) {
        reset_nodes_upright(*a, a->nodes[0].pos.xy(), a->grounded_vel, 1.0f / 60.0f);
        if (h_mag < 142.0f && iz < 95.0f && a->hp > 0) {
            a->state = STATE_STUMBLE_BALANCE;
            a->state_timer = 0.0f;
            a->settle_timer = 0.0f;
            a->step_phase = 0.0f;
        } else {
            a->state = STATE_ACTIVE_RAGDOLL;
            a->state_timer = 0.0f;
            a->settle_timer = 0.0f;
        }
    } else if (a->state == STATE_STUMBLE_BALANCE && (h_mag > 110.0f || iz > 75.0f || a->hp <= 0)) {
        a->state = STATE_ACTIVE_RAGDOLL;
        a->state_timer = 0.0f;
        a->settle_timer = 0.0f;
    }

    // Apply impulse differentially so torso pitches and legs scissor realistically!
    const float dt_ref = 1.0f / 60.0f;
    a->nodes[0].prev -= Vec3(dv.x * dt_ref, dv.y * dt_ref, dv.z * dt_ref);
    a->nodes[1].prev -= Vec3(dv.x * 1.18f * dt_ref, dv.y * 1.18f * dt_ref, dv.z * 1.10f * dt_ref);
    a->nodes[2].prev -= Vec3(dv.x * 1.25f * dt_ref, dv.y * 1.25f * dt_ref, (dv.z + 24.0f) * dt_ref);
    a->nodes[3].prev -= Vec3(dv.x * 1.25f * dt_ref, dv.y * 1.25f * dt_ref, (dv.z + 24.0f) * dt_ref);
    if (a->state == STATE_ACTIVE_RAGDOLL || a->state == STATE_ROPE_DRAGGED) {
        a->nodes[4].prev -= Vec3(dv.x * 0.62f * dt_ref, dv.y * 0.62f * dt_ref, (dv.z * 0.80f + 12.0f) * dt_ref);
        a->nodes[5].prev -= Vec3(dv.x * 0.78f * dt_ref, dv.y * 0.78f * dt_ref, dv.z * 0.90f * dt_ref);
    }
}

void EuphoriaSystem::apply_rope_tether(int32_t actor_id, float anchor_x, float anchor_y, float max_len, float pull_strength) {
    RageActor* a = find_actor(actor_id);
    if (!a || a->state == STATE_IN_WATER) return;
    for (auto& r : active_ropes_) {
        if (r.actor_id == actor_id) {
            r.anchor = {anchor_x, anchor_y};
            r.max_len = max_len;
            r.strength = pull_strength;
            r.ttl = 0.18f;
            return;
        }
    }
    active_ropes_.push_back({actor_id, {anchor_x, anchor_y}, max_len, pull_strength, 0.18f});
}

void EuphoriaSystem::enforce_dist(VerletNode& n0, VerletNode& n1, float target_dist, float stiffness) {
    const Vec3 delta = n1.pos - n0.pos;
    const float d = delta.len();
    if (d < 1e-5f) return;
    const float inv_sum = n0.inv_mass + n1.inv_mass;
    if (inv_sum < 1e-6f) return;
    const float diff = ((d - target_dist) / d) * stiffness;
    const Vec3 corr = delta * diff;
    n0.pos += corr * (n0.inv_mass / inv_sum);
    n1.pos -= corr * (n1.inv_mass / inv_sum);
}

void EuphoriaSystem::solve_constraints(RageActor& a) {
    for (int iter = 0; iter < 4; ++iter) {
        enforce_dist(a.nodes[0], a.nodes[1], 10.5f, 0.92f);  // torso <-> head
        enforce_dist(a.nodes[0], a.nodes[4], 10.5f, 0.88f);  // torso <-> foot_l
        enforce_dist(a.nodes[0], a.nodes[5], 10.5f, 0.88f);  // torso <-> foot_r
        enforce_dist(a.nodes[0], a.nodes[2], 8.5f, 0.72f);   // torso <-> hand_l
        enforce_dist(a.nodes[0], a.nodes[3], 8.5f, 0.72f);   // torso <-> hand_r
        enforce_dist(a.nodes[2], a.nodes[3], 13.5f, 0.22f);  // shoulder separation
        enforce_dist(a.nodes[4], a.nodes[5], 6.5f, 0.30f);   // hip stance width
        enforce_dist(a.nodes[1], a.nodes[4], 18.5f, 0.28f);  // spine L posture
        enforce_dist(a.nodes[1], a.nodes[5], 18.5f, 0.28f);  // spine R posture
    }
}

void EuphoriaSystem::step(float dt, const WorldCollisionEnv& env, float wetness) {
    const float h = clampf(dt, 0.001f, 0.033f);

    // Apply active rope tension pulls first
    for (int i = static_cast<int>(active_ropes_.size()) - 1; i >= 0; --i) {
        auto& rp = active_ropes_[i];
        rp.ttl -= h;
        if (rp.ttl <= 0.0f) {
            active_ropes_.erase(active_ropes_.begin() + i);
            continue;
        }
        RageActor* a = find_actor(rp.actor_id);
        if (!a || a->state == STATE_IN_WATER) continue;
        const Vec2 tp = a->nodes[0].pos.xy();
        const Vec2 to_anchor = rp.anchor - tp;
        const float dist = to_anchor.len();
        if (dist > rp.max_len) {
            const float stretch = dist - rp.max_len;
            const Vec2 dir = to_anchor.normalized();
            if (a->state == STATE_GROUNDED_WALK || a->state == STATE_STUMBLE_BALANCE) {
                a->state = STATE_ROPE_DRAGGED;
                a->state_timer = 0.0f;
            }
            const float pull = std::min(stretch * 0.28f, rp.strength * h);
            a->nodes[3].pos.x += dir.x * pull * 1.15f;
            a->nodes[3].pos.y += dir.y * pull * 1.15f;
            a->nodes[0].pos.x += dir.x * pull * 0.90f;
            a->nodes[0].pos.y += dir.y * pull * 0.90f;
        }
    }

    for (auto& a : actors_) {
        a.state_timer += h;
        if (a.carried) {
            const float flail = std::sin(a.state_timer * 14.0f);
            const float kick = std::cos(a.state_timer * 11.5f);
            const Vec3 pin = a.nodes[0].pos;
            a.nodes[1].pos = {lerpf(a.nodes[1].pos.x, pin.x, h * 9.0f), lerpf(a.nodes[1].pos.y, pin.y, h * 9.0f), pin.z + 7.5f};
            a.nodes[2].pos = {pin.x - 6.5f, pin.y + flail * 2.4f, pin.z + 3.0f + flail * 4.5f};
            a.nodes[3].pos = {pin.x + 6.5f, pin.y - flail * 2.4f, pin.z + 3.0f - flail * 4.5f};
            a.nodes[4].pos = {pin.x - 3.2f, pin.y + kick * 2.2f, pin.z - 10.0f + kick * 3.5f};
            a.nodes[5].pos = {pin.x + 3.2f, pin.y - kick * 2.2f, pin.z - 10.0f - kick * 3.5f};
            solve_constraints(a);
            a.nodes[0].pos = pin;
            a.torso_rot = flail * 0.22f;
            a.grounded_pos = pin.xy();
            continue;
        }
        switch (a.state) {
            case STATE_GROUNDED_WALK:
            case STATE_IN_WATER:
            case STATE_DOWNED:
                break;
            case STATE_STUMBLE_BALANCE:
                step_stumble(a, h, env, wetness);
                break;
            case STATE_ACTIVE_RAGDOLL:
            case STATE_ROPE_DRAGGED:
                step_ragdoll(a, h, env);
                break;
            case STATE_LEDGE_HANG:
                step_ledge_hang(a, h, env);
                break;
            case STATE_GETTING_UP:
                step_getting_up(a, h);
                break;
        }
    }
}

void EuphoriaSystem::step_stumble(RageActor& a, float dt, const WorldCollisionEnv& env, float wetness) {
    const float damp = 0.965f - wetness * 0.015f;
    for (int i = 0; i < 6; ++i) {
        Vec3 vel = (a.nodes[i].pos - a.nodes[i].prev) * damp;
        a.nodes[i].prev = a.nodes[i].pos;
        a.nodes[i].pos += vel;
    }

    const Vec2 torso_v = (a.nodes[0].pos.xy() - a.nodes[0].prev.xy()) * (1.0f / std::max(0.001f, dt));
    const float spd = torso_v.len();
    a.step_phase += dt * clampf(8.0f + spd * 0.08f, 8.0f, 18.0f);

    // Alternating inverted-pendulum procedural foot catch-steps ahead of CoM velocity
    const Vec2 fwd = torso_v.normalized(a.facing);
    const Vec2 right(-fwd.y, fwd.x);
    const float leg_stride = std::sin(a.step_phase) * 5.2f;
    const Vec2 base_foot = a.nodes[0].pos.xy() + torso_v * 0.14f;
    const Vec2 tgt_fl = base_foot + fwd * leg_stride - right * 3.4f;
    const Vec2 tgt_fr = base_foot - fwd * leg_stride + right * 3.4f;
    a.nodes[4].pos.x = lerpf(a.nodes[4].pos.x, tgt_fl.x, dt * 11.5f);
    a.nodes[4].pos.y = lerpf(a.nodes[4].pos.y, tgt_fl.y, dt * 11.5f);
    a.nodes[4].pos.z = kFeetZ + std::max(0.0f, std::sin(a.step_phase)) * 4.8f;
    a.nodes[5].pos.x = lerpf(a.nodes[5].pos.x, tgt_fr.x, dt * 11.5f);
    a.nodes[5].pos.y = lerpf(a.nodes[5].pos.y, tgt_fr.y, dt * 11.5f);
    a.nodes[5].pos.z = kFeetZ + std::max(0.0f, -std::sin(a.step_phase)) * 4.8f;

    // Windmill arms + upright head reflex
    const float swing = std::sin(a.step_phase);
    a.nodes[2].pos.z = kHandZ + swing * 4.6f;
    a.nodes[3].pos.z = kHandZ - swing * 4.6f;
    a.nodes[1].pos.z = lerpf(a.nodes[1].pos.z, kHeadZ, dt * 10.0f);
    a.nodes[0].pos.z = lerpf(a.nodes[0].pos.z, kTorsoZ, dt * 10.0f);

    solve_constraints(a);
    const Vec2 feet_mid = (a.nodes[4].pos.xy() + a.nodes[5].pos.xy()) * 0.5f;
    a.torso_rot = clampf((a.nodes[0].pos.x - feet_mid.x) * 0.055f, -0.55f, 0.55f);

    Vec2 p = a.nodes[0].pos.xy();
    Vec2 pv = (p - a.nodes[0].prev.xy());
    const bool hit_wall = env.resolve_circle_colliders(p, pv, 9.0f, 0.35f);
    a.nodes[0].pos.x = p.x;
    a.nodes[0].pos.y = p.y;
    a.nodes[0].prev.x = p.x - pv.x;
    a.nodes[0].prev.y = p.y - pv.y;

    // Check canal/bridge ledge grab during stumble!
    Vec2 lpt, wnorm;
    if (env.is_in_water(p.x, p.y) || env.find_nearby_ledge(p, 13.0f, lpt, wnorm)) {
        if (a.hp > 0 && spd < 240.0f && env.find_nearby_ledge(p, 18.0f, lpt, wnorm)) {
            a.state = STATE_LEDGE_HANG;
            a.state_timer = 0.0f;
            a.ledge_pin = lpt;
            a.ledge_water_norm = wnorm;
            a.ledge_left_hand = (swing >= 0.0f);
            a.ledge_hang_limit = 1.6f + a.courage * 1.4f;
            return;
        }
        if (env.is_in_water(p.x, p.y)) {
            a.state = STATE_IN_WATER;
            a.hp = 0;
            a.grounded_pos = p;
            return;
        }
    }

    const float lean_dist = (a.nodes[0].pos.xy() - feet_mid).len();
    if (hit_wall || lean_dist > 15.0f || spd > 185.0f) {
        a.state = STATE_ACTIVE_RAGDOLL;
        a.state_timer = 0.0f;
        a.settle_timer = 0.0f;
        return;
    }

    if (spd < 28.0f && a.state_timer > 0.45f) {
        a.settle_timer += dt;
        if (a.settle_timer >= 0.25f) {
            a.state = STATE_GETTING_UP;
            a.state_timer = 0.0f;
        }
    } else if (a.state_timer > 1.35f) {
        a.state = STATE_ACTIVE_RAGDOLL;
        a.state_timer = 0.0f;
        a.settle_timer = 0.0f;
    }
    a.grounded_pos = a.nodes[0].pos.xy();
    a.grounded_vel = torso_v;
}

void EuphoriaSystem::step_ragdoll(RageActor& a, float dt, const WorldCollisionEnv& env) {
    const float grav_step = kGravityZ * dt * dt;
    for (int i = 0; i < 6; ++i) {
        Vec3 vel = (a.nodes[i].pos - a.nodes[i].prev) * 0.982f;
        a.nodes[i].prev = a.nodes[i].pos;
        a.nodes[i].pos += vel;
        a.nodes[i].pos.z += grav_step;

        if (!env.is_in_water(a.nodes[i].pos.x, a.nodes[i].pos.y) && a.nodes[i].pos.z < 1.2f) {
            a.nodes[i].pos.z = 1.2f;
            const Vec3 v_cur = a.nodes[i].pos - a.nodes[i].prev;
            // Ground friction + mild cobble bounce
            a.nodes[i].prev.x = a.nodes[i].pos.x - v_cur.x * 0.76f;
            a.nodes[i].prev.y = a.nodes[i].pos.y - v_cur.y * 0.76f;
            if (v_cur.z < -2.0f) {
                a.nodes[i].prev.z = a.nodes[i].pos.z + v_cur.z * 0.28f;
            }
        }
    }

    // Active Euphoria airborne reach/flail + horizontal cobble sprawl when grounded
    const Vec2 fall_fwd(std::cos(a.fall_angle), std::sin(a.fall_angle));
    const Vec2 fall_right(-fall_fwd.y, fall_fwd.x);
    if (a.nodes[0].pos.z > 5.0f) {
        const float arm_flail = std::sin(a.state_timer * 13.0f) * 14.0f * dt;
        const float leg_kick = std::cos(a.state_timer * 11.5f) * 12.0f * dt;
        a.nodes[2].pos.z += arm_flail;
        a.nodes[3].pos.z -= arm_flail;
        a.nodes[4].pos.z += leg_kick;
        a.nodes[5].pos.z -= leg_kick;
    } else {
        const Vec2 tp = a.nodes[0].pos.xy();
        const Vec2 tgt_head = tp + fall_fwd * 10.5f;
        const Vec2 tgt_fl = tp - fall_fwd * 10.5f - fall_right * 4.2f;
        const Vec2 tgt_fr = tp - fall_fwd * 10.5f + fall_right * 4.2f;
        const Vec2 tgt_hl = tp + fall_fwd * 2.5f - fall_right * 9.0f;
        const Vec2 tgt_hr = tp + fall_fwd * 2.5f + fall_right * 9.0f;
        const float k = clampf(dt * 8.5f, 0.0f, 1.0f);
        a.nodes[1].pos = {lerpf(a.nodes[1].pos.x, tgt_head.x, k), lerpf(a.nodes[1].pos.y, tgt_head.y, k), lerpf(a.nodes[1].pos.z, 2.0f, k)};
        a.nodes[4].pos = {lerpf(a.nodes[4].pos.x, tgt_fl.x, k), lerpf(a.nodes[4].pos.y, tgt_fl.y, k), lerpf(a.nodes[4].pos.z, 1.4f, k)};
        a.nodes[5].pos = {lerpf(a.nodes[5].pos.x, tgt_fr.x, k), lerpf(a.nodes[5].pos.y, tgt_fr.y, k), lerpf(a.nodes[5].pos.z, 1.4f, k)};
        a.nodes[2].pos = {lerpf(a.nodes[2].pos.x, tgt_hl.x, k), lerpf(a.nodes[2].pos.y, tgt_hl.y, k), lerpf(a.nodes[2].pos.z, 1.4f, k)};
        a.nodes[3].pos = {lerpf(a.nodes[3].pos.x, tgt_hr.x, k), lerpf(a.nodes[3].pos.y, tgt_hr.y, k), lerpf(a.nodes[3].pos.z, 1.4f, k)};
    }

    solve_constraints(a);

    Vec2 p = a.nodes[0].pos.xy();
    Vec2 pv = (p - a.nodes[0].prev.xy());
    env.resolve_circle_colliders(p, pv, 9.0f, 0.32f);
    a.nodes[0].pos.x = p.x;
    a.nodes[0].pos.y = p.y;
    a.nodes[0].prev.x = p.x - pv.x;
    a.nodes[0].prev.y = p.y - pv.y;

    // Protective ledge grab if falling across canal edge
    const float spd = pv.len() / std::max(0.001f, dt);
    Vec2 lpt, wnorm;
    if (a.hp > 0 && a.state == STATE_ACTIVE_RAGDOLL && spd < 245.0f && env.find_nearby_ledge(p, 15.0f, lpt, wnorm)) {
        if (env.is_in_water(p.x + wnorm.x * 4.0f, p.y + wnorm.y * 4.0f) || a.nodes[0].pos.z < 6.0f) {
            a.state = STATE_LEDGE_HANG;
            a.state_timer = 0.0f;
            a.ledge_pin = lpt;
            a.ledge_water_norm = wnorm;
            a.ledge_left_hand = true;
            a.ledge_hang_limit = 1.5f + a.courage * 1.4f;
            return;
        }
    }

    if (env.is_in_water(p.x, p.y) && a.nodes[0].pos.z <= 2.5f) {
        a.state = STATE_IN_WATER;
        a.hp = 0;
        a.grounded_pos = p;
        a.grounded_vel = {0.0f, 0.0f};
        return;
    }

    const Vec2 feet_mid = (a.nodes[4].pos.xy() + a.nodes[5].pos.xy()) * 0.5f;
    const Vec2 body_dir = a.nodes[1].pos.xy() - feet_mid;
    if (body_dir.len_sq() > 1.0f) {
        a.torso_rot = std::atan2(body_dir.x, -body_dir.y) * 0.65f;
    }
    a.grounded_pos = p;
    a.grounded_vel = pv * (1.0f / std::max(0.001f, dt));

    if (a.state == STATE_ROPE_DRAGGED) {
        bool has_rope = false;
        for (const auto& r : active_ropes_) {
            if (r.actor_id == a.id) { has_rope = true; break; }
        }
        if (!has_rope) a.state = STATE_ACTIVE_RAGDOLL;
        return;
    }

    if (spd < 16.0f && a.nodes[0].pos.z <= 8.0f && a.state_timer > 0.35f) {
        a.settle_timer += dt;
        if (a.settle_timer >= 0.65f) {
            a.state = (a.hp > 0) ? STATE_GETTING_UP : STATE_DOWNED;
            a.state_timer = 0.0f;
        }
    } else {
        a.settle_timer = 0.0f;
    }
}

void EuphoriaSystem::step_ledge_hang(RageActor& a, float dt, const WorldCollisionEnv& env) {
    const int grab_idx = a.ledge_left_hand ? 2 : 3;
    const int free_idx = a.ledge_left_hand ? 3 : 2;
    const float grav_step = kGravityZ * dt * dt;

    for (int i = 0; i < 6; ++i) {
        if (i == grab_idx) continue;
        Vec3 vel = (a.nodes[i].pos - a.nodes[i].prev) * 0.93f;
        a.nodes[i].prev = a.nodes[i].pos;
        a.nodes[i].pos += vel;
        a.nodes[i].pos.z += grav_step * 0.72f;
    }

    // Pin grabbing hand on parapet ledge, let body swing outward over canal!
    const Vec3 pin3(a.ledge_pin.x, a.ledge_pin.y, 2.0f);
    a.nodes[grab_idx].pos = pin3;
    a.nodes[grab_idx].prev = pin3;

    // Gentle desperate kicking & free-arm flail
    const float flail = std::sin(a.state_timer * 10.5f);
    a.nodes[free_idx].pos.x += flail * 18.0f * dt;
    a.nodes[0].pos.x = lerpf(a.nodes[0].pos.x, a.ledge_pin.x + a.ledge_water_norm.x * 5.0f, dt * 4.0f);
    a.nodes[0].pos.y = lerpf(a.nodes[0].pos.y, a.ledge_pin.y + a.ledge_water_norm.y * 5.0f, dt * 4.0f);
    a.nodes[4].pos.x += flail * 10.0f * dt;
    a.nodes[5].pos.x -= flail * 10.0f * dt;

    solve_constraints(a);
    a.nodes[grab_idx].pos = pin3;
    a.nodes[0].pos.z = clampf(a.nodes[0].pos.z, -8.0f, 3.0f);
    a.nodes[1].pos.z = clampf(a.nodes[1].pos.z, -2.0f, 10.0f);
    a.nodes[4].pos.z = clampf(a.nodes[4].pos.z, -16.0f, -4.0f);
    a.nodes[5].pos.z = clampf(a.nodes[5].pos.z, -16.0f, -4.0f);
    a.torso_rot = flail * 0.24f;
    a.grounded_pos = a.nodes[0].pos.xy();

    if (a.state_timer >= a.ledge_hang_limit) {
        if (a.courage >= 0.50f && a.hp > 0) {
            // Pull back onto dry land!
            const Vec2 safe_p = a.ledge_pin - a.ledge_water_norm * 16.0f;
            if (!env.is_in_water(safe_p.x, safe_p.y)) {
                reset_nodes_upright(a, safe_p, {0.0f, 0.0f}, dt);
                a.grounded_pos = safe_p;
                a.state = STATE_GETTING_UP;
                a.state_timer = 0.0f;
                return;
            }
        }
        // Exhausted grip slips into the canal!
        a.state = STATE_IN_WATER;
        a.hp = 0;
        a.grounded_pos = a.ledge_pin + a.ledge_water_norm * 14.0f;
    }
}

void EuphoriaSystem::step_getting_up(RageActor& a, float dt) {
    // Weighty RDR2 4-phase recovery (1.40s):
    // Roll & Plant Palms -> Heavy Push-Up to Half-Kneel -> Heave Off Front Knee -> Groggy Stand
    const float t = clampf(a.state_timer / 1.40f, 0.0f, 1.0f);
    const Vec2 base = a.nodes[0].pos.xy();
    const Vec2 fall_fwd(std::cos(a.fall_angle), std::sin(a.fall_angle));
    const Vec2 fall_right(-fall_fwd.y, fall_fwd.x);
    const float k = clampf(dt * 9.0f, 0.0f, 1.0f);

    Vec3 t_torso{base.x, base.y, kTorsoZ};
    Vec3 t_head{base.x, base.y, kHeadZ};
    Vec3 t_hl{base.x - 8.2f, base.y, kHandZ};
    Vec3 t_hr{base.x + 8.2f, base.y, kHandZ};
    Vec3 t_fl{base.x - 3.2f, base.y, kFeetZ};
    Vec3 t_fr{base.x + 3.2f, base.y, kFeetZ};

    if (t < 0.28f) {
        // Phase 1: Roll onto chest & plant palms, draw left knee up
        const Vec2 h_mid = base + fall_fwd * 6.5f;
        const Vec2 fl_p = base - fall_fwd * 4.5f - fall_right * 4.0f;
        const Vec2 fr_p = base - fall_fwd * 9.0f + fall_right * 3.5f;
        const Vec2 hd_p = base + fall_fwd * 8.0f;
        t_torso = {base.x, base.y, 4.2f};
        t_head = {hd_p.x, hd_p.y, 7.5f};
        t_hl = {h_mid.x - fall_right.x * 5.0f, h_mid.y - fall_right.y * 5.0f, 1.2f};
        t_hr = {h_mid.x + fall_right.x * 5.0f, h_mid.y + fall_right.y * 5.0f, 1.2f};
        t_fl = {fl_p.x, fl_p.y, 1.5f};
        t_fr = {fr_p.x, fr_p.y, 1.5f};
    } else if (t < 0.60f) {
        // Phase 2: Heavy push-up onto half-kneel with subtle effort tremor
        const float tremor = std::sin(a.state_timer * 24.0f) * 0.45f;
        const float hand_z = (t > 0.50f) ? 6.5f : 1.5f;
        const Vec2 h_mid = base + fall_fwd * 5.0f;
        const Vec2 fl_p = base + fall_fwd * 2.0f - fall_right * 3.5f;
        const Vec2 fr_p = base - fall_fwd * 5.5f + fall_right * 3.5f;
        const Vec2 hd_p = base + fall_fwd * 4.5f;
        t_torso = {base.x, base.y, 8.0f + tremor};
        t_head = {hd_p.x, hd_p.y, 14.5f};
        t_hl = {h_mid.x - fall_right.x * 5.8f, h_mid.y - fall_right.y * 5.8f, hand_z};
        t_hr = {h_mid.x + fall_right.x * 5.8f, h_mid.y + fall_right.y * 5.8f, hand_z};
        t_fl = {fl_p.x, fl_p.y, 1.5f};
        t_fr = {fr_p.x, fr_p.y, 1.5f};
    } else if (t < 0.86f) {
        // Phase 3: Heave up off front knee & step back foot forward
        t_torso = {base.x, base.y, 10.6f};
        t_head = {base.x + fall_fwd.x * 1.5f, base.y + fall_fwd.y * 1.5f, 19.8f};
        t_hl = {base.x - 8.0f, base.y, 11.5f};
        t_hr = {base.x + 8.0f, base.y, 11.5f};
        t_fl = {base.x - 3.2f, base.y, 1.8f};
        t_fr = {base.x + fall_right.x * 3.2f, base.y + fall_right.y * 3.2f, 1.8f};
    } else {
        // Phase 4: Groggy head-shake & settle upright
        const float sway = std::sin(a.state_timer * 14.0f) * (1.0f - t) * 4.5f;
        t_head.x += sway;
    }

    auto lerp3 = [k](const Vec3& c, const Vec3& g) -> Vec3 {
        return {lerpf(c.x, g.x, k), lerpf(c.y, g.y, k), lerpf(c.z, g.z, k)};
    };
    a.nodes[0].pos = lerp3(a.nodes[0].pos, t_torso);
    a.nodes[1].pos = lerp3(a.nodes[1].pos, t_head);
    a.nodes[2].pos = lerp3(a.nodes[2].pos, t_hl);
    a.nodes[3].pos = lerp3(a.nodes[3].pos, t_hr);
    a.nodes[4].pos = lerp3(a.nodes[4].pos, t_fl);
    a.nodes[5].pos = lerp3(a.nodes[5].pos, t_fr);
    a.torso_rot = lerpf(a.torso_rot, 0.0f, k);
    a.grounded_pos = a.nodes[0].pos.xy();

    if (t >= 1.0f) {
        a.state = STATE_GROUNDED_WALK;
        a.grounded_vel = {0.0f, 0.0f};
        reset_nodes_upright(a, base, {0.0f, 0.0f}, dt);
    }
}

void EuphoriaSystem::pack_snapshot(std::vector<float>& out) const {
    out.resize(actors_.size() * kActorSnapshotStride);
    for (size_t i = 0; i < actors_.size(); ++i) {
        const auto& a = actors_[i];
        float* dst = out.data() + i * kActorSnapshotStride;
        dst[0] = static_cast<float>(a.id);
        dst[1] = static_cast<float>(static_cast<int32_t>(a.state));
        dst[2] = a.nodes[0].pos.x; dst[3] = a.nodes[0].pos.y; dst[4] = a.nodes[0].pos.z;
        dst[5] = a.torso_rot;
        dst[6] = a.nodes[1].pos.x; dst[7] = a.nodes[1].pos.y; dst[8] = a.nodes[1].pos.z;
        dst[9] = a.nodes[2].pos.x; dst[10] = a.nodes[2].pos.y; dst[11] = a.nodes[2].pos.z;
        dst[12] = a.nodes[3].pos.x; dst[13] = a.nodes[3].pos.y; dst[14] = a.nodes[3].pos.z;
        dst[15] = a.nodes[4].pos.x; dst[16] = a.nodes[4].pos.y; dst[17] = a.nodes[4].pos.z;
        dst[18] = a.nodes[5].pos.x; dst[19] = a.nodes[5].pos.y; dst[20] = a.nodes[5].pos.z;
        dst[21] = a.grounded_vel.x; dst[22] = a.grounded_vel.y;
        dst[23] = a.fall_angle;
    }
}

int32_t EuphoriaSystem::count_active_ragdolls() const {
    int32_t c = 0;
    for (const auto& a : actors_) {
        if (a.state != STATE_GROUNDED_WALK && a.state != STATE_IN_WATER && a.state != STATE_DOWNED) {
            ++c;
        }
    }
    return c;
}

} // namespace rage
