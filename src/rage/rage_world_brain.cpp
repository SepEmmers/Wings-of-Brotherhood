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

void WorldBrain::set_weather_and_time(int32_t weather_kind, float hour) {
    weather_ = static_cast<WeatherKind>(clampf(static_cast<float>(weather_kind), 0.0f, 3.0f));
    if (hour >= 0.0f) {
        world_hour_ = std::fmod(hour, 24.0f);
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

void WorldBrain::step(float dt) {
    const float h = clampf(dt, 0.0f, 0.05f);
    // Subtle living clock progression (1 game hour per ~120 real seconds)
    world_hour_ = std::fmod(world_hour_ + h * (1.0f / 120.0f), 24.0f);
    const float target_wet = (weather_ == WEATHER_RAIN) ? 0.85f : (weather_ == WEATHER_STORM ? 1.0f : (weather_ == WEATHER_SEA_FOG ? 0.25f : 0.0f));
    const float rate = (target_wet > wetness_) ? 0.35f : 0.08f;
    wetness_ = lerpf(wetness_, target_wet, clampf(h * rate, 0.0f, 1.0f));
}

Vec2 WorldBrain::get_region_origin(const std::string& region_id) const {
    auto it = region_origins_.find(region_id);
    if (it != region_origins_.end()) return it->second;
    return {0.0f, 0.0f};
}

int32_t WorldBrain::get_schedule_slot() const {
    if (world_hour_ < 6.0f || world_hour_ >= 22.5f) return 0;  // Sleep / Night watch
    if (world_hour_ < 12.0f) return 1;  // Morning market
    if (world_hour_ < 18.0f) return 2;  // Afternoon cargo & haul
    return 3;  // Evening tavern rest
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
