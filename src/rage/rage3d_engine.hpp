#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <string>
#include <vector>

namespace rage {

struct Vec3f {
    float x = 0.0f;
    float y = 0.0f;
    float z = 0.0f;

    Vec3f() = default;
    Vec3f(float px, float py, float pz) : x(px), y(py), z(pz) {}

    Vec3f operator+(const Vec3f& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3f operator-(const Vec3f& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3f operator*(float s) const { return {x * s, y * s, z * s}; }
    Vec3f& operator+=(const Vec3f& o) { x += o.x; y += o.y; z += o.z; return *this; }

    float len_sq() const { return x * x + y * y + z * z; }
    float len() const { return std::sqrt(len_sq()); }
    float dot(const Vec3f& o) const { return x * o.x + y * o.y + z * o.z; }
    Vec3f cross(const Vec3f& o) const {
        return {
            y * o.z - z * o.y,
            z * o.x - x * o.z,
            x * o.y - y * o.x
        };
    }
    Vec3f normalized(const Vec3f& fallback = {0.0f, 1.0f, 0.0f}) const {
        const float l2 = len_sq();
        if (l2 < 1e-8f) return fallback;
        const float inv = 1.0f / std::sqrt(l2);
        return {x * inv, y * inv, z * inv};
    }
};

struct SpringScalar3D {
    float val = 0.0f;
    float vel = 0.0f;

    void reset(float v = 0.0f) {
        val = v;
        vel = 0.0f;
    }

    // Critically-damped 2nd-order spring integrator (stable even across variable dt spikes).
    void step(float target, float omega, float damping, float dt) {
        const float f = std::max(0.1f, omega);
        const float d = std::max(0.05f, damping);
        const float acc = (target - val) * (f * f) - vel * (2.0f * d * f);
        vel += acc * dt;
        val += vel * dt;
    }
};

struct LedgeLine3D {
    int32_t id = 0;
    Vec3f a;
    Vec3f b;
    Vec3f normal;      // Outward horizontal facing normal (away from wall/top, toward player/water)
    float top_depth = 0.9f;
    int32_t kind = 0;  // 0=ledge, 1=quay, 2=fence, 3=rung
};

class RageEngine3D {
public:
    static constexpr int kLedgeResultSize = 22;
    static constexpr int kPoseSnapshotSize = 16;

    RageEngine3D() = default;

    void reset();
    void clear_ledges();
    int32_t get_ledge_count() const { return static_cast<int32_t>(ledges_.size()); }
    const char* get_engine_info_3d() const { return "WotB-RAGE-3D-C++20 v1.0"; }

    int32_t register_ledge_line(
        int32_t id,
        float ax, float ay, float az,
        float bx, float by, float bz,
        float nx, float ny, float nz,
        float top_depth,
        int32_t kind
    );

    void find_best_ledge(
        float px, float py, float pz,
        float fwd_x, float fwd_z,
        int32_t mode,
        float min_h, float max_h, float max_dist,
        std::vector<float>& out
    ) const;

    void evaluate_ledge_at(int32_t ledge_id, float t_param, std::vector<float>& out) const;

    void solve_two_bone_ik_3d(
        float sh_x, float sh_y, float sh_z,
        float tgt_x, float tgt_y, float tgt_z,
        float pole_x, float pole_y, float pole_z,
        float len_upper, float len_lower,
        std::vector<float>& out
    ) const;

    void apply_player_impact(float ix, float iy, float iz, float severity);

    void step_euphoria_3d(
        float dt,
        float pos_x, float pos_y, float pos_z,
        float vel_x, float vel_y, float vel_z,
        float yaw, float yaw_rate,
        bool on_floor,
        float ground_nx, float ground_ny, float ground_nz,
        float submersion,
        int32_t loco_state
    );

    void get_pose_snapshot_3d(std::vector<float>& out) const;

private:
    std::vector<LedgeLine3D> ledges_;

    void pack_ledge_sample(const LedgeLine3D& l, float t, std::vector<float>& out) const;

    // 3D Euphoria procedural springs
    SpringScalar3D sp_pelvis_dy_;
    SpringScalar3D sp_spine_pitch_;
    SpringScalar3D sp_spine_roll_;
    SpringScalar3D sp_spine_yaw_;
    SpringScalar3D sp_chest_pitch_;
    SpringScalar3D sp_chest_roll_;
    SpringScalar3D sp_head_pitch_;
    SpringScalar3D sp_head_yaw_;
    SpringScalar3D sp_arm_abduct_;
    SpringScalar3D sp_arm_l_pitch_;
    SpringScalar3D sp_arm_r_pitch_;

    float prev_vel_x_ = 0.0f;
    float prev_vel_y_ = 0.0f;
    float prev_vel_z_ = 0.0f;
    bool has_prev_vel_ = false;
    bool prev_on_floor_ = true;

    float time_acc_ = 0.0f;
    float buoyancy_ay_ = 0.0f;
    float water_bob_ = 0.0f;

    float stumble_w_ = 0.0f;
    float stumble_vx_ = 0.0f;
    float stumble_vz_ = 0.0f;
    float stumble_pitch_bias_ = 0.0f;
    float stumble_roll_bias_ = 0.0f;
};

} // namespace rage
