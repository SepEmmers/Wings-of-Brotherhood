#include "rage_vehicles.hpp"
#include "rage_euphoria.hpp"
#include "rage_destruction.hpp"

namespace rage {

namespace {
constexpr float kWagonRearAxleX = -25.0f;      // Rear axle behind compact wagon center (-0.52 m)
constexpr float kWagonBolsterX = 25.0f;        // Fifth-wheel kingpin ahead of center (+0.52 m)
constexpr float kDrawbarPoleLen = 46.0f;       // Shaft/pole length ahead of bolster (coupler at +71 px)
constexpr float kHorseAheadOfCoupler = 28.0f;  // Horse center ahead of harness coupler (+0.58 m)
constexpr float kHorseAnchorOffset = kWagonBolsterX + kDrawbarPoleLen + kHorseAheadOfCoupler;  // 99.0 px equilibrium
} // namespace

VehicleSystem::VehicleSystem() {
    detached_.resize(kMaxDetachedParts);
}

void VehicleSystem::clear() {
    vehicles_.clear();
    for (auto& d : detached_) d.active = false;
    detached_cursor_ = 0;
    last_impact_mag_ = 0.0f;
}

float VehicleSystem::consume_last_impact_mag() {
    const float out = last_impact_mag_;
    last_impact_mag_ = 0.0f;
    return out;
}

int32_t VehicleSystem::spawn_vehicle(int32_t id, int32_t kind, float x, float y, float heading, float hx, float hy) {
    const Vec2 fwd(std::cos(heading), std::sin(heading));
    RageVehicle* target = find_vehicle(id);
    if (!target) {
        vehicles_.emplace_back();
        target = &vehicles_.back();
    }
    *target = RageVehicle{};
    target->id = id;
    target->kind = static_cast<VehicleKind>(kind);
    target->pos = {x, y};
    target->heading = heading;
    target->horse_heading = heading;
    if (target->kind == VEH_RIDING_HORSE) {
        target->horse_pos = target->pos;
        target->hx = 16.0f;
        target->hy = 11.0f;
        target->mass = 2.6f;
    } else if (target->kind == VEH_CANAL_BARGE) {
        target->horse_pos = target->pos;
        target->hx = std::max(10.0f, hx);
        target->hy = std::max(8.0f, hy);
        target->mass = 7.5f;
    } else {
        target->horse_pos = target->pos + fwd * kHorseAnchorOffset;
        target->hx = std::max(10.0f, hx);
        target->hy = std::max(8.0f, hy);
        target->mass = 5.0f;
    }
    target->parts_mask = PART_ALL_WAGON;
    target->part_hp = {220.0f, 220.0f, 220.0f, 220.0f, 170.0f, 170.0f, 180.0f, 340.0f};
    return id;
}

RageVehicle* VehicleSystem::find_vehicle(int32_t id) {
    for (auto& v : vehicles_) {
        if (v.id == id) return &v;
    }
    return nullptr;
}

const RageVehicle* VehicleSystem::find_vehicle(int32_t id) const {
    for (const auto& v : vehicles_) {
        if (v.id == id) return &v;
    }
    return nullptr;
}

void VehicleSystem::set_controls(int32_t id, int32_t driver_id, float throttle, float steer, bool handbrake) {
    RageVehicle* v = find_vehicle(id);
    if (!v) return;
    v->driver_id = driver_id;
    v->throttle = clampf(throttle, -1.0f, 2.0f);
    v->steer = clampf(steer, -1.0f, 1.0f);
    v->handbrake = handbrake;
}

int32_t VehicleSystem::get_nearest_vehicle(float x, float y, float max_dist) const {
    int32_t best_id = -1;
    float best_d2 = max_dist * max_dist;
    const Vec2 qp(x, y);
    for (const auto& v : vehicles_) {
        const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
        float min_d2 = (v.pos - qp).len_sq();
        if (v.kind == VEH_HORSE_CART || v.kind == VEH_CARGO_WAGON) {
            min_d2 = std::min(min_d2, ((v.pos + fwd * 25.0f) - qp).len_sq());
            min_d2 = std::min(min_d2, (((v.pos + v.horse_pos) * 0.5f) - qp).len_sq());
        }
        if (min_d2 <= best_d2) {
            best_d2 = min_d2;
            best_id = v.id;
        }
    }
    return best_id;
}

int32_t VehicleSystem::whistle_horse(float tx, float ty) {
    int32_t best_id = -1;
    float best_d2 = 1600.0f * 1600.0f;
    const Vec2 tp(tx, ty);
    for (const auto& v : vehicles_) {
        if (v.kind != VEH_RIDING_HORSE || v.driver_id != -1) continue;
        const float d2 = (v.pos - tp).len_sq();
        if (d2 < best_d2) {
            best_d2 = d2;
            best_id = v.id;
        }
    }
    if (best_id >= 0) {
        if (RageVehicle* h = find_vehicle(best_id)) {
            h->whistle_active = true;
            h->whistle_target = tp;
            h->hitched_to_post = false;
            h->panic_t = 0.0f;
        }
    }
    return best_id;
}

void VehicleSystem::set_horse_hitched(int32_t veh_id, bool hitched) {
    if (RageVehicle* v = find_vehicle(veh_id)) {
        v->hitched_to_post = hitched;
    }
}

void VehicleSystem::spawn_detached_part(DetachedPartKind kind, const Vec3& pos, const Vec3& vel, float heading, float v_spin) {
    DetachedPart& d = detached_[detached_cursor_];
    detached_cursor_ = (detached_cursor_ + 1) % kMaxDetachedParts;
    d.active = true;
    d.kind = kind;
    d.pos = pos;
    d.vel = vel;
    d.heading = heading;
    d.pitch = 0.0f;
    d.roll = 0.0f;
    d.spin = 0.0f;
    d.v_spin = v_spin;
    d.max_life = 11.0f;
    d.life = d.max_life;
    d.in_water = false;
}

int VehicleSystem::count_intact_wheels(const RageVehicle& v) const {
    int c = 0;
    for (int i = 0; i < 4; ++i) {
        if ((v.parts_mask & (1u << i)) != 0u) ++c;
    }
    return c;
}

void VehicleSystem::break_part(RageVehicle& v, int idx, const Vec2& impulse_vel, DestructionSystem& destruction) {
    const uint32_t bit = 1u << idx;
    if ((v.parts_mask & bit) == 0u) return;
    v.parts_mask &= ~bit;
    v.part_hp[idx] = 0.0f;
    last_impact_mag_ = std::max(last_impact_mag_, 165.0f);

    const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
    const Vec2 right(-fwd.y, fwd.x);
    v.susp_v_bounce += 0.85f;

    if (idx < 4) {
        const float sx = (idx < 2) ? 25.0f : -25.0f;
        const float sy = (idx % 2 == 0) ? -22.0f : 22.0f;
        const Vec2 wp = v.pos + fwd * sx + right * sy;
        const Vec2 out_dir = (right * (sy > 0.0f ? 1.0f : -1.0f) + fwd * 0.45f).normalized();
        const Vec2 roll_v = v.vel * 0.85f + out_dir * 95.0f + impulse_vel * 0.25f;
        const float roll_hdg = std::atan2(roll_v.y, roll_v.x);
        spawn_detached_part(DPART_WHEEL, {wp.x, wp.y, 16.0f}, {roll_v.x, roll_v.y, 65.0f}, roll_hdg, 9.5f);
        destruction.emit_splinters(wp, 8, MAT_WOOD_CRATE, roll_v, 115.0f);
        v.susp_v_roll += (sy > 0.0f ? 0.95f : -0.95f);
        v.susp_v_pitch += (sx > 0.0f ? -0.75f : 0.75f);
    } else if (idx == 4 || idx == 5) {
        const float sy = (idx == 4) ? -21.0f : 21.0f;
        const Vec2 rp = v.pos + right * sy;
        spawn_detached_part(DPART_RAIL, {rp.x, rp.y, 18.0f}, {right.x * sy * 2.5f + v.vel.x * 0.4f, right.y * sy * 2.5f + v.vel.y * 0.4f, 88.0f}, v.heading, 6.0f);
        spawn_detached_part(DPART_CRATE, {v.pos.x, v.pos.y, 20.0f}, {right.x * sy * 2.2f, right.y * sy * 2.2f, 110.0f}, v.heading + 0.5f, 4.5f);
        destruction.emit_splinters(rp, 8, MAT_WOOD_CRATE, v.vel, 120.0f);
    } else if (idx == 6) {
        const Vec2 tp = v.pos - fwd * 34.0f;
        spawn_detached_part(DPART_TAILGATE, {tp.x, tp.y, 16.0f}, {-fwd.x * 55.0f, -fwd.y * 55.0f, 82.0f}, v.heading, 5.0f);
        spawn_detached_part(DPART_CRATE, {tp.x, tp.y, 20.0f}, {-fwd.x * 75.0f, -fwd.y * 75.0f, 105.0f}, v.heading, 4.0f);
        destruction.emit_splinters(tp, 8, MAT_WOOD_CRATE, v.vel, 120.0f);
    } else if (idx == 7) {
        v.horse_detached = true;
        v.panic_t = 4.5f;
        v.rear_t = 0.65f;
        v.gait_level = 4;
        destruction.emit_splinters(v.pos + fwd * 32.0f, 8, MAT_WOOD_CRATE, v.vel, 110.0f);
    }
}

void VehicleSystem::damage_vehicle_part(int32_t veh_id, uint32_t part_bit, DestructionSystem& destruction) {
    RageVehicle* v = find_vehicle(veh_id);
    if (!v) return;
    for (int i = 0; i < 8; ++i) {
        if (part_bit == (1u << i)) {
            break_part(*v, i, {0.0f, 0.0f}, destruction);
            return;
        }
    }
}

void VehicleSystem::damage_wagon_at(RageVehicle& v, const Vec2& world_hit, float impact_mag, const Vec2& hit_vel, DestructionSystem& destruction) {
    if (v.kind == VEH_CANAL_BARGE || v.kind == VEH_RIDING_HORSE || impact_mag < 88.0f) return;
    last_impact_mag_ = std::max(last_impact_mag_, impact_mag);

    const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
    const Vec2 right(-fwd.y, fwd.x);
    const Vec2 rel = world_hit - v.pos;
    const float lx = rel.dot(fwd);
    const float ly = rel.dot(right);

    // Choose nearest intact part matching impact quadrant
    int target_idx = -1;
    if (lx > 22.0f && std::abs(ly) < 10.0f && (v.parts_mask & PART_HITCH)) {
        target_idx = 7;
    } else if (lx < -22.0f && std::abs(ly) < 14.0f && (v.parts_mask & PART_TAILGATE)) {
        target_idx = 6;
    } else {
        const int wheel_idx = (lx >= 0.0f ? 0 : 2) + (ly >= 0.0f ? 1 : 0);
        const int rail_idx = (ly < 0.0f) ? 4 : 5;
        if ((v.parts_mask & (1u << wheel_idx)) != 0u) {
            target_idx = wheel_idx;
        } else if ((v.parts_mask & (1u << rail_idx)) != 0u) {
            target_idx = rail_idx;
        } else {
            for (int k = 0; k < 8; ++k) {
                if ((v.parts_mask & (1u << k)) != 0u) { target_idx = k; break; }
            }
        }
    }

    if (target_idx >= 0) {
        v.part_hp[target_idx] -= impact_mag * 0.55f;
        if (v.part_hp[target_idx] <= 0.0f) {
            break_part(v, target_idx, hit_vel, destruction);
        }
    }
}

void VehicleSystem::apply_blast_impulse(const Vec2& epicenter, float radius, float peak_impulse, DestructionSystem& destruction) {
    for (auto& v : vehicles_) {
        const Vec2 diff = v.pos - epicenter;
        const float d = diff.len();
        if (v.kind == VEH_RIDING_HORSE) {
            if (d <= radius * 2.1f) {
                v.rear_t = std::max(v.rear_t, 0.62f);
                if (!v.hitched_to_post && v.driver_id == -1) {
                    v.panic_t = std::max(v.panic_t, 2.6f);
                    v.heading = std::atan2(diff.y, diff.x);
                    v.horse_heading = v.heading;
                    v.gait_level = 4;
                }
            }
            if (d <= radius) {
                const float falloff = 1.0f - (d / std::max(1.0f, radius));
                v.vel += diff.normalized({1.0f, 0.0f}) * ((peak_impulse * falloff) / v.mass);
            }
            continue;
        }
        const float h_d = (v.horse_pos - epicenter).len();
        if (v.kind != VEH_CANAL_BARGE && h_d <= radius * 1.95f) {
            v.panic_t = std::max(v.panic_t, 3.8f);
            v.rear_t = std::max(v.rear_t, 0.58f);
            v.gait_level = 4;
        }
        if (d > radius) continue;
        const float falloff = 1.0f - (d / std::max(1.0f, radius));
        const Vec2 dir = diff.normalized({1.0f, 0.0f});
        const float push = (peak_impulse * falloff) / v.mass;
        v.vel += dir * push;
        v.blast_vel += dir * push;
        v.ang_vel += (dir.x * 0.5f - dir.y * 0.4f) * falloff * 1.4f;
        v.susp_v_bounce += 1.15f * falloff;
        damage_wagon_at(v, epicenter, peak_impulse * falloff * 0.85f, dir * push, destruction);
    }
}

void VehicleSystem::set_vehicle_airlifted(int32_t id, bool active, float x, float y, float z, float heading, float vx, float vy, DestructionSystem& destruction, EuphoriaSystem& euphoria) {
    RageVehicle* vp = find_vehicle(id);
    if (!vp) return;
    RageVehicle& v = *vp;
    if (active) {
        v.airlifted = true;
        v.driver_id = -1;
        v.whistle_active = false;
        v.hitched_to_post = false;
        v.pos = {x, y};
        v.airlift_z = std::max(0.0f, z);
        v.airlift_vz = 0.0f;
        v.heading = heading;
        v.horse_heading = heading;
        v.vel = {vx, vy};
        v.horse_vel = {vx, vy};
        if (v.kind == VEH_HORSE_CART || v.kind == VEH_CARGO_WAGON) {
            const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
            v.horse_pos = v.pos + fwd * kHorseAnchorOffset;
        } else {
            v.horse_pos = v.pos;
        }
    } else if (v.airlifted) {
        v.airlifted = false;
        v.vel = {vx, vy};
        v.horse_vel = {vx, vy};
        v.airlift_vz = -35.0f;
        if (v.airlift_z <= 1.0f) {
            v.airlift_z = 0.0f;
            v.airlift_vz = 0.0f;
            last_impact_mag_ = std::max(last_impact_mag_, 140.0f);
            damage_wagon_at(v, v.pos, 140.0f, v.vel, destruction);
            destruction.trigger_shockwave(v.pos.x, v.pos.y, 120.0f, 220.0f, false, euphoria, *this);
        }
    }
}

void VehicleSystem::step(float dt, const WorldCollisionEnv& env, float wetness, EuphoriaSystem& euphoria, DestructionSystem& destruction) {
    const float h = clampf(dt, 0.001f, 0.033f);

    for (auto& v : vehicles_) {
        if (v.airlifted) {
            v.gait_phase += h * 3.0f;
            v.susp_roll = std::sin(v.gait_phase * 2.5f) * 0.14f;
            v.susp_pitch = clampf(v.airlift_z * 0.001f, 0.0f, 0.10f);
            continue;
        }
        if (v.airlift_z > 0.0f) {
            v.airlift_vz -= 520.0f * h;
            v.airlift_z += v.airlift_vz * h;
            v.pos += v.vel * h;
            if (v.kind == VEH_HORSE_CART || v.kind == VEH_CARGO_WAGON) {
                const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
                v.horse_pos = v.pos + fwd * kHorseAnchorOffset;
            } else {
                v.horse_pos = v.pos;
            }
            if (v.airlift_z <= 0.0f) {
                v.airlift_z = 0.0f;
                v.airlift_vz = 0.0f;
                last_impact_mag_ = std::max(last_impact_mag_, 220.0f);
                damage_wagon_at(v, v.pos, 220.0f, v.vel, destruction);
                destruction.trigger_shockwave(v.pos.x, v.pos.y, 135.0f, 265.0f, false, euphoria, *this);
                v.vel = v.vel * 0.35f;
                v.susp_v_bounce += 0.45f;
            }
            continue;
        }
        const Vec2 prev_pos = v.pos;
        if (v.kind == VEH_CANAL_BARGE) {
            step_barge(v, h, env);
        } else if (v.kind == VEH_RIDING_HORSE) {
            step_riding_horse(v, h, env);
        } else {
            step_horse_wagon(v, h, env, wetness, destruction);
        }
        const Vec2 step_disp = v.pos - prev_pos;
        const float spd = v.vel.len();
        const float hit_r = std::max(v.hx, v.hy) + 5.0f;
        const Vec2 nfwd(std::cos(v.heading), std::sin(v.heading));

        // Riding Horse / Wagon / Barge collisions against Euphoria actors
        for (auto& a : euphoria.actors()) {
            if (a.id == v.driver_id) continue;
            const Vec2 ap = a.nodes[0].pos.xy();
            if (v.kind == VEH_RIDING_HORSE) {
                const float hd = (ap - v.pos).len();
                if (spd > 52.0f && hd <= 18.0f && a.state != STATE_IN_WATER) {
                    const Vec2 hpush = (ap - v.pos).normalized(nfwd);
                    const float imp = clampf(spd * 1.15f, 80.0f, 240.0f);
                    euphoria.apply_impulse(a.id, hpush.x * imp + v.vel.x * 0.35f, hpush.y * imp + v.vel.y * 0.35f, spd * 0.32f);
                    last_impact_mag_ = std::max(last_impact_mag_, spd * 0.55f);
                }
                continue;
            }
            const float d = (ap - v.pos).len();
            if (d <= hit_r) {
                if (a.state == STATE_DOWNED && spd < 185.0f) {
                    a.nodes[0].pos.x += step_disp.x;
                    a.nodes[0].pos.y += step_disp.y;
                    a.nodes[0].prev.x += step_disp.x;
                    a.nodes[0].prev.y += step_disp.y;
                    a.grounded_pos = a.nodes[0].pos.xy();
                } else if (spd > 34.0f && a.state != STATE_IN_WATER) {
                    const Vec2 push = (ap - v.pos).normalized(nfwd);
                    const float imp = clampf(spd * 1.45f, 75.0f, 340.0f);
                    euphoria.apply_impulse(a.id, push.x * imp + v.vel.x * 0.45f, push.y * imp + v.vel.y * 0.45f, spd * 0.40f);
                    last_impact_mag_ = std::max(last_impact_mag_, spd * 0.65f);
                }
            }
            // Draft horse trampling hit check
            if (v.kind != VEH_CANAL_BARGE && v.horse_vel.len() > 68.0f && a.state != STATE_IN_WATER) {
                const float hd = (ap - v.horse_pos).len();
                if (hd <= 20.0f) {
                    const Vec2 hpush = (ap - v.horse_pos).normalized();
                    euphoria.apply_impulse(a.id, hpush.x * 165.0f, hpush.y * 165.0f, 82.0f);
                }
            }
        }

        // Ramming destructible stalls, fences, crates & kegs (requires galloping impact for horses!)
        const float ram_thresh = (v.kind == VEH_RIDING_HORSE) ? 135.0f : 65.0f;
        if (spd > ram_thresh) {
            if (destruction.check_vehicle_ram(v.pos, hit_r, v.vel, v.mass)) {
                if (v.kind != VEH_RIDING_HORSE) {
                    damage_wagon_at(v, v.pos + nfwd * v.hx, spd * 0.55f, v.vel, destruction);
                    v.susp_v_pitch += 0.35f;
                    v.susp_v_bounce += 0.35f;
                } else {
                    v.rear_t = std::max(v.rear_t, 0.35f);
                }
                v.vel = v.vel * 0.72f;
            }
        }
    }

    step_detached_parts(h, env);
}

void VehicleSystem::step_barge(RageVehicle& v, float dt, const WorldCollisionEnv& env) {
    const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
    const Vec2 right(-fwd.y, fwd.x);
    const float fwd_spd = v.vel.dot(fwd);
    const float steer_sign = (fwd_spd >= -10.0f) ? 1.0f : -1.0f;
    const float spd_f = clampf(std::abs(fwd_spd) / 60.0f, 0.25f, 1.0f);

    if (v.driver_id != -1) {
        v.vel += fwd * (v.throttle * 170.0f * dt);
        v.ang_vel = lerpf(v.ang_vel, v.steer * steer_sign * 1.32f * spd_f, dt * 7.5f);
    } else {
        v.ang_vel *= std::pow(0.08f, dt);
    }
    v.heading = wrap_angle(v.heading + v.ang_vel * dt);

    const Vec2 nfwd(std::cos(v.heading), std::sin(v.heading));
    const Vec2 nright(-nfwd.y, nfwd.x);
    float vf = v.vel.dot(nfwd) * std::pow(v.driver_id == -1 ? 0.90f : 0.985f, dt * 60.0f);
    float vl = v.vel.dot(nright) * std::pow(0.90f, dt * 60.0f);
    vf = clampf(vf, -90.0f, 132.0f);
    v.vel = nfwd * vf + nright * vl;

    const Vec2 prev_p = v.pos;
    Vec2 next_p = v.pos + v.vel * dt;
    if (!env.is_in_water(next_p.x, next_p.y)) {
        if (env.is_in_water(next_p.x, prev_p.y)) { next_p.y = prev_p.y; v.vel.y *= -0.35f; }
        else if (env.is_in_water(prev_p.x, next_p.y)) { next_p.x = prev_p.x; v.vel.x *= -0.35f; }
        else { next_p = prev_p; v.vel = v.vel * -0.30f; }
    }
    v.pos = next_p;
}

void VehicleSystem::step_riding_horse(RageVehicle& v, float dt, const WorldCollisionEnv& env) {
    v.spur_cd = std::max(0.0f, v.spur_cd - dt);
    v.coast_t = std::max(0.0f, v.coast_t - dt);
    v.panic_t = std::max(0.0f, v.panic_t - dt);
    v.rear_t = std::max(0.0f, v.rear_t - dt);
    v.kick_t = std::max(0.0f, v.kick_t - dt);
    v.kick_cd = std::max(0.0f, v.kick_cd - dt);
    v.rein_brake_t = std::max(0.0f, v.rein_brake_t - dt);

    const float cur_spd = v.vel.len();

    if (v.panic_t > 0.0f) {
        v.gait_level = std::max(v.gait_level, 3);
        v.whistle_active = false;
        const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
        v.vel = fwd * lerpf(cur_spd, 205.0f, clampf(dt * 4.5f, 0.0f, 1.0f));
    } else if (v.driver_id != -1) {
        v.whistle_active = false;
        v.hitched_to_post = false;
        if (v.kick_t > 0.05f) {
            v.gait_level = 0;
            v.vel = v.vel * std::pow(0.08f, dt);
        } else if (v.handbrake) {
            v.coast_t = 0.0f;
            if (cur_spd > 130.0f) {
                v.rein_brake_t = 0.35f;
                v.gait_level = 0;
                v.vel = v.vel * std::pow(0.02f, dt);
            } else if (cur_spd < 45.0f && v.rear_t <= 0.0f && v.spur_cd <= 0.0f) {
                v.rear_t = 0.62f;
                v.spur_cd = 0.70f;
                v.gait_level = 0;
                v.vel = {0.0f, 0.0f};
            } else {
                v.gait_level = 0;
                v.vel = v.vel * std::pow(0.01f, dt);
            }
        } else {
            // Character-style camera-relative 2D directional movement: (throttle, steer) = (move_x, move_y)
            const Vec2 move_in(v.throttle, v.steer);
            const float mag = move_in.len();
            if (mag > 0.15f) {
                const bool sprint = (mag > 1.25f);
                if (sprint) {
                    v.rear_t = 0.0f;
                    v.rein_brake_t = 0.0f;
                }
                if (v.rear_t > 0.15f) {
                    v.gait_level = 0;
                    v.vel = v.vel * std::pow(0.02f, dt);
                } else {
                    const Vec2 dir = move_in * (1.0f / mag);
                    const float tgt_hdg = std::atan2(dir.y, dir.x);
                    const float diff = wrap_angle(tgt_hdg - v.heading);
                    v.heading = wrap_angle(v.heading + clampf(diff, -14.0f * dt, 14.0f * dt));
                    v.gait_level = sprint ? 4 : 2;
                    const float tgt_spd = sprint ? 355.0f : 195.0f;
                    const Vec2 tgt_vel = dir * tgt_spd;
                    const float blend = clampf(dt * (sprint ? 18.0f : 14.0f), 0.0f, 1.0f);
                    v.vel.x = lerpf(v.vel.x, tgt_vel.x, blend);
                    v.vel.y = lerpf(v.vel.y, tgt_vel.y, blend);
                }
            } else {
                v.gait_level = 0;
                const float stop_blend = clampf(dt * 16.0f, 0.0f, 1.0f);
                v.vel.x = lerpf(v.vel.x, 0.0f, stop_blend);
                v.vel.y = lerpf(v.vel.y, 0.0f, stop_blend);
            }
        }
    } else if (v.whistle_active) {
        const Vec2 to_t = v.whistle_target - v.pos;
        const float dist = to_t.len();
        if (dist <= 54.0f) {
            v.whistle_active = false;
            v.gait_level = 0;
            v.vel = {0.0f, 0.0f};
        } else {
            v.gait_level = (dist > 190.0f) ? 3 : (dist > 95.0f ? 2 : 1);
            const float base_ang = std::atan2(to_t.y, to_t.x);
            float chosen_ang = base_ang;
            static constexpr float kWhiskerOffs[5] = {0.0f, 0.45f, -0.45f, 0.95f, -0.95f};
            for (float off : kWhiskerOffs) {
                const float ca = base_ang + off;
                const Vec2 dir(std::cos(ca), std::sin(ca));
                const Vec2 p_mid = v.pos + dir * 20.0f;
                const Vec2 p_far = v.pos + dir * 38.0f;
                if (!env.is_blocked_circle(p_mid.x, p_mid.y, 12.0f) && !env.is_blocked_circle(p_far.x, p_far.y, 12.0f)) {
                    chosen_ang = ca;
                    break;
                }
            }
            const float diff = wrap_angle(chosen_ang - v.heading);
            v.heading = wrap_angle(v.heading + clampf(diff, -3.6f * dt, 3.6f * dt));
            const float w_spd = (v.gait_level >= 3) ? 205.0f : (v.gait_level == 2 ? 142.0f : 76.0f);
            const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
            v.vel = fwd * lerpf(cur_spd, w_spd, clampf(dt * 6.0f, 0.0f, 1.0f));
        }
    } else {
        v.gait_level = 0;
        const float stop_blend = clampf(dt * 12.0f, 0.0f, 1.0f);
        v.vel.x = lerpf(v.vel.x, 0.0f, stop_blend);
        v.vel.y = lerpf(v.vel.y, 0.0f, stop_blend);
    }

    Vec2 next_pos = v.pos + v.vel * dt;
    env.resolve_circle_colliders(next_pos, v.vel, 13.0f, 0.10f);
    if (env.is_in_water(next_pos.x, next_pos.y)) {
        next_pos = v.pos;
        v.vel = v.vel * -0.20f;
        v.gait_level = 0;
        v.whistle_active = false;
    }
    v.pos = next_pos;
    v.horse_pos = v.pos;
    v.horse_vel = v.vel;
    v.horse_heading = v.heading;
    v.gait_phase += v.vel.len() * dt * 0.085f;
}

bool VehicleSystem::trigger_horse_kick(int32_t veh_id, float aim_x, float aim_y, EuphoriaSystem& euphoria, DestructionSystem& destruction) {
    RageVehicle* vp = find_vehicle(veh_id);
    if (!vp || vp->kind != VEH_RIDING_HORSE) return false;
    RageVehicle& v = *vp;
    if (v.kick_cd > 0.0f || v.rear_t > 0.05f) return false;

    v.kick_t = 0.34f;
    v.kick_cd = 0.52f;
    v.gait_level = 0;

    // Turn horse 180 degrees away from target/front direction so hind legs kick IN FRONT of the rider!
    Vec2 attack_dir(aim_x, aim_y);
    if (attack_dir.len_sq() > 0.01f) {
        attack_dir = attack_dir.normalized();
    } else {
        attack_dir = Vec2(std::cos(v.heading), std::sin(v.heading));
    }
    const float atk_ang = std::atan2(attack_dir.y, attack_dir.x);
    v.heading = wrap_angle(atk_ang + kPi);
    v.horse_heading = v.heading;

    const Vec2 fwd(std::cos(v.heading), std::sin(v.heading));
    const Vec2 back = attack_dir;
    const Vec2 kick_origin = v.pos + back * 18.0f;
    v.vel = fwd * 38.0f;
    last_impact_mag_ = std::max(last_impact_mag_, 92.0f);

    for (auto& a : euphoria.actors()) {
        const Vec2 ap(a.nodes[0].pos.x, a.nodes[0].pos.y);
        const Vec2 rel = ap - v.pos;
        if (rel.dot(back) < -10.0f) continue;
        const float d = (ap - kick_origin).len();
        if (d <= 86.0f) {
            const Vec2 kdir = (ap - kick_origin).normalized(back);
            const Vec2 imp = kdir * 215.0f + back * 95.0f;
            euphoria.apply_impulse(a.id, imp.x, imp.y, 118.0f);
            last_impact_mag_ = std::max(last_impact_mag_, 165.0f);
        }
    }

    if (destruction.check_vehicle_ram(kick_origin, 54.0f, back * 260.0f, 3.2f)) {
        last_impact_mag_ = std::max(last_impact_mag_, 145.0f);
    }

    for (auto& ov : vehicles_) {
        if (ov.id == v.id) continue;
        const Vec2 rel = ov.pos - v.pos;
        if (rel.dot(back) >= -10.0f && (ov.pos - kick_origin).len() <= 72.0f) {
            ov.blast_vel += back * 95.0f;
        }
    }
    return true;
}

void VehicleSystem::step_horse_wagon(RageVehicle& v, float dt, const WorldCollisionEnv& env, float wetness, DestructionSystem& destruction) {
    v.spur_cd = std::max(0.0f, v.spur_cd - dt);
    v.coast_t = std::max(0.0f, v.coast_t - dt);
    v.panic_t = std::max(0.0f, v.panic_t - dt);
    v.rear_t = std::max(0.0f, v.rear_t - dt);
    v.rein_brake_t = std::max(0.0f, v.rein_brake_t - dt);
    v.impact_damage_cd = std::max(0.0f, v.impact_damage_cd - dt);

    const int wheels_ok = count_intact_wheels(v);
    const bool hitched = !v.horse_detached && ((v.parts_mask & PART_HITCH) != 0u);
    const int max_gait = v.horse_detached ? 4 : (wheels_ok >= 4 ? 4 : (wheels_ok == 3 ? 2 : 0));

    const Vec2 hfwd_cur(std::cos(v.horse_heading), std::sin(v.horse_heading));
    const float cur_h_spd = v.horse_vel.dot(hfwd_cur);

    // 1. Intuitive RDR2 5-Gait Pace State Machine (W = Trot, Shift+W = Gallop, release = coast down)
    if (v.panic_t > 0.0f) {
        v.gait_level = std::max(v.gait_level, max_gait > 0 ? max_gait : 4);
    } else if (v.driver_id != -1 && hitched) {
        if (v.handbrake) {
            v.coast_t = 0.0f;
            v.rein_brake_t = 0.30f;
            if (v.spur_cd <= 0.0f && v.gait_level > 0) {
                v.gait_level = std::max(0, v.gait_level - 1);
                v.spur_cd = 0.12f;
            } else if (v.gait_level < 0) {
                v.gait_level = 0;
            }
        } else if (v.throttle > 1.25f) {
            v.coast_t = 0.45f;
            v.rear_t = 0.0f;
            if (v.gait_level < 2) {
                v.gait_level = std::min(2, max_gait);
                v.spur_cd = 0.12f;
            } else if (v.spur_cd <= 0.0f && v.gait_level < max_gait) {
                v.gait_level += 1;
                v.spur_cd = 0.14f;
            }
        } else if (v.throttle > 0.25f) {
            v.coast_t = 0.45f;
            const int target_cruise = std::min(2, max_gait);
            if (v.gait_level <= 0) {
                v.gait_level = std::min(1, target_cruise);
                v.spur_cd = 0.30f;
            } else if (v.spur_cd <= 0.0f && v.gait_level < target_cruise) {
                v.gait_level += 1;
                v.spur_cd = 0.34f;
            } else if (v.spur_cd <= 0.0f && v.gait_level > target_cruise) {
                v.gait_level -= 1;
                v.spur_cd = 0.55f;
            }
        } else if (v.throttle < -0.25f) {
            v.coast_t = 0.25f;
            v.rein_brake_t = 0.20f;
            if (v.spur_cd <= 0.0f) {
                if (v.gait_level > 0) {
                    v.gait_level = std::max(0, v.gait_level - 1);
                    v.spur_cd = 0.16f;
                } else if (std::abs(cur_h_spd) < 10.0f && v.gait_level > -1) {
                    v.gait_level = -1;
                    v.spur_cd = 0.28f;
                }
            }
        } else {
            // Releasing W/S holds brief momentum before gliding smoothly down toward HALT
            if (v.coast_t <= 0.0f && v.gait_level != 0 && v.spur_cd <= 0.0f) {
                v.gait_level += (v.gait_level > 0 ? -1 : 1);
                v.spur_cd = 0.50f;
            }
        }
    } else if (v.driver_id == -1 && hitched && v.panic_t <= 0.0f) {
        if (v.gait_level != 0 && v.spur_cd <= 0.0f) {
            v.gait_level += (v.gait_level > 0 ? -1 : 1);
            v.spur_cd = 0.35f;
        }
    }
    if (hitched && v.gait_level > max_gait) v.gait_level = max_gait;

    static constexpr float kGaitSpeeds[6] = {-42.0f, 0.0f, 64.0f, 118.0f, 168.0f, 218.0f};
    const int gait_idx = std::clamp(v.gait_level + 1, 0, 5);
    float tgt_spd = kGaitSpeeds[gait_idx];
    if (v.rear_t > 0.15f) tgt_spd *= 0.20f;
    if (v.handbrake && hitched) tgt_spd *= 0.20f;

    // 2. Steer & Advance Draft Horse (smooth turn + fifth-wheel angle stop)
    v.steer_smooth = lerpf(v.steer_smooth, v.steer, clampf(dt * 10.0f, 0.0f, 1.0f));
    const float h_turn_rate = (v.gait_level >= 4) ? 0.95f : (v.gait_level == 3 ? 1.22f : (v.gait_level == 2 ? 1.60f : 1.90f));
    if (v.panic_t > 0.0f) {
        v.horse_heading = wrap_angle(v.horse_heading + std::sin(v.panic_t * 3.1f) * 1.15f * dt);
    } else if (v.driver_id != -1 && (hitched || !v.horse_detached)) {
        const float rev_sign = (v.gait_level < 0) ? -1.0f : 1.0f;
        v.horse_heading = wrap_angle(v.horse_heading + v.steer_smooth * rev_sign * h_turn_rate * dt);
    }

    if (hitched) {
        const float diff_h = wrap_angle(v.horse_heading - v.heading);
        if (v.gait_level < 0) {
            if (std::abs(diff_h) > 0.82f) {
                v.horse_heading = wrap_angle(v.heading + (diff_h > 0.0f ? 0.82f : -0.82f));
            }
        } else if (std::abs(diff_h) > 1.10f) {
            const float excess = diff_h > 0.0f ? (diff_h - 1.10f) : (diff_h + 1.10f);
            v.heading = wrap_angle(v.heading + excess);
        }
    }

    const Vec2 hfwd(std::cos(v.horse_heading), std::sin(v.horse_heading));
    const float h_proj = v.horse_vel.dot(hfwd);
    const float accel_r = (v.handbrake || tgt_spd < h_proj) ? 5.2f : 3.4f;
    const float next_h_spd = lerpf(h_proj, tgt_spd, clampf(dt * accel_r, 0.0f, 1.0f));
    v.horse_vel = hfwd * next_h_spd;
    Vec2 hnext = v.horse_pos + v.horse_vel * dt;
    env.resolve_circle_colliders(hnext, v.horse_vel, 16.0f, 0.12f);
    if (env.is_in_water(hnext.x, hnext.y)) {
        hnext = v.horse_pos;
        v.horse_vel = v.horse_vel * -0.25f;
        v.gait_level = 0;
    }
    v.horse_pos = hnext;
    v.gait_phase += std::abs(next_h_spd) * dt * 0.072f;

    // Broken-wheel asymmetric pull & cobble scrape state
    const bool miss_fl = (v.parts_mask & PART_WHEEL_FL) == 0u;
    const bool miss_fr = (v.parts_mask & PART_WHEEL_FR) == 0u;
    const bool miss_rl = (v.parts_mask & PART_WHEEL_RL) == 0u;
    const bool miss_rr = (v.parts_mask & PART_WHEEL_RR) == 0u;
    const float missing_left = (miss_fl ? 1.0f : 0.0f) + (miss_rl ? 1.0f : 0.0f);
    const float missing_right = (miss_fr ? 1.0f : 0.0f) + (miss_rr ? 1.0f : 0.0f);

    const Vec2 prev_pos = v.pos;
    v.blast_vel = v.blast_vel * std::pow(0.86f, dt * 60.0f);

    // 3. Exact Non-Holonomic Fifth-Wheel Trailer Kinematics (ZERO bungee rubber-banding!)
    if (hitched) {
        const Vec2 coupler = v.horse_pos - hfwd * kHorseAheadOfCoupler;
        const Vec2 old_wfwd(std::cos(v.heading), std::sin(v.heading));
        const Vec2 prev_rear_axle = v.pos + old_wfwd * kWagonRearAxleX;
        const Vec2 to_coupler = coupler - prev_rear_axle;
        const float old_hdg = v.heading;
        if (to_coupler.len_sq() > 1.0f) {
            const float tgt_hdg = std::atan2(to_coupler.y, to_coupler.x);
            const float track_k = 1.0f - wetness * clampf(std::abs(next_h_spd) / 220.0f, 0.0f, 0.35f);
            v.heading = wrap_angle(v.heading + wrap_angle(tgt_hdg - v.heading) * track_k);
        }
        if (wheels_ok < 4 && std::abs(next_h_spd) > 12.0f) {
            v.heading = wrap_angle(v.heading + (missing_right - missing_left) * 0.45f * dt);
            v.scrape_spark_t = 0.14f;
        } else {
            v.scrape_spark_t = std::max(0.0f, v.scrape_spark_t - dt);
        }
        v.ang_vel = wrap_angle(v.heading - old_hdg) / std::max(0.001f, dt);

        const Vec2 wfwd(std::cos(v.heading), std::sin(v.heading));
        Vec2 next_pos = coupler - wfwd * (kWagonBolsterX + kDrawbarPoleLen) + v.blast_vel * dt;

        // Dual front & rear axle circle checks catch outer wheel-hub bollard clips!
        Vec2 total_corr{0.0f, 0.0f};
        Vec2 hit_point{0.0f, 0.0f};
        bool hit_wall = false;
        const float axle_r = 21.0f;
        for (float ax_off : {19.0f, -19.0f}) {
            Vec2 ac = next_pos + wfwd * ax_off;
            const Vec2 ac_orig = ac;
            Vec2 dummy_v = v.horse_vel;
            if (env.resolve_circle_colliders(ac, dummy_v, axle_r, 0.10f)) {
                const Vec2 c = ac - ac_orig;
                total_corr += c;
                if (c.len_sq() > 1e-5f) {
                    hit_wall = true;
                    hit_point = ac_orig - c.normalized() * axle_r;
                }
            }
        }
        if (hit_wall) {
            const Vec2 pre_h_vel = v.horse_vel;
            next_pos += total_corr;
            v.horse_pos += total_corr;
            const Vec2 cn = total_corr.normalized({1.0f, 0.0f});
            const float impact_vn = std::max(0.0f, -pre_h_vel.dot(cn));
            if (impact_vn > 0.0f) {
                v.horse_vel += cn * impact_vn;
            }
            if (impact_vn > 92.0f && v.impact_damage_cd <= 0.0f) {
                damage_wagon_at(v, hit_point, impact_vn * 1.15f, v.vel, destruction);
                v.impact_damage_cd = 0.48f;
                v.susp_v_bounce += clampf(impact_vn * 0.004f, 0.15f, 0.55f);
                v.susp_v_roll += clampf(v.ang_vel * 0.45f, -0.95f, 0.95f);
            }
        }
        if (env.is_in_water(next_pos.x, next_pos.y)) {
            const Vec2 push_back = v.pos - next_pos;
            next_pos = v.pos;
            v.horse_pos += push_back;
            v.horse_vel = v.horse_vel * -0.25f;
        }
        v.pos = next_pos;
        v.vel = (v.pos - prev_pos) * (1.0f / std::max(0.001f, dt));
    } else {
        // Unhitched wagon rolls out freely under heavy rolling friction
        const Vec2 wfwd(std::cos(v.heading), std::sin(v.heading));
        const Vec2 wright(-wfwd.y, wfwd.x);
        float vf = v.vel.dot(wfwd) * std::pow(wheels_ok <= 2 ? 0.84f : 0.94f, dt * 60.0f);
        float vl = v.vel.dot(wright) * std::pow(0.76f, dt * 60.0f);
        v.vel = wfwd * vf + wright * vl + v.blast_vel * dt;
        v.ang_vel *= std::pow(0.84f, dt * 60.0f);
        v.heading = wrap_angle(v.heading + v.ang_vel * dt);
        Vec2 next_pos = v.pos + v.vel * dt;
        const Vec2 pre_v = v.vel;
        for (float ax_off : {19.0f, -19.0f}) {
            Vec2 ac = next_pos + wfwd * ax_off;
            const Vec2 ac_orig = ac;
            if (env.resolve_circle_colliders(ac, v.vel, 21.0f, 0.25f)) {
                next_pos += (ac - ac_orig);
                const float imp = (v.vel - pre_v).len();
                if (imp > 92.0f && v.impact_damage_cd <= 0.0f) {
                    damage_wagon_at(v, ac_orig, imp, pre_v, destruction);
                    v.impact_damage_cd = 0.48f;
                }
            }
        }
        if (env.is_in_water(next_pos.x, next_pos.y)) {
            next_pos = v.pos;
            v.vel = v.vel * -0.25f;
        }
        v.pos = next_pos;
        v.scrape_spark_t = (wheels_ok < 4 && v.vel.len() > 12.0f) ? 0.14f : std::max(0.0f, v.scrape_spark_t - dt);
    }

    const Vec2 wfwd_final(std::cos(v.heading), std::sin(v.heading));
    const float vf_final = v.vel.dot(wfwd_final);
    v.wheel_spin += vf_final * dt * 0.052f;

    // 4. Spring-Damper Wagon Suspension + Broken Axle Sag (meter units!)
    const float target_roll = (missing_right - missing_left) * 0.11f + clampf(v.ang_vel * vf_final * 0.00032f, -0.10f, 0.10f);
    const float missing_front = (miss_fl ? 1.0f : 0.0f) + (miss_fr ? 1.0f : 0.0f);
    const float missing_rear = (miss_rl ? 1.0f : 0.0f) + (miss_rr ? 1.0f : 0.0f);
    const float target_pitch = (missing_rear - missing_front) * 0.08f + clampf((tgt_spd - vf_final) * 0.00035f, -0.07f, 0.07f);
    const float target_bounce = (wheels_ok <= 2 ? -0.10f : (wheels_ok == 3 ? -0.045f : 0.0f)) + std::sin(v.gait_phase * 2.0f) * clampf(std::abs(vf_final) / 215.0f, 0.0f, 1.0f) * 0.025f;

    v.susp_v_roll += ((target_roll - v.susp_roll) * 42.0f - v.susp_v_roll * 8.5f) * dt;
    v.susp_v_pitch += ((target_pitch - v.susp_pitch) * 40.0f - v.susp_v_pitch * 8.5f) * dt;
    v.susp_v_bounce += ((target_bounce - v.susp_bounce) * 52.0f - v.susp_v_bounce * 9.5f) * dt;
    v.susp_roll = clampf(v.susp_roll + v.susp_v_roll * dt, -0.24f, 0.24f);
    v.susp_pitch = clampf(v.susp_pitch + v.susp_v_pitch * dt, -0.18f, 0.18f);
    v.susp_bounce = clampf(v.susp_bounce + v.susp_v_bounce * dt, -0.14f, 0.12f);
}

void VehicleSystem::step_detached_parts(float dt, const WorldCollisionEnv& env) {
    for (auto& d : detached_) {
        if (!d.active) continue;
        d.life -= dt;
        if (d.life <= 0.0f) { d.active = false; continue; }

        d.in_water = env.is_in_water(d.pos.x, d.pos.y);
        if (d.in_water && d.pos.z <= 2.0f) {
            d.vel.x *= std::pow(0.20f, dt);
            d.vel.y *= std::pow(0.20f, dt);
            d.vel.z = 0.0f;
            d.pos.z = 1.0f + std::sin(d.life * 3.5f) * 0.5f;
            d.roll = lerpf(d.roll, kPi * 0.5f, dt * 4.0f);
            continue;
        }

        d.vel.z -= 410.0f * dt;
        Vec2 p2(d.pos.x + d.vel.x * dt, d.pos.y + d.vel.y * dt);
        Vec2 v2(d.vel.x, d.vel.y);
        env.resolve_circle_colliders(p2, v2, 10.0f, 0.45f);
        d.pos.x = p2.x;
        d.pos.y = p2.y;
        d.pos.z += d.vel.z * dt;
        d.vel.x = v2.x;
        d.vel.y = v2.y;

        if (d.kind == DPART_WHEEL) {
            // Upright rolling spoked wheel until low speed, then wobbles & falls flat!
            const float hspd = v2.len();
            if (d.pos.z <= 18.0f) {
                d.pos.z = 18.0f;
                d.vel.z = std::abs(d.vel.z) > 25.0f ? -d.vel.z * 0.40f : 0.0f;
                d.vel.x *= std::pow(0.68f, dt);
                d.vel.y *= std::pow(0.68f, dt);
                d.spin += (hspd / 18.0f) * dt;
                if (hspd < 28.0f) {
                    d.roll = lerpf(d.roll, kPi * 0.48f, dt * 5.2f);
                    d.pos.z = lerpf(d.pos.z, 4.0f, dt * 4.5f);
                } else {
                    d.roll = std::sin(d.spin * 0.5f) * clampf(1.0f - hspd / 95.0f, 0.0f, 0.35f);
                }
            }
        } else {
            if (d.pos.z <= 2.5f) {
                d.pos.z = 2.5f;
                d.vel.z = std::abs(d.vel.z) > 28.0f ? -d.vel.z * 0.34f : 0.0f;
                d.vel.x *= 0.76f;
                d.vel.y *= 0.76f;
                d.v_spin *= 0.72f;
            }
            d.spin += d.v_spin * dt;
            d.pitch = d.spin * 0.6f;
        }
    }
}

void VehicleSystem::pack_snapshot(std::vector<float>& out) const {
    out.resize(vehicles_.size() * kVehicleSnapshotStride);
    for (size_t i = 0; i < vehicles_.size(); ++i) {
        const auto& v = vehicles_[i];
        float* dst = out.data() + i * kVehicleSnapshotStride;
        dst[0] = static_cast<float>(v.id);
        dst[1] = static_cast<float>(static_cast<int32_t>(v.kind));
        dst[2] = v.pos.x;
        dst[3] = v.pos.y;
        dst[4] = v.heading;
        dst[5] = v.horse_pos.x;
        dst[6] = v.horse_pos.y;
        dst[7] = v.horse_heading;
        dst[8] = v.vel.x;
        dst[9] = v.vel.y;
        dst[10] = static_cast<float>(v.gait_level);
        dst[11] = v.gait_phase;
        dst[12] = v.susp_pitch;
        dst[13] = v.susp_roll;
        dst[14] = (v.airlifted || v.airlift_z > 0.05f) ? (v.airlift_z / 48.0f) : v.susp_bounce;
        dst[15] = static_cast<float>(v.parts_mask);
        dst[16] = static_cast<float>(v.driver_id);
        dst[17] = v.rear_t;
        dst[18] = (v.kind == VEH_RIDING_HORSE) ? v.kick_t : v.rein_brake_t;
        dst[19] = v.wheel_spin;
    }
}

void VehicleSystem::pack_detached_parts(std::vector<float>& out) const {
    int32_t count = 0;
    for (const auto& d : detached_) {
        if (d.active) ++count;
    }
    out.resize(static_cast<size_t>(count) * kDetachedPartStride);
    size_t idx = 0;
    for (const auto& d : detached_) {
        if (!d.active) continue;
        float* dst = out.data() + idx * kDetachedPartStride;
        dst[0] = static_cast<float>(static_cast<int32_t>(d.kind));
        dst[1] = d.pos.x;
        dst[2] = d.pos.y;
        dst[3] = d.pos.z;
        dst[4] = d.heading;
        dst[5] = d.pitch;
        dst[6] = d.roll;
        dst[7] = d.spin;
        dst[8] = d.vel.x;
        dst[9] = d.vel.y;
        dst[10] = clampf(d.life / std::max(0.01f, d.max_life), 0.0f, 1.0f);
        dst[11] = d.in_water ? 1.0f : 0.0f;
        ++idx;
    }
}

} // namespace rage
