#pragma once

#include "rage_types.hpp"
#include <array>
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

struct AcousticEvent {
    int32_t kind = ACOUSTIC_SHOUT;
    float x = 0.0f;
    float y = 0.0f;
    float radius = 180.0f;
    float intensity = 1.0f;
    float ttl = 0.0f;
};

struct NpcSocialState {
    int32_t actor_id = 0;
    int32_t faction = 0;
    int32_t routine_phase = 1;
    float mood = 0.0f;          // -1.0 (hostile) .. +1.0 (warm)
    float fear = 0.0f;          // 0.0 .. 1.0
    float familiarity = 0.0f;   // 0.0 .. 1.0
    float follow_timer = 0.0f;  // seconds player closely trailed this NPC
    float gossip_cd = 0.0f;
    uint32_t mem_flags = 0u;
    bool follow_alert = false;
};

struct ActiveEncounter {
    int32_t uid = 0;
    int32_t kind = ENC_BROKEN_WHEEL_CART;
    int32_t state = ENC_NONE;
    float x = 0.0f;
    float y = 0.0f;
    float timer = 0.0f;
    float max_timer = 75.0f;
};

class WorldBrain {
public:
    static constexpr int kTransferStride = 9;
    static constexpr int kSocialSnapshotStride = 8;
    static constexpr int kEncounterSnapshotStride = 7;
    static constexpr size_t kMaxAcousticEvents = 16;

    WorldBrain();
    void reset();
    void clear_region_dynamic_state();
    void set_weather_and_time(int32_t weather_kind, float hour);

    void step(
        float dt,
        float player_x, float player_y,
        float player_vx, float player_vy,
        const WorldCollisionEnv& env,
        EuphoriaSystem& euphoria,
        VehicleSystem& vehicles
    );

    Vec2 get_region_origin(const std::string& region_id) const;
    int32_t get_schedule_slot() const;
    int32_t get_micro_schedule_slot() const;

    // Acoustic & Social Contagion Bus
    void emit_acoustic_event(int32_t kind, float x, float y, float radius, float intensity, VehicleSystem* vehicles = nullptr);
    void register_social_actor(int32_t actor_id, int32_t faction, float base_mood);
    void record_social_action(int32_t actor_id, int32_t action_kind, float delta_mood, uint32_t mem_bit);
    int32_t propagate_gossip(int32_t from_actor_id, float radius, const EuphoriaSystem& euphoria);
    void pack_social_snapshot(std::vector<float>& out) const;

    // Spatial Random Encounter Director
    void set_encounter_region(const std::string& region_id, uint32_t biome_mask);
    int32_t force_trigger_encounter(int32_t kind, float x, float y);
    bool resolve_encounter(int32_t uid, int32_t outcome_state);
    void pack_active_encounter_snapshot(std::vector<float>& out) const;
    int32_t active_encounter_uid() const { return (active_enc_.state == ENC_ACTIVE) ? active_enc_.uid : 0; }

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

    std::vector<AcousticEvent> acoustic_events_;
    std::unordered_map<int32_t, NpcSocialState> social_states_;

    std::string enc_region_id_;
    uint32_t enc_biome_mask_ = 0u;
    ActiveEncounter active_enc_{};
    int32_t next_enc_uid_ = 1;
    float enc_global_cd_ = 16.0f;
    std::array<float, ENC_KIND_COUNT> enc_kind_cd_{};
    float player_travel_dist_ = 0.0f;
    Vec2 last_player_pos_{0.0f, 0.0f};
    bool has_last_player_pos_ = false;
    uint32_t rng_state_ = 0x5A17C391u;

    uint32_t next_rand();
    bool is_encounter_eligible(int32_t kind) const;
    bool find_encounter_spawn(
        float player_x, float player_y,
        float player_vx, float player_vy,
        const WorldCollisionEnv& env,
        Vec2& out_pt
    ) const;
    static uint32_t default_biome_for_region(const std::string& region_id);
};

} // namespace rage
