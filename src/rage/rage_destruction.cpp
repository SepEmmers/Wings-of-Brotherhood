#include "rage_destruction.hpp"
#include "rage_euphoria.hpp"
#include "rage_vehicles.hpp"

namespace rage {

DestructionSystem::DestructionSystem() {
    splinters_.resize(kMaxSplinters);
    fires_.resize(kMaxFireZones);
}

void DestructionSystem::clear() {
    props_.clear();
    for (auto& s : splinters_) {
        s.active = false;
    }
    for (auto& f : fires_) {
        f.active = false;
    }
    splinter_cursor_ = 0;
    fire_cursor_ = 0;
}

void DestructionSystem::spawn_fire(float x, float y, float radius, float life) {
    FireZone& f = fires_[fire_cursor_];
    fire_cursor_ = (fire_cursor_ + 1) % kMaxFireZones;
    f.active = true;
    f.pos = {x, y};
    f.radius = clampf(radius, 22.0f, 96.0f);
    f.max_life = std::max(0.5f, life);
    f.life = f.max_life;
    f.intensity = 1.0f;
}

float DestructionSystem::rand_f(float lo, float hi) {
    rng_state_ ^= rng_state_ << 13;
    rng_state_ ^= rng_state_ >> 17;
    rng_state_ ^= rng_state_ << 5;
    const float u = static_cast<float>(rng_state_ & 0x00FFFFFFu) / static_cast<float>(0x01000000u);
    return lo + (hi - lo) * u;
}

int32_t DestructionSystem::spawn_destructible(int32_t id, int32_t mat_kind, float x, float y, float yield_impulse, bool explosive) {
    for (auto& p : props_) {
        if (p.id == id) {
            p.mat_kind = static_cast<MaterialKind>(mat_kind);
            p.pos = {x, y};
            p.vel = {0.0f, 0.0f};
            p.z = 0.0f;
            p.yield_impulse = std::max(25.0f, yield_impulse);
            p.explosive = explosive;
            p.intact = true;
            p.burning_t = 0.0f;
            p.fuse_t = -1.0f;
            p.hp = 100.0f;
            return id;
        }
    }
    DestructibleProp p;
    p.id = id;
    p.mat_kind = static_cast<MaterialKind>(mat_kind);
    p.pos = {x, y};
    p.yield_impulse = std::max(25.0f, yield_impulse);
    p.explosive = explosive;
    props_.push_back(p);
    return id;
}

void DestructionSystem::emit_splinters(const Vec2& origin, int count, int32_t mat_kind, const Vec2& bias_vel, float burst_speed) {
    const float bspd = bias_vel.len();
    const float base_ang = (bspd > 25.0f) ? std::atan2(bias_vel.y, bias_vel.x) : 0.0f;
    for (int i = 0; i < count; ++i) {
        DebrisSplinter& s = splinters_[splinter_cursor_];
        splinter_cursor_ = (splinter_cursor_ + 1) % kMaxSplinters;
        const float ang = (bspd > 25.0f) ? (base_ang + rand_f(-1.25f, 1.25f)) : rand_f(0.0f, 2.0f * kPi);
        const float spd = rand_f(0.45f, 1.15f) * burst_speed;
        const float bscale = (bspd > 25.0f) ? rand_f(0.45f, 0.90f) : 0.55f;
        s.active = true;
        s.pos = {origin.x + rand_f(-12.0f, 12.0f), origin.y + rand_f(-10.0f, 10.0f), rand_f(4.0f, 16.0f)};
        s.vel = {std::cos(ang) * spd + bias_vel.x * bscale, std::sin(ang) * spd + bias_vel.y * bscale, rand_f(65.0f, 185.0f)};
        s.rot = rand_f(0.0f, 2.0f * kPi);
        s.vrot = rand_f(-12.0f, 12.0f);
        s.scale = rand_f(0.75f, 1.35f);
        s.max_life = rand_f(2.4f, 4.2f);
        s.life = s.max_life;
        s.mat_kind = mat_kind;
        s.in_water = false;
    }
}

void DestructionSystem::fracture_prop(DestructibleProp& p, const Vec2& hit_vel, EuphoriaSystem& euphoria, VehicleSystem& vehicles) {
    if (!p.intact) return;
    p.intact = false;
    p.hp = 0.0f;
    const int scount = (p.mat_kind == MAT_WICKER_STALL) ? 16 : (p.mat_kind == MAT_WOOD_FENCE ? 10 : 8);
    emit_splinters(p.pos, scount, static_cast<int32_t>(p.mat_kind), hit_vel, p.explosive ? 220.0f : 135.0f);
    if (p.mat_kind == MAT_WICKER_STALL) {
        vehicles.spawn_detached_part(DPART_CANOPY, {p.pos.x, p.pos.y, 26.0f}, {hit_vel.x * 0.45f, hit_vel.y * 0.45f, 125.0f}, 0.0f, 5.5f);
    }
    if (p.explosive) {
        trigger_shockwave(p.pos.x, p.pos.y, 132.0f, 290.0f, true, euphoria, vehicles);
    }
}

bool DestructionSystem::check_vehicle_ram(const Vec2& veh_pos, float veh_r, const Vec2& veh_vel, float veh_mass) {
    const float impact = veh_vel.len() * std::sqrt(std::max(1.0f, veh_mass));
    bool hit_any = false;
    for (auto& p : props_) {
        if (!p.intact) continue;
        const float prop_r = (p.mat_kind == MAT_WICKER_STALL) ? 24.0f : 15.0f;
        if ((p.pos - veh_pos).len() <= veh_r + prop_r) {
            if (impact >= p.yield_impulse) {
                hit_any = true;
                p.hp = 0.0f;
                p.vel = veh_vel;
                if (p.explosive) {
                    p.fuse_t = 0.01f;  // Detonate on next step
                } else {
                    p.intact = false;
                    const int scount = (p.mat_kind == MAT_WICKER_STALL) ? 16 : 10;
                    emit_splinters(p.pos, scount, static_cast<int32_t>(p.mat_kind), veh_vel, 145.0f);
                }
            } else if (impact >= p.yield_impulse * 0.35f) {
                hit_any = true;
                p.hp -= impact * 0.65f;
                p.vel = veh_vel;
                emit_splinters(p.pos, 4, static_cast<int32_t>(p.mat_kind), veh_vel, 85.0f);
                if (p.hp <= 0.0f) {
                    if (p.explosive) {
                        p.fuse_t = 0.01f;
                    } else {
                        p.intact = false;
                        const int scount = (p.mat_kind == MAT_WICKER_STALL) ? 16 : 10;
                        emit_splinters(p.pos, scount, static_cast<int32_t>(p.mat_kind), veh_vel, 145.0f);
                    }
                }
            }
        }
    }
    return hit_any;
}

int32_t DestructionSystem::trigger_shockwave(float x, float y, float radius, float impulse, bool ignite, EuphoriaSystem& euphoria, VehicleSystem& vehicles) {
    const Vec2 center(x, y);
    int32_t affected = 0;

    for (auto& a : euphoria.actors()) {
        if (a.state == STATE_IN_WATER) continue;
        const Vec2 diff = a.nodes[0].pos.xy() - center;
        const float d = diff.len();
        if (d > radius) continue;
        const float falloff = clampf(1.0f - (d / std::max(1.0f, radius)) * 0.72f, 0.25f, 1.0f);
        const Vec2 dir = diff.normalized({1.0f, 0.0f});
        if (d < radius * 0.55f) {
            a.hp = std::max(0, a.hp - 1);
        }
        euphoria.apply_impulse(a.id, dir.x * impulse * falloff, dir.y * impulse * falloff, impulse * 0.45f * falloff);
        ++affected;
    }

    vehicles.apply_blast_impulse(center, radius * 1.45f, impulse * 1.65f, *this);

    std::vector<size_t> to_fracture;
    for (size_t i = 0; i < props_.size(); ++i) {
        auto& p = props_[i];
        if (!p.intact) continue;
        const float d = (p.pos - center).len();
        if (d <= radius) {
            const float falloff = clampf(1.0f - d / std::max(1.0f, radius), 0.2f, 1.0f);
            if (p.explosive && d > 4.0f) {
                if (p.fuse_t < 0.0f) p.fuse_t = 0.18f;
            } else if (impulse * falloff >= p.yield_impulse * 0.55f || d < radius * 0.65f) {
                to_fracture.push_back(i);
            } else if (impulse * falloff >= p.yield_impulse * 0.22f) {
                const Vec2 dir = (p.pos - center).normalized({0.0f, -1.0f});
                p.hp -= impulse * falloff * 0.65f;
                emit_splinters(p.pos, 4, static_cast<int32_t>(p.mat_kind), dir * (impulse * 0.45f), 85.0f);
                if (p.hp <= 0.0f) {
                    to_fracture.push_back(i);
                } else if (ignite) {
                    p.burning_t = std::max(p.burning_t, 4.0f);
                }
            } else if (ignite) {
                p.burning_t = std::max(p.burning_t, 4.0f);
            }
            ++affected;
        }
    }
    for (size_t idx : to_fracture) {
        auto& p = props_[idx];
        const Vec2 dir = (p.pos - center).normalized({0.0f, -1.0f});
        p.explosive = false;  // Prevent recursive double blast if non-keg
        fracture_prop(p, dir * (impulse * 0.6f), euphoria, vehicles);
    }

    // Add scorch/ember splinters + live FireZone at blast core when ignited
    emit_splinters(center, 12, MAT_POWDER_KEG, {0.0f, 0.0f}, 210.0f);
    if (ignite) {
        spawn_fire(center.x, center.y, clampf(radius * 0.44f, 34.0f, 72.0f), 7.5f);
    }
    return affected;
}

int32_t DestructionSystem::apply_directional_gust(float ox, float oy, float dx, float dy, float range, float cone_cos, float impulse, EuphoriaSystem& euphoria, VehicleSystem& vehicles) {
    const Vec2 origin(ox, oy);
    const Vec2 fwd = Vec2(dx, dy).normalized({1.0f, 0.0f});
    const float max_r = std::max(24.0f, range);
    int32_t affected = 0;

    for (auto& a : euphoria.actors()) {
        if (a.state == STATE_IN_WATER || a.carried) continue;
        const Vec2 diff = a.nodes[0].pos.xy() - origin;
        const float d = diff.len();
        if (d > max_r) continue;
        const Vec2 dir_to_a = (d > 1.0f) ? (diff * (1.0f / d)) : fwd;
        if (d >= 24.0f && dir_to_a.dot(fwd) < cone_cos) continue;
        const float falloff = clampf(1.0f - (d / max_r) * 0.58f, 0.35f, 1.0f);
        const Vec2 push_dir = (fwd * 0.78f + dir_to_a * 0.22f).normalized(fwd);
        euphoria.apply_impulse(a.id, push_dir.x * impulse * falloff, push_dir.y * impulse * falloff, impulse * 0.42f * falloff);
        ++affected;
    }

    for (auto& v : vehicles.vehicles_mut()) {
        if (v.airlifted) continue;
        const Vec2 diff = v.pos - origin;
        const float d = diff.len();
        if (d > max_r + 18.0f) continue;
        const Vec2 dir_to_v = (d > 1.0f) ? (diff * (1.0f / d)) : fwd;
        if (d >= 28.0f && dir_to_v.dot(fwd) < cone_cos) continue;
        const float falloff = clampf(1.0f - (d / (max_r + 18.0f)) * 0.55f, 0.35f, 1.0f);
        const Vec2 push = fwd * (impulse * 0.95f * falloff / std::max(1.0f, v.mass * 0.55f));
        v.vel += push;
        v.horse_vel += push * 1.45f;
        v.blast_vel += push * 2.4f;
        v.ang_vel += (fwd.x * 0.45f - fwd.y * 0.35f) * falloff;
        if (v.kind == VEH_RIDING_HORSE || v.kind == VEH_HORSE_CART || v.kind == VEH_CARGO_WAGON) {
            v.panic_t = std::max(v.panic_t, 2.2f);
            v.gait_level = std::max<int32_t>(v.gait_level, 3);
            v.horse_heading = std::atan2(fwd.y, fwd.x);
            v.rear_t = std::max(v.rear_t, 0.35f);
        }
        ++affected;
    }

    std::vector<size_t> to_fracture;
    for (size_t i = 0; i < props_.size(); ++i) {
        auto& p = props_[i];
        if (!p.intact) continue;
        const Vec2 diff = p.pos - origin;
        const float d = diff.len();
        if (d > max_r) continue;
        const Vec2 dir_to_p = (d > 1.0f) ? (diff * (1.0f / d)) : fwd;
        if (d >= 24.0f && dir_to_p.dot(fwd) < cone_cos) continue;
        const float falloff = clampf(1.0f - (d / max_r) * 0.55f, 0.30f, 1.0f);
        if (impulse * falloff >= p.yield_impulse * 0.45f) {
            to_fracture.push_back(i);
        } else {
            p.hp -= impulse * falloff * 0.50f;
            emit_splinters(p.pos, 5, static_cast<int32_t>(p.mat_kind), fwd * (impulse * 0.65f), 115.0f);
            if (p.hp <= 0.0f) {
                to_fracture.push_back(i);
            }
        }
        ++affected;
    }
    for (size_t idx : to_fracture) {
        auto& p = props_[idx];
        p.explosive = false;
        fracture_prop(p, fwd * (impulse * 0.85f), euphoria, vehicles);
    }

    if (affected > 0) {
        emit_splinters(origin + fwd * 36.0f, 6, MAT_WICKER_STALL, fwd * (impulse * 0.75f), 130.0f);
    }
    return affected;
}

void DestructionSystem::step(float dt, const WorldCollisionEnv& env, float rain_intensity, EuphoriaSystem& euphoria, VehicleSystem& vehicles) {
    const float h = clampf(dt, 0.001f, 0.033f);
    const float burn_decay = 1.0f + rain_intensity * 2.5f;
    const float fire_decay = 1.0f + rain_intensity * 3.2f;

    // Step live C++ FirePool surface thermodynamics
    for (auto& f : fires_) {
        if (!f.active) continue;
        if (env.is_in_water(f.pos.x, f.pos.y)) {
            f.active = false;
            continue;
        }
        f.life -= h * fire_decay;
        if (f.life <= 0.0f) {
            f.active = false;
            continue;
        }
        f.intensity = clampf(f.life / std::max(0.1f, f.max_life), 0.0f, 1.0f);

        for (auto& p : props_) {
            if (!p.intact) continue;
            if ((p.pos - f.pos).len() <= f.radius + 14.0f) {
                p.burning_t = std::max(p.burning_t, 2.5f);
            }
        }
        for (auto& a : euphoria.actors()) {
            if (a.state == STATE_GROUNDED_WALK || a.state == STATE_STUMBLE_BALANCE) {
                const Vec2 diff = a.nodes[0].pos.xy() - f.pos;
                const float d = diff.len();
                if (d < f.radius + 8.0f) {
                    const Vec2 push = diff.normalized({1.0f, 0.0f});
                    euphoria.apply_impulse(a.id, push.x * 75.0f * h, push.y * 75.0f * h, 18.0f * h);
                }
            }
        }
        for (auto& v : vehicles.vehicles_mut()) {
            if (v.kind == VEH_CANAL_BARGE || v.driver_id != -1 || v.hitched_to_post) continue;
            const Vec2 diff = v.pos - f.pos;
            if (diff.len() <= f.radius + 26.0f && v.panic_t <= 0.0f) {
                v.panic_t = 2.0f;
                v.rear_t = std::max(v.rear_t, 0.45f);
                v.heading = std::atan2(diff.y, diff.x);
                v.horse_heading = v.heading;
                v.gait_level = 3;
            }
        }
    }

    std::vector<size_t> fuse_detonate;
    for (size_t i = 0; i < props_.size(); ++i) {
        auto& p = props_[i];
        if (!p.intact) continue;
        if (p.burning_t > 0.0f) {
            p.burning_t = std::max(0.0f, p.burning_t - h * burn_decay);
            if (p.explosive && p.fuse_t < 0.0f) {
                p.fuse_t = 0.55f;
            }
        }
        if (p.fuse_t >= 0.0f) {
            p.fuse_t -= h;
            if (p.fuse_t <= 0.0f) {
                p.fuse_t = -1.0f;
                fuse_detonate.push_back(i);
            }
        }
    }
    for (size_t idx : fuse_detonate) {
        auto& p = props_[idx];
        if (p.intact) {
            fracture_prop(p, p.vel, euphoria, vehicles);
        }
    }

    for (auto& s : splinters_) {
        if (!s.active) continue;
        s.life -= h;
        if (s.life <= 0.0f) {
            s.active = false;
            continue;
        }
        s.in_water = env.is_in_water(s.pos.x, s.pos.y);
        if (s.in_water && s.pos.z <= 1.5f) {
            // Float and bob gently in canal water!
            s.vel.x *= std::pow(0.25f, h);
            s.vel.y *= std::pow(0.25f, h);
            s.vel.z = 0.0f;
            s.pos.z = 0.5f + std::sin(s.life * 4.0f) * 0.4f;
            s.vrot *= std::pow(0.35f, h);
        } else {
            s.vel.z -= 430.0f * h;
            s.pos += s.vel * h;
            if (!s.in_water && s.pos.z <= 1.0f) {
                s.pos.z = 1.0f;
                s.vel.x *= 0.72f;
                s.vel.y *= 0.72f;
                s.vel.z = std::abs(s.vel.z) > 28.0f ? -s.vel.z * 0.36f : 0.0f;
                s.vrot *= 0.65f;
            }
        }
        s.rot += s.vrot * h;
    }
}

void DestructionSystem::pack_props_snapshot(std::vector<float>& out) const {
    out.resize(props_.size() * kPropSnapshotStride);
    for (size_t i = 0; i < props_.size(); ++i) {
        const auto& p = props_[i];
        float* dst = out.data() + i * kPropSnapshotStride;
        dst[0] = static_cast<float>(p.id);
        dst[1] = static_cast<float>(static_cast<int32_t>(p.mat_kind));
        dst[2] = p.pos.x;
        dst[3] = p.pos.y;
        dst[4] = p.z;
        dst[5] = p.intact ? 1.0f : 0.0f;
        dst[6] = p.burning_t;
        dst[7] = p.hp;
    }
}

void DestructionSystem::pack_splinters_snapshot(std::vector<float>& out) const {
    int32_t count = 0;
    for (const auto& s : splinters_) {
        if (s.active) ++count;
    }
    out.resize(static_cast<size_t>(count) * kSplinterSnapshotStride);
    size_t idx = 0;
    for (const auto& s : splinters_) {
        if (!s.active) continue;
        float* dst = out.data() + idx * kSplinterSnapshotStride;
        dst[0] = s.pos.x;
        dst[1] = s.pos.y;
        dst[2] = s.pos.z;
        dst[3] = s.rot;
        dst[4] = s.scale;
        dst[5] = clampf(s.life / std::max(0.01f, s.max_life), 0.0f, 1.0f);
        dst[6] = static_cast<float>(s.mat_kind);
        dst[7] = s.in_water ? 1.0f : 0.0f;
        ++idx;
    }
}

int32_t DestructionSystem::active_splinter_count() const {
    int32_t count = 0;
    for (const auto& s : splinters_) {
        if (s.active) ++count;
    }
    return count;
}

void DestructionSystem::pack_fires_snapshot(std::vector<float>& out) const {
    int32_t count = 0;
    for (const auto& f : fires_) {
        if (f.active) ++count;
    }
    out.resize(static_cast<size_t>(count) * kFireSnapshotStride);
    size_t idx = 0;
    for (const auto& f : fires_) {
        if (!f.active) continue;
        float* dst = out.data() + idx * kFireSnapshotStride;
        dst[0] = f.pos.x;
        dst[1] = f.pos.y;
        dst[2] = f.radius;
        dst[3] = f.intensity;
        dst[4] = clampf(f.life / std::max(0.01f, f.max_life), 0.0f, 1.0f);
        ++idx;
    }
}

int32_t DestructionSystem::active_fire_count() const {
    int32_t count = 0;
    for (const auto& f : fires_) {
        if (f.active) ++count;
    }
    return count;
}

} // namespace rage
