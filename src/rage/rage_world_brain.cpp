#include "rage_world_brain.hpp"
#include "rage_euphoria.hpp"
#include "rage_vehicles.hpp"

namespace rage {

WorldBrain::WorldBrain() {
    reset();
}

void WorldBrain::reset() {
    world_hour_ = 14.0f;
    weather_ = WEATHER_CLEAR;
    rain_intensity_ = 0.0f;
    wetness_ = 0.0f;
    pending_transfers_.clear();
    acoustic_events_.clear();
    social_states_.clear();
    enc_region_id_.clear();
    enc_biome_mask_ = 0u;
    active_enc_ = {};
    next_enc_uid_ = 1;
    enc_global_cd_ = 16.0f;
    enc_kind_cd_.fill(0.0f);
    player_travel_dist_ = 0.0f;
    has_last_player_pos_ = false;
    rng_state_ = 0x5A17C391u;

    region_origins_ = {
        {"rage_proving_grounds", {-2200.0f, 900.0f}},
        {"bruges_city", {0.0f, 0.0f}},
        {"bruges", {720.0f, 2520.0f}},
        {"house", {2040.0f, 2900.0f}},
        {"outskirts", {2880.0f, 744.0f}},
        {"sanctuary", {5280.0f, 744.0f}},
        {"wilds", {7920.0f, 0.0f}},
        {"ghent_city", {5040.0f, 2880.0f}},
        {"hearth", {7900.0f, 2255.0f}},
        {"brabant_fens", {11520.0f, 3750.0f}},
        {"louvain", {14400.0f, 3420.0f}},
        {"louvain_catacombs", {15780.0f, 3060.0f}},
        {"old_heverlee", {14350.0f, 5880.0f}},
        {"old_heverlee_shrine", {15440.0f, 6820.0f}},
        {"meuse_crossroads", {17270.0f, 6212.0f}}
    };
}

void WorldBrain::clear_region_dynamic_state() {
    acoustic_events_.clear();
    social_states_.clear();
    active_enc_ = {};
    player_travel_dist_ = 0.0f;
    has_last_player_pos_ = false;
    enc_global_cd_ = 14.0f;
}

uint32_t WorldBrain::next_rand() {
    uint32_t x = rng_state_;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    rng_state_ = (x != 0u) ? x : 0x6D2B79F5u;
    return rng_state_;
}

uint32_t WorldBrain::default_biome_for_region(const std::string& region_id) {
    if (region_id == "bruges_city" || region_id == "ghent_city" || region_id == "louvain") {
        return BIOME_CITY | BIOME_CANAL;
    }
    if (region_id == "meuse_crossroads" || region_id == "outskirts") {
        return BIOME_ROAD | BIOME_CITY;
    }
    if (region_id == "bruges") {
        return BIOME_CITY | BIOME_CANAL;
    }
    if (region_id == "brabant_fens" || region_id == "wilds" || region_id == "old_heverlee") {
        return BIOME_WILDS | BIOME_ROAD;
    }
    if (region_id == "rage_proving_grounds") {
        return BIOME_PROVING;
    }
    return 0u;
}

void WorldBrain::set_weather_and_time(int32_t weather_kind, float hour) {
    weather_ = static_cast<WeatherKind>(clampf(static_cast<float>(weather_kind), 0.0f, 3.0f));
    if (hour >= 0.0f) {
        world_hour_ = std::fmod(hour, 24.0f);
        if (world_hour_ < 0.0f) world_hour_ += 24.0f;
    }
    switch (weather_) {
        case WEATHER_CLEAR:
            rain_intensity_ = 0.0f;
            break;
        case WEATHER_SEA_FOG:
            rain_intensity_ = 0.05f;
            break;
        case WEATHER_RAIN:
            rain_intensity_ = 0.72f;
            wetness_ = std::max(wetness_, 0.65f);
            break;
        case WEATHER_STORM:
            rain_intensity_ = 1.0f;
            wetness_ = std::max(wetness_, 0.90f);
            break;
    }
}

int32_t WorldBrain::get_schedule_slot() const {
    if (world_hour_ < 6.0f || world_hour_ >= 22.5f) return 0;  // Sleep / Night watch
    if (world_hour_ < 12.0f) return 1;  // Morning market
    if (world_hour_ < 18.0f) return 2;  // Afternoon cargo & haul
    return 3;  // Evening tavern rest
}

int32_t WorldBrain::get_micro_schedule_slot() const {
    if (world_hour_ >= 5.0f && world_hour_ < 7.0f) return 0;   // early_dawn
    if (world_hour_ >= 7.0f && world_hour_ < 10.5f) return 1;  // morning_market
    if (world_hour_ >= 10.5f && world_hour_ < 14.0f) return 2; // midday_peak
    if (world_hour_ >= 14.0f && world_hour_ < 17.5f) return 3; // afternoon_haul
    if (world_hour_ >= 17.5f && world_hour_ < 20.5f) return 4; // dusk_tavern
    return 5;                                                  // curfew_night
}

void WorldBrain::emit_acoustic_event(int32_t kind, float x, float y, float radius, float intensity, VehicleSystem* vehicles) {
    AcousticEvent ev;
    ev.kind = kind;
    ev.x = x;
    ev.y = y;
    ev.radius = std::max(24.0f, radius);
    ev.intensity = clampf(intensity, 0.1f, 3.0f);
    ev.ttl = (kind == ACOUSTIC_BLAST || kind == ACOUSTIC_DRAGON_ROAR) ? 2.6f : 1.6f;

    if (acoustic_events_.size() >= kMaxAcousticEvents) {
        acoustic_events_.erase(acoustic_events_.begin());
    }
    acoustic_events_.push_back(ev);

    // Immediately spook nearby horses on loud crashes, blasts, brawls, or dragon roars!
    if (vehicles && kind != ACOUSTIC_WHISTLE && kind != ACOUSTIC_BELL_TOLL) {
        const float spook_r = ev.radius * 0.85f;
        const float spook_r2 = spook_r * spook_r;
        const Vec2 origin(x, y);
        for (auto& v : vehicles->vehicles_mut()) {
            if (v.kind == VEH_CANAL_BARGE || v.hitched_to_post) continue;
            const Vec2 hp = (v.kind == VEH_RIDING_HORSE) ? v.pos : v.horse_pos;
            const float d2 = (hp - origin).len_sq();
            if (d2 <= spook_r2) {
                const float falloff = 1.0f - std::sqrt(d2) / std::max(1.0f, spook_r);
                const float panic_add = ((kind == ACOUSTIC_BLAST || kind == ACOUSTIC_DRAGON_ROAR) ? 2.8f : 1.5f) * ev.intensity * (0.4f + 0.6f * falloff);
                v.panic_t = std::max(v.panic_t, clampf(panic_add, 0.5f, 4.5f));
            }
        }
    }
}

void WorldBrain::register_social_actor(int32_t actor_id, int32_t faction, float base_mood) {
    auto it = social_states_.find(actor_id);
    if (it != social_states_.end()) {
        it->second.faction = faction;
        return;
    }
    NpcSocialState st;
    st.actor_id = actor_id;
    st.faction = faction;
    st.routine_phase = get_micro_schedule_slot();
    st.mood = clampf(base_mood, -1.0f, 1.0f);
    st.fear = 0.0f;
    st.familiarity = 0.0f;
    st.follow_timer = 0.0f;
    st.gossip_cd = 0.0f;
    st.mem_flags = 0u;
    st.follow_alert = false;
    social_states_[actor_id] = st;
}

void WorldBrain::record_social_action(int32_t actor_id, int32_t action_kind, float delta_mood, uint32_t mem_bit) {
    auto it = social_states_.find(actor_id);
    if (it == social_states_.end()) {
        register_social_actor(actor_id, 0, 0.0f);
        it = social_states_.find(actor_id);
    }
    auto& s = it->second;
    s.mood = clampf(s.mood + delta_mood, -1.0f, 1.0f);
    s.mem_flags |= mem_bit;
    s.familiarity = clampf(s.familiarity + 0.16f, 0.0f, 1.0f);

    switch (action_kind) {
        case SOCIAL_GREET:
            s.mem_flags |= MEM_GREETED;
            s.fear = std::max(0.0f, s.fear - 0.18f);
            s.follow_timer = 0.0f;
            s.follow_alert = false;
            break;
        case SOCIAL_ANTAGONIZE:
            s.mem_flags |= MEM_ANTAGONIZED;
            if (s.faction == 0) {
                s.fear = clampf(s.fear + 0.22f, 0.0f, 1.0f);
            }
            break;
        case SOCIAL_DEFUSE:
            s.fear = std::max(0.0f, s.fear - 0.35f);
            s.follow_timer = 0.0f;
            s.follow_alert = false;
            if (s.mood < -0.15f) {
                s.mood = clampf(s.mood + 0.35f, -0.25f, 0.35f);
            }
            break;
        case SOCIAL_HELP:
            s.mem_flags |= MEM_HELPED;
            s.fear = 0.0f;
            s.mood = clampf(std::max(s.mood, 0.45f), -1.0f, 1.0f);
            break;
        case SOCIAL_CRIME_WITNESS:
            s.mem_flags |= MEM_SAW_CRIME;
            s.fear = clampf(s.fear + 0.45f, 0.0f, 1.0f);
            break;
        default:
            break;
    }
}

int32_t WorldBrain::propagate_gossip(int32_t from_actor_id, float radius, const EuphoriaSystem& euphoria) {
    auto it = social_states_.find(from_actor_id);
    if (it == social_states_.end()) return 0;
    const RageActor* src_actor = euphoria.find_actor(from_actor_id);
    if (!src_actor) return 0;

    const auto& src = it->second;
    const uint32_t share_mask = src.mem_flags & (MEM_HELPED | MEM_WRONGED | MEM_SAW_DRAGON | MEM_SAW_CRIME);
    const float r2 = std::max(16.0f, radius) * std::max(16.0f, radius);
    const Vec2 origin = src_actor->grounded_pos;
    int32_t reached = 0;

    for (const auto& a : euphoria.actors()) {
        if (a.id == from_actor_id || a.hp <= 0 || a.state != STATE_GROUNDED_WALK) continue;
        if ((a.grounded_pos - origin).len_sq() > r2) continue;

        auto dst_it = social_states_.find(a.id);
        if (dst_it == social_states_.end()) {
            register_social_actor(a.id, a.faction, 0.0f);
            dst_it = social_states_.find(a.id);
        }
        auto& dst = dst_it->second;
        dst.mem_flags |= share_mask;
        dst.mood = clampf(dst.mood + src.mood * 0.35f, -1.0f, 1.0f);
        dst.familiarity = clampf(dst.familiarity + 0.08f, 0.0f, 1.0f);
        dst.gossip_cd = std::max(dst.gossip_cd, 6.0f);
        ++reached;
    }
    return reached;
}

void WorldBrain::pack_social_snapshot(std::vector<float>& out) const {
    out.resize(social_states_.size() * kSocialSnapshotStride);
    size_t idx = 0;
    for (const auto& kv : social_states_) {
        const auto& s = kv.second;
        float* dst = out.data() + idx * kSocialSnapshotStride;
        dst[0] = static_cast<float>(s.actor_id);
        dst[1] = s.mood;
        dst[2] = s.fear;
        dst[3] = s.familiarity;
        dst[4] = static_cast<float>(s.mem_flags);
        dst[5] = s.follow_alert ? 1.0f : 0.0f;
        dst[6] = static_cast<float>(s.routine_phase);
        dst[7] = s.gossip_cd;
        ++idx;
    }
}

void WorldBrain::set_encounter_region(const std::string& region_id, uint32_t biome_mask) {
    enc_region_id_ = region_id;
    enc_biome_mask_ = (biome_mask != 0u) ? biome_mask : default_biome_for_region(region_id);
}

int32_t WorldBrain::force_trigger_encounter(int32_t kind, float x, float y) {
    const int32_t k = static_cast<int32_t>(clampf(static_cast<float>(kind), 0.0f, static_cast<float>(ENC_KIND_COUNT - 1)));
    active_enc_.uid = next_enc_uid_++;
    active_enc_.kind = k;
    active_enc_.state = ENC_ACTIVE;
    active_enc_.x = x;
    active_enc_.y = y;
    active_enc_.timer = 0.0f;
    active_enc_.max_timer = 75.0f;
    player_travel_dist_ = 0.0f;
    return active_enc_.uid;
}

bool WorldBrain::resolve_encounter(int32_t uid, int32_t outcome_state) {
    if (active_enc_.uid != uid || active_enc_.state != ENC_ACTIVE) {
        return false;
    }
    const int32_t clamped = (outcome_state >= ENC_RESOLVED_GOOD && outcome_state <= ENC_EXPIRED) ? outcome_state : ENC_RESOLVED_GOOD;
    active_enc_.state = clamped;
    if (active_enc_.kind >= 0 && active_enc_.kind < ENC_KIND_COUNT) {
        enc_kind_cd_[static_cast<size_t>(active_enc_.kind)] = 105.0f;
    }
    enc_global_cd_ = 28.0f;
    player_travel_dist_ = 0.0f;
    return true;
}

void WorldBrain::pack_active_encounter_snapshot(std::vector<float>& out) const {
    if (active_enc_.uid <= 0 || active_enc_.state == ENC_NONE) {
        out.clear();
        return;
    }
    out.resize(kEncounterSnapshotStride);
    out[0] = static_cast<float>(active_enc_.uid);
    out[1] = static_cast<float>(active_enc_.kind);
    out[2] = static_cast<float>(active_enc_.state);
    out[3] = active_enc_.x;
    out[4] = active_enc_.y;
    out[5] = active_enc_.timer;
    out[6] = active_enc_.max_timer;
}

bool WorldBrain::is_encounter_eligible(int32_t kind) const {
    if (kind < 0 || kind >= ENC_KIND_COUNT) return false;
    if (enc_kind_cd_[static_cast<size_t>(kind)] > 0.0f) return false;
    const bool is_night = (world_hour_ < 5.5f || world_hour_ >= 20.0f);
    const bool is_dusk = (world_hour_ >= 17.5f && world_hour_ < 20.5f);
    const bool is_rain = (weather_ == WEATHER_RAIN || weather_ == WEATHER_STORM);
    const bool is_fog = (weather_ == WEATHER_SEA_FOG);

    switch (kind) {
        case ENC_BROKEN_WHEEL_CART:
            return ((enc_biome_mask_ & (BIOME_CITY | BIOME_ROAD)) != 0u) && !is_night;
        case ENC_PICKPOCKET_CHASE:
            return ((enc_biome_mask_ & BIOME_CITY) != 0u) && !is_night;
        case ENC_TAVERN_SCUFFLE:
            return ((enc_biome_mask_ & BIOME_CITY) != 0u) && (is_dusk || is_night);
        case ENC_RUNAWAY_STEED:
            return ((enc_biome_mask_ & (BIOME_CITY | BIOME_ROAD | BIOME_WILDS)) != 0u);
        case ENC_ROADSIDE_AMBUSHER:
            return ((enc_biome_mask_ & (BIOME_ROAD | BIOME_WILDS)) != 0u) && (is_dusk || is_night || is_fog);
        case ENC_TOWN_CRIER_CROWD:
            return ((enc_biome_mask_ & BIOME_CITY) != 0u) && !is_night && !is_rain && (world_hour_ >= 7.0f && world_hour_ < 16.5f);
        case ENC_STRANDED_PILGRIM_STORM:
            return ((enc_biome_mask_ & (BIOME_ROAD | BIOME_WILDS | BIOME_CANAL)) != 0u) && (is_rain || is_night);
        default:
            return false;
    }
}

bool WorldBrain::find_encounter_spawn(
    float player_x, float player_y,
    float player_vx, float player_vy,
    const WorldCollisionEnv& env,
    Vec2& out_pt
) const {
    const Vec2 ppos(player_x, player_y);
    Vec2 fwd(player_vx, player_vy);
    const float base_ang = (fwd.len_sq() > 25.0f) ? std::atan2(fwd.y, fwd.x) : 0.0f;

    static constexpr float kAngleOffsets[8] = {
        0.0f, 0.35f, -0.35f, 0.78f, -0.78f, 1.57f, -1.57f, kPi
    };
    static constexpr float kDists[3] = {320.0f, 390.0f, 255.0f};

    for (float dist : kDists) {
        for (float a_off : kAngleOffsets) {
            const float ang = base_ang + a_off;
            const float cx = ppos.x + std::cos(ang) * dist;
            const float cy = ppos.y + std::sin(ang) * dist;
            if (!env.open_world_mode) {
                if (cx < 96.0f || cy < 96.0f || cx > env.bounds_w - 96.0f || cy > env.bounds_h - 96.0f) {
                    continue;
                }
            }
            if (!env.is_in_water(cx, cy) && !env.is_blocked_circle(cx, cy, 32.0f)) {
                out_pt = {cx, cy};
                return true;
            }
        }
    }
    return false;
}

void WorldBrain::step(
    float dt,
    float player_x, float player_y,
    float player_vx, float player_vy,
    const WorldCollisionEnv& env,
    EuphoriaSystem& euphoria,
    VehicleSystem& vehicles
) {
    const float h = clampf(dt, 0.0f, 0.05f);
    // Subtle living clock progression (1 game hour per ~120 real seconds)
    world_hour_ = std::fmod(world_hour_ + h * (1.0f / 120.0f), 24.0f);
    const float target_wet = (weather_ == WEATHER_RAIN) ? 0.85f : (weather_ == WEATHER_STORM ? 1.0f : (weather_ == WEATHER_SEA_FOG ? 0.25f : 0.0f));
    const float rate = (target_wet > wetness_) ? 0.35f : 0.08f;
    wetness_ = lerpf(wetness_, target_wet, clampf(h * rate, 0.0f, 1.0f));

    const Vec2 ppos(player_x, player_y);
    const Vec2 pvel(player_vx, player_vy);
    const bool player_moving = pvel.len_sq() > 64.0f;
    if (has_last_player_pos_) {
        const float step_d = (ppos - last_player_pos_).len();
        if (step_d < 320.0f) {  // ignore teleports/region jumps
            player_travel_dist_ += step_d;
        }
    }
    last_player_pos_ = ppos;
    has_last_player_pos_ = true;

    // 1. Decay acoustic events & propagate fear/mood ripples to nearby NPCs
    for (size_t i = 0; i < acoustic_events_.size(); ) {
        acoustic_events_[i].ttl -= h;
        if (acoustic_events_[i].ttl <= 0.0f) {
            acoustic_events_.erase(acoustic_events_.begin() + static_cast<ptrdiff_t>(i));
        } else {
            ++i;
        }
    }

    const int32_t micro_slot = get_micro_schedule_slot();
    for (const auto& a : euphoria.actors()) {
        auto it = social_states_.find(a.id);
        if (it == social_states_.end()) continue;
        auto& s = it->second;
        s.routine_phase = micro_slot;
        s.gossip_cd = std::max(0.0f, s.gossip_cd - h);

        // Acoustic impact on fear & mood
        bool heard_loud = false;
        for (const auto& ev : acoustic_events_) {
            if (ev.kind == ACOUSTIC_WHISTLE || ev.kind == ACOUSTIC_BELL_TOLL) continue;
            const float d = (a.grounded_pos - Vec2(ev.x, ev.y)).len();
            if (d <= ev.radius) {
                heard_loud = true;
                const float falloff = 1.0f - (d / std::max(1.0f, ev.radius));
                const float f_rate = (ev.kind == ACOUSTIC_BLAST || ev.kind == ACOUSTIC_DRAGON_ROAR) ? 1.4f : 0.65f;
                s.fear = clampf(s.fear + h * f_rate * ev.intensity * (0.4f + 0.6f * falloff), 0.0f, 1.0f);
                if (ev.kind == ACOUSTIC_DRAGON_ROAR) {
                    s.mem_flags |= MEM_SAW_DRAGON;
                }
            }
        }
        if (!heard_loud) {
            s.fear = std::max(0.0f, s.fear - h * 0.08f);
        }

        // RDR2-style follow-paranoia tracker (shadowing an NPC within 95px for > 4.5s)
        const float pd = (a.grounded_pos - ppos).len();
        if (a.state == STATE_GROUNDED_WALK && a.hp > 0 && pd < 95.0f && pd > 16.0f && player_moving) {
            s.follow_timer += h;
            if (s.follow_timer >= 4.5f) {
                s.follow_alert = true;
            }
        } else if (pd > 145.0f || a.state != STATE_GROUNDED_WALK) {
            s.follow_timer = std::max(0.0f, s.follow_timer - h * 1.4f);
            if (s.follow_timer <= 0.1f) {
                s.follow_alert = false;
            }
        }
    }

    // Also keep horses lightly spooked if a fresh blast/roar is active
    if (!acoustic_events_.empty()) {
        for (auto& v : vehicles.vehicles_mut()) {
            if (v.kind == VEH_CANAL_BARGE || v.hitched_to_post) continue;
            const Vec2 hp = (v.kind == VEH_RIDING_HORSE) ? v.pos : v.horse_pos;
            for (const auto& ev : acoustic_events_) {
                if (ev.kind != ACOUSTIC_BLAST && ev.kind != ACOUSTIC_DRAGON_ROAR && ev.kind != ACOUSTIC_CRASH) continue;
                const float r = ev.radius * 0.85f;
                if ((hp - Vec2(ev.x, ev.y)).len_sq() <= r * r) {
                    v.panic_t = std::max(v.panic_t, 1.2f);
                }
            }
        }
    }

    // 2. Decay encounter cooldowns & evaluate Spatial Random Encounter Director
    enc_global_cd_ = std::max(0.0f, enc_global_cd_ - h);
    for (float& cd : enc_kind_cd_) {
        cd = std::max(0.0f, cd - h);
    }

    if (active_enc_.state == ENC_ACTIVE) {
        active_enc_.timer += h;
        const float dist_to_enc = (Vec2(active_enc_.x, active_enc_.y) - ppos).len();
        if (active_enc_.timer >= active_enc_.max_timer || (active_enc_.timer > 8.0f && dist_to_enc > 760.0f)) {
            resolve_encounter(active_enc_.uid, ENC_EXPIRED);
        }
        return;
    }

    // Never auto-spawn random encounters in Proving Grounds (keeps deterministic physics tests pure!)
    if (enc_biome_mask_ == 0u || (enc_biome_mask_ & BIOME_PROVING) != 0u) {
        return;
    }
    if (enc_global_cd_ > 0.0f || player_travel_dist_ < 240.0f) {
        return;
    }

    int32_t eligible[ENC_KIND_COUNT];
    int32_t elig_count = 0;
    for (int32_t k = 0; k < ENC_KIND_COUNT; ++k) {
        if (is_encounter_eligible(k)) {
            eligible[elig_count++] = k;
        }
    }
    if (elig_count <= 0) {
        enc_global_cd_ = 10.0f;
        return;
    }

    Vec2 spawn_pt;
    if (find_encounter_spawn(player_x, player_y, player_vx, player_vy, env, spawn_pt)) {
        const int32_t pick = eligible[next_rand() % static_cast<uint32_t>(elig_count)];
        force_trigger_encounter(pick, spawn_pt.x, spawn_pt.y);
    } else {
        enc_global_cd_ = 6.0f;
    }
}

Vec2 WorldBrain::get_region_origin(const std::string& region_id) const {
    auto it = region_origins_.find(region_id);
    if (it != region_origins_.end()) return it->second;
    return {0.0f, 0.0f};
}

int32_t WorldBrain::prepare_border_transition(
    const std::string& /*from_region*/,
    const std::string& to_region,
    float player_x, float player_y,
    float spawn_x, float spawn_y,
    float dir_x, float dir_y,
    const EuphoriaSystem& euphoria,
    const VehicleSystem& vehicles
) {
    pending_transfers_.clear();
    const Vec2 dir = Vec2(dir_x, dir_y).normalized({1.0f, 0.0f});
    const Vec2 ppos(player_x, player_y);

    // Transfer player's active driven land cart across land portals!
    if (to_region != "house" && to_region != "louvain_catacombs" && to_region != "old_heverlee_shrine") {
        for (const auto& v : vehicles.vehicles()) {
            if (v.driver_id == -2 && v.kind != VEH_CANAL_BARGE) {
                BorderTransferItem item;
                item.transfer_kind = 1;
                item.sub_kind = static_cast<int32_t>(v.kind);
                item.x = spawn_x;
                item.y = spawn_y;
                item.heading = std::atan2(dir.y, dir.x);
                item.vx = v.vel.x * 0.75f;
                item.vy = v.vel.y * 0.75f;
                pending_transfers_.push_back(item);
                break;
            }
        }
    }

    // Transfer up to 2 pursuing guards/watchmen within earshot of the gate!
    int transferred_guards = 0;
    for (const auto& a : euphoria.actors()) {
        if (transferred_guards >= 2) break;
        if (a.hp <= 0 || a.state == STATE_IN_WATER || a.state == STATE_DOWNED) continue;
        if (a.faction != 1 && a.faction != 2) continue;  // watch or inquisitor
        if ((a.grounded_pos - ppos).len() <= 340.0f) {
            BorderTransferItem item;
            item.transfer_kind = 0;
            item.sub_kind = a.faction;
            item.x = spawn_x - dir.x * (54.0f + transferred_guards * 24.0f);
            item.y = spawn_y - dir.y * (54.0f + transferred_guards * 24.0f);
            item.courage = a.courage;
            item.hp = a.hp;
            pending_transfers_.push_back(item);
            ++transferred_guards;
        }
    }
    return static_cast<int32_t>(pending_transfers_.size());
}

void WorldBrain::consume_border_transfers(std::vector<float>& out) {
    out.resize(pending_transfers_.size() * kTransferStride);
    for (size_t i = 0; i < pending_transfers_.size(); ++i) {
        const auto& t = pending_transfers_[i];
        float* dst = out.data() + i * kTransferStride;
        dst[0] = static_cast<float>(t.transfer_kind);
        dst[1] = static_cast<float>(t.sub_kind);
        dst[2] = t.x;
        dst[3] = t.y;
        dst[4] = t.heading;
        dst[5] = t.vx;
        dst[6] = t.vy;
        dst[7] = t.courage;
        dst[8] = static_cast<float>(t.hp);
    }
    pending_transfers_.clear();
}

} // namespace rage
