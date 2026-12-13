#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <string>
#include <vector>

namespace rage {

constexpr float kPi = 3.14159265358979323846f;

inline float clampf(float v, float lo, float hi) {
    return std::max(lo, std::min(hi, v));
}

inline float lerpf(float a, float b, float t) {
    return a + (b - a) * t;
}

inline float wrap_angle(float a) {
    while (a > kPi) a -= 2.0f * kPi;
    while (a < -kPi) a += 2.0f * kPi;
    return a;
}

struct Vec2 {
    float x = 0.0f;
    float y = 0.0f;

    Vec2() = default;
    Vec2(float px, float py) : x(px), y(py) {}

    Vec2 operator+(const Vec2& o) const { return {x + o.x, y + o.y}; }
    Vec2 operator-(const Vec2& o) const { return {x - o.x, y - o.y}; }
    Vec2 operator*(float s) const { return {x * s, y * s}; }
    Vec2& operator+=(const Vec2& o) { x += o.x; y += o.y; return *this; }
    Vec2& operator-=(const Vec2& o) { x -= o.x; y -= o.y; return *this; }

    float len_sq() const { return x * x + y * y; }
    float len() const { return std::sqrt(len_sq()); }
    float dot(const Vec2& o) const { return x * o.x + y * o.y; }
    Vec2 normalized(const Vec2& fallback = {0.0f, 1.0f}) const {
        const float l2 = len_sq();
        if (l2 < 1e-8f) return fallback;
        const float inv = 1.0f / std::sqrt(l2);
        return {x * inv, y * inv};
    }
};

struct Vec3 {
    float x = 0.0f;
    float y = 0.0f;
    float z = 0.0f;  // Vertical height in pixels (2D-plane X/Y + Z up)

    Vec3() = default;
    Vec3(float px, float py, float pz) : x(px), y(py), z(pz) {}

    Vec3 operator+(const Vec3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3 operator-(const Vec3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3 operator*(float s) const { return {x * s, y * s, z * s}; }
    Vec3& operator+=(const Vec3& o) { x += o.x; y += o.y; z += o.z; return *this; }
    Vec3& operator-=(const Vec3& o) { x -= o.x; y -= o.y; z -= o.z; return *this; }

    float len_sq() const { return x * x + y * y + z * z; }
    float len() const { return std::sqrt(len_sq()); }
    Vec2 xy() const { return {x, y}; }
};

struct AABB2 {
    float min_x = 0.0f;
    float min_y = 0.0f;
    float max_x = 0.0f;
    float max_y = 0.0f;

    bool contains(float px, float py) const {
        return px >= min_x && px <= max_x && py >= min_y && py <= max_y;
    }

    bool overlaps_circle(float px, float py, float r) const {
        const float cx = clampf(px, min_x, max_x);
        const float cy = clampf(py, min_y, max_y);
        const float dx = px - cx;
        const float dy = py - cy;
        return dx * dx + dy * dy <= r * r;
    }
};

struct LedgeSeg {
    Vec2 a;
    Vec2 b;
    Vec2 water_normal;  // Points from dry land/bridge into the water
};

enum ActorState : int32_t {
    STATE_GROUNDED_WALK = 0,
    STATE_STUMBLE_BALANCE = 1,
    STATE_ACTIVE_RAGDOLL = 2,
    STATE_LEDGE_HANG = 3,
    STATE_ROPE_DRAGGED = 4,
    STATE_IN_WATER = 5,
    STATE_GETTING_UP = 6,
    STATE_DOWNED = 7
};

enum VehicleKind : int32_t {
    VEH_HORSE_CART = 0,
    VEH_CARGO_WAGON = 1,
    VEH_CANAL_BARGE = 2,
    VEH_RIDING_HORSE = 3
};

enum MaterialKind : int32_t {
    MAT_WICKER_STALL = 0,
    MAT_WOOD_CRATE = 1,
    MAT_WOOD_FENCE = 2,
    MAT_POWDER_KEG = 3
};

constexpr uint32_t PART_WHEEL_FL = 1u << 0;
constexpr uint32_t PART_WHEEL_FR = 1u << 1;
constexpr uint32_t PART_WHEEL_RL = 1u << 2;
constexpr uint32_t PART_WHEEL_RR = 1u << 3;
constexpr uint32_t PART_RAIL_L   = 1u << 4;
constexpr uint32_t PART_RAIL_R   = 1u << 5;
constexpr uint32_t PART_TAILGATE = 1u << 6;
constexpr uint32_t PART_HITCH    = 1u << 7;
constexpr uint32_t PART_ALL_WAGON = 0xFFu;

enum DetachedPartKind : int32_t {
    DPART_WHEEL = 0,
    DPART_RAIL = 1,
    DPART_TAILGATE = 2,
    DPART_CRATE = 3,
    DPART_CANOPY = 4
};

enum WeatherKind : int32_t {
    WEATHER_CLEAR = 0,
    WEATHER_SEA_FOG = 1,
    WEATHER_RAIN = 2,
    WEATHER_STORM = 3
};

enum AcousticKind : int32_t {
    ACOUSTIC_SHOUT = 0,
    ACOUSTIC_BRAWL = 1,
    ACOUSTIC_CRASH = 2,
    ACOUSTIC_BLAST = 3,
    ACOUSTIC_DRAGON_ROAR = 4,
    ACOUSTIC_BELL_TOLL = 5,
    ACOUSTIC_WHISTLE = 6
};

constexpr uint32_t MEM_HELPED      = 1u << 0;
constexpr uint32_t MEM_WRONGED     = 1u << 1;
constexpr uint32_t MEM_SAW_DRAGON  = 1u << 2;
constexpr uint32_t MEM_SAW_CRIME   = 1u << 3;
constexpr uint32_t MEM_GREETED     = 1u << 4;
constexpr uint32_t MEM_ANTAGONIZED = 1u << 5;

enum SocialActionKind : int32_t {
    SOCIAL_GREET = 0,
    SOCIAL_ANTAGONIZE = 1,
    SOCIAL_DEFUSE = 2,
    SOCIAL_HELP = 3,
    SOCIAL_CRIME_WITNESS = 4
};

enum EncounterKind : int32_t {
    ENC_BROKEN_WHEEL_CART = 0,
    ENC_PICKPOCKET_CHASE = 1,
    ENC_TAVERN_SCUFFLE = 2,
    ENC_RUNAWAY_STEED = 3,
    ENC_ROADSIDE_AMBUSHER = 4,
    ENC_TOWN_CRIER_CROWD = 5,
    ENC_STRANDED_PILGRIM_STORM = 6,
    ENC_KIND_COUNT = 7
};

enum EncounterState : int32_t {
    ENC_NONE = 0,
    ENC_ACTIVE = 1,
    ENC_RESOLVED_GOOD = 2,
    ENC_RESOLVED_BAD = 3,
    ENC_EXPIRED = 4
};

constexpr uint32_t BIOME_CITY    = 1u << 0;
constexpr uint32_t BIOME_ROAD    = 1u << 1;
constexpr uint32_t BIOME_WILDS   = 1u << 2;
constexpr uint32_t BIOME_CANAL   = 1u << 3;
constexpr uint32_t BIOME_PROVING = 1u << 4;

struct ChunkEnvData {
    std::vector<AABB2> static_cols;
    std::vector<AABB2> water_zones;
    std::vector<AABB2> bridge_zones;
};

struct WorldCollisionEnv {
    float bounds_w = 2400.0f;
    float bounds_h = 1600.0f;
    bool open_world_mode = false;
    std::vector<AABB2> static_cols;
    std::vector<AABB2> water_zones;
    std::vector<AABB2> bridge_zones;
    std::vector<LedgeSeg> ledges;

    bool is_on_bridge(float px, float py) const {
        for (const auto& b : bridge_zones) {
            if (b.contains(px, py)) return true;
        }
        return false;
    }

    bool is_in_water(float px, float py) const {
        if (is_on_bridge(px, py)) return false;
        for (const auto& w : water_zones) {
            if (w.contains(px, py)) return true;
        }
        return false;
    }

    bool is_blocked_circle(float px, float py, float r) const {
        if (!open_world_mode && (px < r || py < r || px > bounds_w - r || py > bounds_h - r)) return true;
        if (!is_on_bridge(px, py)) {
            for (const auto& w : water_zones) {
                if (w.overlaps_circle(px, py, r)) return true;
            }
        }
        for (const auto& c : static_cols) {
            if (c.overlaps_circle(px, py, r)) return true;
        }
        return false;
    }

    Vec2 closest_point_on_seg(const Vec2& p, const Vec2& a, const Vec2& b) const {
        const Vec2 ab = b - a;
        const float l2 = ab.len_sq();
        if (l2 < 1e-6f) return a;
        const float t = clampf((p - a).dot(ab) / l2, 0.0f, 1.0f);
        return a + ab * t;
    }

    bool find_nearby_ledge(const Vec2& p, float max_dist, Vec2& out_pt, Vec2& out_wnorm) const {
        float best_d2 = max_dist * max_dist;
        bool found = false;
        for (const auto& seg : ledges) {
            const Vec2 cp = closest_point_on_seg(p, seg.a, seg.b);
            const float d2 = (p - cp).len_sq();
            if (d2 <= best_d2) {
                best_d2 = d2;
                out_pt = cp;
                out_wnorm = seg.water_normal;
                found = true;
            }
        }
        return found;
    }

    bool resolve_circle_colliders(Vec2& p, Vec2& vel, float radius, float restitution) const {
        bool hit = false;
        if (!open_world_mode) {
            p.x = clampf(p.x, radius, std::max(radius, bounds_w - radius));
            p.y = clampf(p.y, radius, std::max(radius, bounds_h - radius));
        }
        for (const auto& c : static_cols) {
            const float cx = clampf(p.x, c.min_x, c.max_x);
            const float cy = clampf(p.y, c.min_y, c.max_y);
            const float dx = p.x - cx;
            const float dy = p.y - cy;
            const float d2 = dx * dx + dy * dy;
            if (d2 >= radius * radius) continue;
            hit = true;
            if (d2 > 1e-5f) {
                const float d = std::sqrt(d2);
                const float nx = dx / d;
                const float ny = dy / d;
                const float pen = radius - d;
                p.x += nx * pen;
                p.y += ny * pen;
                const float vn = vel.x * nx + vel.y * ny;
                if (vn < 0.0f) {
                    vel.x -= (1.0f + restitution) * vn * nx;
                    vel.y -= (1.0f + restitution) * vn * ny;
                }
            } else {
                // Center inside AABB: push to nearest face
                const float dl = std::abs(p.x - c.min_x);
                const float dr = std::abs(c.max_x - p.x);
                const float dt = std::abs(p.y - c.min_y);
                const float db = std::abs(c.max_y - p.y);
                const float m = std::min(std::min(dl, dr), std::min(dt, db));
                if (m == dl) { p.x = c.min_x - radius; vel.x = -std::abs(vel.x) * restitution; }
                else if (m == dr) { p.x = c.max_x + radius; vel.x = std::abs(vel.x) * restitution; }
                else if (m == dt) { p.y = c.min_y - radius; vel.y = -std::abs(vel.y) * restitution; }
                else { p.y = c.max_y + radius; vel.y = std::abs(vel.y) * restitution; }
            }
        }
        return hit;
    }

    void build_ledges_from_water() {
        ledges.clear();
        const float probe = 10.0f;
        for (const auto& w : water_zones) {
            const float mx = 0.5f * (w.min_x + w.max_x);
            const float my = 0.5f * (w.min_y + w.max_y);
            auto solid_at = [&](float px, float py) {
                if (!open_world_mode && (px < 8.0f || py < 8.0f || px > bounds_w - 8.0f || py > bounds_h - 8.0f)) return true;
                if (is_in_water(px, py)) return true;
                for (const auto& c : static_cols) {
                    if (c.contains(px, py)) return true;
                }
                return false;
            };
            if (!solid_at(w.min_x - probe, my) && !is_on_bridge(w.min_x, my)) {
                ledges.push_back({{w.min_x, w.min_y}, {w.min_x, w.max_y}, {1.0f, 0.0f}});
            }
            if (!solid_at(w.max_x + probe, my) && !is_on_bridge(w.max_x, my)) {
                ledges.push_back({{w.max_x, w.min_y}, {w.max_x, w.max_y}, {-1.0f, 0.0f}});
            }
            if (!solid_at(mx, w.min_y - probe) && !is_on_bridge(mx, w.min_y)) {
                ledges.push_back({{w.min_x, w.min_y}, {w.max_x, w.min_y}, {0.0f, 1.0f}});
            }
            if (!solid_at(mx, w.max_y + probe) && !is_on_bridge(mx, w.max_y)) {
                ledges.push_back({{w.min_x, w.max_y}, {w.max_x, w.max_y}, {0.0f, -1.0f}});
            }
        }
    }
};

} // namespace rage
