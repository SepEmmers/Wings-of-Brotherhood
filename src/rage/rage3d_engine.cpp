#include "rage3d_engine.hpp"

namespace rage {

namespace {

inline float clamp3d(float v, float lo, float hi) {
    return std::max(lo, std::min(hi, v));
}

inline float lerpf3d(float a, float b, float t) {
    return a + (b - a) * t;
}

} // namespace

void RageEngine3D::reset() {
    ledges_.clear();
    sp_pelvis_dy_.reset();
    sp_spine_pitch_.reset();
    sp_spine_roll_.reset();
    sp_spine_yaw_.reset();
    sp_chest_pitch_.reset();
    sp_chest_roll_.reset();
    sp_head_pitch_.reset();
    sp_head_yaw_.reset();
    sp_arm_abduct_.reset();
    sp_arm_l_pitch_.reset();
    sp_arm_r_pitch_.reset();

    prev_vel_x_ = 0.0f;
    prev_vel_y_ = 0.0f;
    prev_vel_z_ = 0.0f;
    has_prev_vel_ = false;
    prev_on_floor_ = true;
    time_acc_ = 0.0f;
    buoyancy_ay_ = 0.0f;
    water_bob_ = 0.0f;
    stumble_w_ = 0.0f;
    stumble_vx_ = 0.0f;
    stumble_vz_ = 0.0f;
    stumble_pitch_bias_ = 0.0f;
    stumble_roll_bias_ = 0.0f;
}

void RageEngine3D::clear_ledges() {
    ledges_.clear();
}

int32_t RageEngine3D::register_ledge_line(
    int32_t id,
    float ax, float ay, float az,
    float bx, float by, float bz,
    float nx, float ny, float nz,
    float top_depth,
    int32_t kind
) {
    LedgeLine3D l;
    l.id = id;
    l.a = {ax, ay, az};
    l.b = {bx, by, bz};
    Vec3f n = {nx, ny, nz};
    n.y = 0.0f;
    l.normal = n.normalized({0.0f, 0.0f, 1.0f});
    l.top_depth = std::max(0.25f, top_depth);
    l.kind = kind;

    // Replace existing entry with same ID if re-registered during live reload.
    for (auto& ex : ledges_) {
        if (ex.id == id) {
            ex = l;
            return static_cast<int32_t>(ledges_.size());
        }
    }
    ledges_.push_back(l);
    return static_cast<int32_t>(ledges_.size());
}

void RageEngine3D::pack_ledge_sample(const LedgeLine3D& l, float t, std::vector<float>& out) const {
    const Vec3f ab = l.b - l.a;
    const float seg_len = ab.len();
    const Vec3f tang = ab.normalized({1.0f, 0.0f, 0.0f});

    float t_clamped = 0.5f;
    if (seg_len >= 0.50f) {
        const float margin_t = clamp3d(0.24f / seg_len, 0.0f, 0.48f);
        t_clamped = clamp3d(t, margin_t, 1.0f - margin_t);
    }

    const Vec3f grab = l.a + ab * t_clamped;
    const float hand_span = std::min(0.22f, seg_len * 0.42f);
    const Vec3f hand_l = grab - tang * hand_span;
    const Vec3f hand_r = grab + tang * hand_span;

    const float stand_inset = clamp3d(l.top_depth * 0.5f, 0.36f, 0.55f);
    const Vec3f stand = {
        grab.x - l.normal.x * stand_inset,
        grab.y + 0.04f,
        grab.z - l.normal.z * stand_inset
    };

    out.assign(kLedgeResultSize, 0.0f);
    out[0] = 1.0f;
    out[1] = static_cast<float>(l.id);
    out[2] = t_clamped;
    out[3] = grab.x;
    out[4] = grab.y;
    out[5] = grab.z;
    out[6] = l.normal.x;
    out[7] = l.normal.y;
    out[8] = l.normal.z;
    out[9] = tang.x;
    out[10] = tang.y;
    out[11] = tang.z;
    out[12] = hand_l.x;
    out[13] = hand_l.y;
    out[14] = hand_l.z;
    out[15] = hand_r.x;
    out[16] = hand_r.y;
    out[17] = hand_r.z;
    out[18] = stand.x;
    out[19] = stand.y;
    out[20] = stand.z;
    out[21] = static_cast<float>(l.kind);
}

void RageEngine3D::find_best_ledge(
    float px, float py, float pz,
    float fwd_x, float fwd_z,
    int32_t mode,
    float min_h, float max_h, float max_dist,
    std::vector<float>& out
) const {
    out.assign(kLedgeResultSize, 0.0f);
    if (ledges_.empty()) return;

    const float f_len = std::sqrt(fwd_x * fwd_x + fwd_z * fwd_z);
    const float fx = (f_len > 1e-4f) ? (fwd_x / f_len) : 0.0f;
    const float fz = (f_len > 1e-4f) ? (fwd_z / f_len) : -1.0f;

    const float max_d_sq = max_dist * max_dist;
    const LedgeLine3D* best_l = nullptr;
    float best_t = 0.5f;
    float best_score = 1e9f;

    for (const auto& l : ledges_) {
        // Optional swim mode preference: accept quays (1) or general ledges (0)
        if (mode == 2 && l.kind != 1 && l.kind != 0) continue;

        const float abx = l.b.x - l.a.x;
        const float abz = l.b.z - l.a.z;
        const float ab_len_sq = abx * abx + abz * abz;
        if (ab_len_sq < 1e-5f) continue;

        const float raw_t = ((px - l.a.x) * abx + (pz - l.a.z) * abz) / ab_len_sq;
        const float seg_len = std::sqrt(ab_len_sq);
        const float t = (seg_len >= 0.50f)
            ? clamp3d(raw_t, clamp3d(0.24f / seg_len, 0.0f, 0.48f), 1.0f - clamp3d(0.24f / seg_len, 0.0f, 0.48f))
            : 0.5f;

        const float gx = lerpf3d(l.a.x, l.b.x, t);
        const float gy = lerpf3d(l.a.y, l.b.y, t);
        const float gz = lerpf3d(l.a.z, l.b.z, t);

        const float dh = gy - py;
        if (dh < min_h || dh > max_h) continue;

        const float dx = px - gx;
        const float dz = pz - gz;
        const float dist_sq = dx * dx + dz * dz;
        if (dist_sq > max_d_sq) continue;

        // Facing alignment: player should generally face INTO the ledge (-normal);
        // in SWIM mode (2), relax so swimmers alongside a quay wall can grab & climb out effortlessly.
        const float facing_dot = fx * (-l.normal.x) + fz * (-l.normal.z);
        const float min_facing = (mode == 2) ? -0.25f : 0.22f;
        if (facing_dot <= min_facing) continue;

        // Slightly prefer being in front of the ledge (positive side of outward normal)
        const float side_dot = dx * l.normal.x + dz * l.normal.z;
        if (side_dot < -0.55f) continue;

        const float dist = std::sqrt(dist_sq);
        const float h_penalty = std::abs(dh - (min_h + max_h) * 0.5f) * 0.35f;
        const float score = dist + h_penalty + (1.0f - facing_dot) * 0.85f;
        if (score < best_score) {
            best_score = score;
            best_l = &l;
            best_t = t;
        }
    }

    if (best_l != nullptr) {
        pack_ledge_sample(*best_l, best_t, out);
    }
}

void RageEngine3D::evaluate_ledge_at(int32_t ledge_id, float t_param, std::vector<float>& out) const {
    out.assign(kLedgeResultSize, 0.0f);
    for (const auto& l : ledges_) {
        if (l.id == ledge_id) {
            pack_ledge_sample(l, t_param, out);
            return;
        }
    }
}

void RageEngine3D::solve_two_bone_ik_3d(
    float sh_x, float sh_y, float sh_z,
    float tgt_x, float tgt_y, float tgt_z,
    float pole_x, float pole_y, float pole_z,
    float len_upper, float len_lower,
    std::vector<float>& out
) const {
    out.assign(7, 0.0f);
    const Vec3f sh{sh_x, sh_y, sh_z};
    const Vec3f tgt{tgt_x, tgt_y, tgt_z};
    const Vec3f pole{pole_x, pole_y, pole_z};

    const float l1 = std::max(0.05f, len_upper);
    const float l2 = std::max(0.05f, len_lower);
    const float max_reach = (l1 + l2) * 0.995f;
    const float min_reach = std::max(0.05f, std::abs(l1 - l2) + 0.02f);

    const Vec3f to_tgt = tgt - sh;
    const float raw_d = to_tgt.len();
    const Vec3f dir = to_tgt.normalized({0.0f, 1.0f, 0.0f});
    const float d = clamp3d(raw_d, min_reach, max_reach);

    // Law of cosines for upper-bone angle from target axis.
    const float cos_a = clamp3d((l1 * l1 + d * d - l2 * l2) / (2.0f * l1 * d), -1.0f, 1.0f);
    const float sin_a = std::sqrt(std::max(0.0f, 1.0f - cos_a * cos_a));

    // Bend plane orthogonalized against target axis.
    Vec3f to_pole = pole - sh;
    Vec3f bend = to_pole - dir * to_pole.dot(dir);
    if (bend.len_sq() < 1e-6f) {
        const Vec3f fallback = (std::abs(dir.y) > 0.9f) ? Vec3f{0.0f, 0.0f, 1.0f} : Vec3f{0.0f, 1.0f, 0.0f};
        bend = fallback - dir * fallback.dot(dir);
    }
    bend = bend.normalized({0.0f, 0.0f, 1.0f});

    const Vec3f elbow = sh + dir * (l1 * cos_a) + bend * (l1 * sin_a);
    const Vec3f hand = sh + dir * d;
    const float reach_ratio = clamp3d(raw_d / std::max(0.05f, l1 + l2), 0.0f, 2.0f);

    out[0] = elbow.x;
    out[1] = elbow.y;
    out[2] = elbow.z;
    out[3] = hand.x;
    out[4] = hand.y;
    out[5] = hand.z;
    out[6] = reach_ratio;
}

void RageEngine3D::apply_player_impact(float ix, float iy, float iz, float severity) {
    const float sev = clamp3d(severity, 0.0f, 2.0f);
    if (sev < 0.01f) return;

    stumble_w_ = clamp3d(stumble_w_ + sev * 0.85f, 0.0f, 1.0f);
    stumble_vx_ += ix * 0.55f;
    stumble_vz_ += iz * 0.55f;

    const float mag_xz = std::sqrt(ix * ix + iz * iz);
    if (mag_xz > 0.01f) {
        stumble_pitch_bias_ = clamp3d(stumble_pitch_bias_ + (iz / mag_xz) * sev * 0.30f, -0.45f, 0.45f);
        stumble_roll_bias_ = clamp3d(stumble_roll_bias_ - (ix / mag_xz) * sev * 0.28f, -0.42f, 0.42f);
    }
    sp_pelvis_dy_.vel -= clamp3d(std::abs(iy) * 0.08f + sev * 0.65f, 0.0f, 2.2f);
}

void RageEngine3D::step_euphoria_3d(
    float dt,
    float pos_x, float pos_y, float pos_z,
    float vel_x, float vel_y, float vel_z,
    float yaw, float yaw_rate,
    bool on_floor,
    float ground_nx, float ground_ny, float ground_nz,
    float submersion,
    int32_t loco_state
) {
    (void)pos_x;
    (void)pos_y;
    (void)pos_z;

    const float step_dt = clamp3d(dt, 0.001f, 0.05f);
    time_acc_ += step_dt;

    // Acceleration in local character space (Godot +Z forward when visual_root yaw=0, matching Village3DPlayer).
    float ax_world = 0.0f;
    float az_world = 0.0f;
    float dy_vel = 0.0f;
    if (has_prev_vel_) {
        ax_world = (vel_x - prev_vel_x_) / step_dt;
        az_world = (vel_z - prev_vel_z_) / step_dt;
        dy_vel = vel_y - prev_vel_y_;
    } else {
        has_prev_vel_ = true;
    }

    const float sy = std::sin(yaw);
    const float cy = std::cos(yaw);
    // Forward = (sin(yaw), cos(yaw)), Right = (cos(yaw), -sin(yaw))
    const float fwd_accel = clamp3d(ax_world * sy + az_world * cy, -18.0f, 18.0f);
    const float lat_accel = clamp3d(ax_world * cy - az_world * sy, -18.0f, 18.0f);
    const float h_speed = std::sqrt(vel_x * vel_x + vel_z * vel_z);

    // Landing impact squash into pelvis spring
    if (on_floor && !prev_on_floor_ && prev_vel_y_ < -3.0f) {
        const float impact = clamp3d((-prev_vel_y_ - 2.0f) * 0.14f, 0.0f, 1.4f);
        sp_pelvis_dy_.vel -= impact * 2.1f;
        sp_spine_pitch_.vel += impact * 1.4f;
    }
    prev_on_floor_ = on_floor;
    prev_vel_x_ = vel_x;
    prev_vel_y_ = vel_y;
    prev_vel_z_ = vel_z;

    // Ground slope contribution projected into character frame
    const float g_fwd = ground_nx * sy + ground_nz * cy;
    const float g_lat = ground_nx * cy - ground_nz * sy;
    const float slope_pitch = (on_floor && ground_ny > 0.4f) ? clamp3d(g_fwd * 0.18f, -0.14f, 0.14f) : 0.0f;
    const float slope_roll = (on_floor && ground_ny > 0.4f) ? clamp3d(-g_lat * 0.12f, -0.10f, 0.10f) : 0.0f;

    // Decay active stumble/impact response
    stumble_w_ = std::max(0.0f, stumble_w_ - step_dt * 1.85f);
    const float damp = std::exp(-step_dt * 6.5f);
    stumble_vx_ *= damp;
    stumble_vz_ *= damp;
    stumble_pitch_bias_ *= damp;
    stumble_roll_bias_ *= damp;

    // Water buoyancy & gentle wave bobbing (loco_state == 3 is SWIM)
    const float sub = clamp3d(submersion, 0.0f, 1.5f);
    water_bob_ = (sub > 0.05f) ? std::sin(time_acc_ * 2.4f) * 0.045f * std::min(1.0f, sub) : 0.0f;
    buoyancy_ay_ = (sub > 0.0f) ? (sub * 24.5f - vel_y * 4.2f) : 0.0f;

    // Procedural Euphoria targets per locomotion mode
    // loco_state: 0=GROUND, 1=CLIMB_HANG, 2=MANTLE, 3=SWIM, 4=MOUNTING, 5=RIDING
    float tgt_pelvis_dy = 0.0f;
    float tgt_sp_pitch = 0.0f;
    float tgt_sp_roll = 0.0f;
    float tgt_sp_yaw = 0.0f;
    float tgt_ch_pitch = 0.0f;
    float tgt_ch_roll = 0.0f;
    float tgt_hd_pitch = 0.0f;
    float tgt_hd_yaw = 0.0f;
    float tgt_arm_abd = 0.0f;
    float tgt_arm_l = 0.0f;
    float tgt_arm_r = 0.0f;

    if (loco_state == 0) {
        // GROUND / AIR: acceleration lean, corner banking, airborne balance flare
        tgt_sp_pitch = clamp3d(fwd_accel * 0.0085f + slope_pitch * 0.6f, -0.14f, 0.16f);
        tgt_sp_roll = clamp3d(-yaw_rate * clamp3d(h_speed / 7.5f, 0.0f, 1.0f) * 0.055f - lat_accel * 0.004f + slope_roll, -0.16f, 0.16f);
        tgt_sp_yaw = clamp3d(-yaw_rate * 0.045f, -0.12f, 0.12f);
        tgt_ch_pitch = clamp3d(fwd_accel * 0.006f, -0.10f, 0.12f);
        tgt_ch_roll = tgt_sp_roll * 0.55f;
        tgt_hd_pitch = -tgt_sp_pitch * 0.55f;
        tgt_hd_yaw = clamp3d(yaw_rate * 0.065f, -0.18f, 0.18f);

        if (!on_floor) {
            tgt_arm_abd = 0.0f;
            tgt_arm_l = 0.0f;
            tgt_arm_r = 0.0f;
        } else if (std::abs(dy_vel) > 1.5f) {
            tgt_pelvis_dy = clamp3d(-std::abs(dy_vel) * 0.01f, -0.05f, 0.0f);
        }
    } else if (loco_state == 1 || loco_state == 2) {
        // CLIMB_HANG / MANTLE: tight wall tension, steady gaze upward
        tgt_sp_pitch = (loco_state == 2) ? 0.06f : -0.04f;
        tgt_hd_pitch = (loco_state == 1) ? -0.12f : 0.04f;
        tgt_arm_abd = 0.0f;
    } else if (loco_state == 3) {
        // SWIM: gentle roll with steering + wave bob
        tgt_pelvis_dy = water_bob_;
        tgt_sp_roll = clamp3d(-yaw_rate * 0.05f, -0.14f, 0.14f);
        tgt_ch_roll = std::sin(time_acc_ * 2.1f) * 0.04f;
        tgt_hd_pitch = -0.06f + std::sin(time_acc_ * 2.4f + 0.5f) * 0.03f;
    } else if (loco_state == 5) {
        // RIDING: saddle counter-sway absorbing dragon stride & aerial banking
        tgt_sp_pitch = clamp3d(fwd_accel * 0.010f + (on_floor ? 0.0 : -vel_y * 0.020f), -0.18f, 0.22f);
        tgt_sp_roll = clamp3d(-yaw_rate * 0.085f, -0.22f, 0.22f);
        tgt_ch_pitch = tgt_sp_pitch * 0.65f;
        tgt_ch_roll = tgt_sp_roll * 0.55f;
        tgt_hd_pitch = -tgt_sp_pitch * 0.60f;
        tgt_hd_yaw = clamp3d(yaw_rate * 0.09f, -0.24f, 0.24f);
        tgt_pelvis_dy = on_floor ? (std::sin(time_acc_ * 8.5f) * 0.012f * clamp3d(h_speed / 5.0f, 0.0f, 1.0f)) : 0.0f;
    }

    // Layer active stumble/impact reaction sway on top of locomotion targets
    if (stumble_w_ > 0.01f) {
        const float wob = std::sin(time_acc_ * 14.0f) * stumble_w_;
        tgt_sp_pitch += stumble_pitch_bias_ + wob * 0.06f;
        tgt_sp_roll += stumble_roll_bias_ + std::cos(time_acc_ * 11.5f) * stumble_w_ * 0.08f;
        tgt_arm_abd += stumble_w_ * 0.16f;
        tgt_arm_l -= stumble_w_ * 0.20f;
        tgt_arm_r -= stumble_w_ * 0.16f;
    }

    sp_pelvis_dy_.step(tgt_pelvis_dy, 15.0f, 0.72f, step_dt);
    sp_spine_pitch_.step(tgt_sp_pitch, 12.0f, 0.80f, step_dt);
    sp_spine_roll_.step(tgt_sp_roll, 12.0f, 0.80f, step_dt);
    sp_spine_yaw_.step(tgt_sp_yaw, 11.0f, 0.82f, step_dt);
    sp_chest_pitch_.step(tgt_ch_pitch, 13.0f, 0.78f, step_dt);
    sp_chest_roll_.step(tgt_ch_roll, 13.0f, 0.78f, step_dt);
    sp_head_pitch_.step(tgt_hd_pitch, 14.0f, 0.85f, step_dt);
    sp_head_yaw_.step(tgt_hd_yaw, 14.0f, 0.85f, step_dt);
    sp_arm_abduct_.step(tgt_arm_abd, 11.0f, 0.78f, step_dt);
    sp_arm_l_pitch_.step(tgt_arm_l, 11.0f, 0.78f, step_dt);
    sp_arm_r_pitch_.step(tgt_arm_r, 11.0f, 0.78f, step_dt);
}

void RageEngine3D::get_pose_snapshot_3d(std::vector<float>& out) const {
    out.assign(kPoseSnapshotSize, 0.0f);
    out[0] = clamp3d(sp_pelvis_dy_.val, -0.14f, 0.14f);
    out[1] = clamp3d(sp_spine_pitch_.val, -0.42f, 0.42f);
    out[2] = clamp3d(sp_spine_roll_.val, -0.42f, 0.42f);
    out[3] = clamp3d(sp_spine_yaw_.val, -0.30f, 0.30f);
    out[4] = clamp3d(sp_chest_pitch_.val, -0.32f, 0.32f);
    out[5] = clamp3d(sp_chest_roll_.val, -0.32f, 0.32f);
    out[6] = clamp3d(sp_head_pitch_.val, -0.35f, 0.35f);
    out[7] = clamp3d(sp_head_yaw_.val, -0.40f, 0.40f);
    out[8] = clamp3d(sp_arm_abduct_.val, -0.20f, 0.38f);
    out[9] = clamp3d(sp_arm_l_pitch_.val, -0.45f, 0.45f);
    out[10] = clamp3d(sp_arm_r_pitch_.val, -0.45f, 0.45f);
    out[11] = clamp3d(buoyancy_ay_, -20.0f, 40.0f);
    out[12] = clamp3d(stumble_w_, 0.0f, 1.0f);
    out[13] = stumble_vx_;
    out[14] = stumble_vz_;
    out[15] = water_bob_;
}

} // namespace rage
