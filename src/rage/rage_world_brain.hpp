#pragma once

#include "rage_types.hpp"
#include <unordered_map>

namespace rage {

class EuphoriaSystem;
class VehicleSystem;

struct BorderTransferItem {
    int32_t transfer_kind = 0;  // 0 = pursuing actor, 1 = driven vehicle
    int32_t sub_kind = 0;       // faction or VehicleKind
    float x = 0.0f;
    float y = 0.0f;
    float heading = 0.0f;
    float vx = 0.0f;
    float vy = 0.0f;
    float courage = 0.7f;
    int32_t hp = 3;
};

class WorldBrain {
public:
    static constexpr int kTransferStride = 9;

    WorldBrain();
    void reset();
    void set_weather_and_time(int32_t weather_kind, float hour);
    void step(float dt);

    Vec2 get_region_origin(const std::string& region_id) const;
    int32_t get_schedule_slot() const;

    int32_t prepare_border_transition(
        const std::string& from_region,
        const std::string& to_region,
        float player_x, float player_y,
        float spawn_x, float spawn_y,
        float dir_x, float dir_y,
        const EuphoriaSystem& euphoria,
        const VehicleSystem& vehicles
    );
    void consume_border_transfers(std::vector<float>& out);

    float world_hour() const { return world_hour_; }
    WeatherKind weather_kind() const { return weather_; }
    float rain_intensity() const { return rain_intensity_; }
    float wetness() const { return wetness_; }

private:
    float world_hour_ = 14.0f;
    WeatherKind weather_ = WEATHER_CLEAR;
    float rain_intensity_ = 0.0f;
    float wetness_ = 0.0f;
    std::unordered_map<std::string, Vec2> region_origins_;
    std::vector<BorderTransferItem> pending_transfers_;
};

} // namespace rage
