#include "rage_gdext.hpp"

#include <cstring>
#include <vector>

namespace rage {

static GdextApi g_api;

struct VariantBuf { alignas(8) uint8_t data[24]{}; };
struct StringBuf { alignas(8) uint8_t data[8]{}; };
struct StringNameBuf { alignas(8) uint8_t data[8]{}; };
struct PackedF32Buf { alignas(8) uint8_t data[16]{}; };

static int64_t arg_to_int(GDExtensionConstVariantPtr v) {
    const auto t = g_api.variant_get_type(v);
    if (t == GDEXTENSION_VARIANT_TYPE_INT) {
        int64_t out = 0;
        g_api.int_from_var(&out, const_cast<GDExtensionVariantPtr>(v));
        return out;
    }
    if (t == GDEXTENSION_VARIANT_TYPE_FLOAT) {
        double out = 0.0;
        g_api.float_from_var(&out, const_cast<GDExtensionVariantPtr>(v));
        return static_cast<int64_t>(out);
    }
    if (t == GDEXTENSION_VARIANT_TYPE_BOOL) {
        GDExtensionBool out = 0;
        g_api.bool_from_var(&out, const_cast<GDExtensionVariantPtr>(v));
        return out ? 1 : 0;
    }
    return 0;
}

static double arg_to_float(GDExtensionConstVariantPtr v) {
    const auto t = g_api.variant_get_type(v);
    if (t == GDEXTENSION_VARIANT_TYPE_FLOAT) {
        double out = 0.0;
        g_api.float_from_var(&out, const_cast<GDExtensionVariantPtr>(v));
        return out;
    }
    if (t == GDEXTENSION_VARIANT_TYPE_INT) {
        int64_t out = 0;
        g_api.int_from_var(&out, const_cast<GDExtensionVariantPtr>(v));
        return static_cast<double>(out);
    }
    return 0.0;
}

static bool arg_to_bool(GDExtensionConstVariantPtr v) {
    return arg_to_int(v) != 0;
}

static std::string arg_to_std_string(GDExtensionConstVariantPtr v) {
    if (g_api.variant_get_type(v) != GDEXTENSION_VARIANT_TYPE_STRING) return "";
    StringBuf s;
    g_api.string_from_var(s.data, const_cast<GDExtensionVariantPtr>(v));
    const GDExtensionInt len = g_api.str_to_utf8(s.data, nullptr, 0);
    std::string out(static_cast<size_t>(std::max<GDExtensionInt>(0, len)), '\0');
    if (len > 0) {
        g_api.str_to_utf8(s.data, out.data(), len);
    }
    g_api.str_dtor(s.data);
    return out;
}

static void ret_int(GDExtensionVariantPtr r_ret, int64_t v) {
    if (r_ret) g_api.var_from_int(r_ret, &v);
}

static void ret_float(GDExtensionVariantPtr r_ret, double v) {
    if (r_ret) g_api.var_from_float(r_ret, &v);
}

static void ret_string(GDExtensionVariantPtr r_ret, const char* txt) {
    if (!r_ret) return;
    StringBuf s;
    g_api.str_new_utf8(s.data, txt);
    g_api.var_from_string(r_ret, s.data);
    g_api.str_dtor(s.data);
}

static void ret_pf32(GDExtensionVariantPtr r_ret, const std::vector<float>& vec) {
    if (!r_ret) return;
    PackedF32Buf arr;
    g_api.pf32_ctor(arr.data, nullptr);
    const int64_t sz = static_cast<int64_t>(vec.size());
    if (sz > 0) {
        GDExtensionConstTypePtr rargs[1] = {&sz};
        int64_t err = 0;
        g_api.pf32_resize(arr.data, rargs, &err, 1);
        float* ptr = g_api.pf32_index(arr.data, 0);
        if (ptr) {
            std::memcpy(ptr, vec.data(), vec.size() * sizeof(float));
        }
    }
    g_api.var_from_pf32(r_ret, arr.data);
    g_api.pf32_dtor(arr.data);
}

static void read_pf32_arg(GDExtensionConstVariantPtr v, std::vector<float>& out) {
    out.clear();
    if (g_api.variant_get_type(v) != GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY) return;
    PackedF32Buf arr;
    g_api.pf32_from_var(arr.data, const_cast<GDExtensionVariantPtr>(v));
    int64_t sz = 0;
    g_api.pf32_size(arr.data, nullptr, &sz, 0);
    if (sz > 0) {
        const float* ptr = g_api.pf32_index_const(arr.data, 0);
        if (ptr) {
            out.assign(ptr, ptr + sz);
        }
    }
    g_api.pf32_dtor(arr.data);
}

void RageEngineCore::reset_world() {
    euphoria.clear();
    vehicles.clear();
    destruction.clear();
    mounted_chunks.clear();
    open_world_mode = false;
    env.open_world_mode = false;
    env.static_cols.clear();
    env.water_zones.clear();
    env.bridge_zones.clear();
    env.ledges.clear();
    brain.reset();
    current_region_id.clear();
}

void RageEngineCore::begin_region(const std::string& region_id, float bounds_w, float bounds_h) {
    open_world_mode = false;
    env.open_world_mode = false;
    mounted_chunks.clear();
    current_region_id = region_id;
    env.bounds_w = std::max(256.0f, bounds_w);
    env.bounds_h = std::max(256.0f, bounds_h);
    env.static_cols.clear();
    env.water_zones.clear();
    env.bridge_zones.clear();
    env.ledges.clear();
    euphoria.clear();
    vehicles.clear();
    destruction.clear();
    brain.clear_region_dynamic_state();
    brain.set_encounter_region(region_id, 0u);
}

void RageEngineCore::begin_open_world() {
    open_world_mode = true;
    env.open_world_mode = true;
    current_region_id.clear();
    mounted_chunks.clear();
    env.bounds_w = 100000.0f;
    env.bounds_h = 100000.0f;
    env.static_cols.clear();
    env.water_zones.clear();
    env.bridge_zones.clear();
    env.ledges.clear();
    euphoria.clear();
    vehicles.clear();
    destruction.clear();
    brain.clear_region_dynamic_state();
}

static void unpack_offset_rects(const float* data, int count_floats, float ox, float oy, std::vector<AABB2>& out) {
    out.clear();
    if (!data || count_floats < 4) return;
    const int n = count_floats / 4;
    out.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const float x = data[i * 4 + 0] + ox;
        const float y = data[i * 4 + 1] + oy;
        const float w = data[i * 4 + 2];
        const float h = data[i * 4 + 3];
        if (w > 1.0f && h > 1.0f) {
            out.push_back({x, y, x + w, y + h});
        }
    }
}

void RageEngineCore::mount_region_chunk(
    const std::string& region_id,
    float offset_x, float offset_y,
    const float* static_cols, int static_cols_count,
    const float* water_zones, int water_zones_count,
    const float* bridge_zones, int bridge_zones_count
) {
    open_world_mode = true;
    env.open_world_mode = true;
    ChunkEnvData chunk;
    unpack_offset_rects(static_cols, static_cols_count, offset_x, offset_y, chunk.static_cols);
    unpack_offset_rects(water_zones, water_zones_count, offset_x, offset_y, chunk.water_zones);
    unpack_offset_rects(bridge_zones, bridge_zones_count, offset_x, offset_y, chunk.bridge_zones);
    mounted_chunks[region_id] = std::move(chunk);
    rebuild_env_from_chunks();
}

void RageEngineCore::unmount_region_chunk(const std::string& region_id) {
    auto it = mounted_chunks.find(region_id);
    if (it == mounted_chunks.end()) return;
    mounted_chunks.erase(it);
    rebuild_env_from_chunks();
}

void RageEngineCore::rebuild_env_from_chunks() {
    size_t total_static = 0;
    size_t total_water = 0;
    size_t total_bridge = 0;
    for (const auto& kv : mounted_chunks) {
        total_static += kv.second.static_cols.size();
        total_water += kv.second.water_zones.size();
        total_bridge += kv.second.bridge_zones.size();
    }
    env.static_cols.clear();
    env.water_zones.clear();
    env.bridge_zones.clear();
    env.static_cols.reserve(total_static);
    env.water_zones.reserve(total_water);
    env.bridge_zones.reserve(total_bridge);
    for (const auto& kv : mounted_chunks) {
        const auto& c = kv.second;
        env.static_cols.insert(env.static_cols.end(), c.static_cols.begin(), c.static_cols.end());
        env.water_zones.insert(env.water_zones.end(), c.water_zones.begin(), c.water_zones.end());
        env.bridge_zones.insert(env.bridge_zones.end(), c.bridge_zones.begin(), c.bridge_zones.end());
    }
    env.build_ledges_from_water();
}

void RageEngineCore::sync_grounded_actors_bulk(const float* data, int count_floats) {
    if (!data || count_floats < 5) return;
    const int n = count_floats / 5;
    for (int i = 0; i < n; ++i) {
        const int32_t id = static_cast<int32_t>(std::lround(data[i * 5 + 0]));
        const float x = data[i * 5 + 1];
        const float y = data[i * 5 + 2];
        const float vx = data[i * 5 + 3];
        const float vy = data[i * 5 + 4];
        euphoria.sync_grounded_actor(id, x, y, vx, vy);
    }
}

void RageEngineCore::set_static_colliders(const float* data, int count_floats) {
    env.static_cols.clear();
    const int n = count_floats / 4;
    env.static_cols.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const float x = data[i * 4 + 0];
        const float y = data[i * 4 + 1];
        const float w = data[i * 4 + 2];
        const float h = data[i * 4 + 3];
        if (w > 1.0f && h > 1.0f) {
            env.static_cols.push_back({x, y, x + w, y + h});
        }
    }
    env.build_ledges_from_water();
}

void RageEngineCore::set_water_zones(const float* data, int count_floats) {
    env.water_zones.clear();
    const int n = count_floats / 4;
    env.water_zones.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const float x = data[i * 4 + 0];
        const float y = data[i * 4 + 1];
        const float w = data[i * 4 + 2];
        const float h = data[i * 4 + 3];
        if (w > 1.0f && h > 1.0f) {
            env.water_zones.push_back({x, y, x + w, y + h});
        }
    }
    env.build_ledges_from_water();
}

void RageEngineCore::set_bridge_zones(const float* data, int count_floats) {
    env.bridge_zones.clear();
    const int n = count_floats / 4;
    env.bridge_zones.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        const float x = data[i * 4 + 0];
        const float y = data[i * 4 + 1];
        const float w = data[i * 4 + 2];
        const float h = data[i * 4 + 3];
        if (w > 1.0f && h > 1.0f) {
            env.bridge_zones.push_back({x, y, x + w, y + h});
        }
    }
    env.build_ledges_from_water();
}

void RageEngineCore::step_simulation(float delta, float player_x, float player_y, float player_vx, float player_vy) {
    const float h = clampf(delta, 0.0f, 0.05f);
    if (h <= 0.0f) return;
    brain.step(h, player_x, player_y, player_vx, player_vy, env, euphoria, vehicles);
    vehicles.step(h, env, brain.wetness(), euphoria, destruction);
    destruction.step(h, env, brain.rain_intensity(), euphoria, vehicles);
    euphoria.step(h, env, brain.wetness());
}

// --- Method Wrappers ---

#define RAGE_CORE(inst) static_cast<RageEngineCore*>(inst)

static void m_get_version(void*, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    ret_string(r_ret, "wotb_rage_cpp_1.0");
}

static void m_reset_world(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr, GDExtensionCallError*) {
    RAGE_CORE(inst)->reset_world();
}

static void m_begin_region(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 3) return;
    RAGE_CORE(inst)->begin_region(arg_to_std_string(args[0]), static_cast<float>(arg_to_float(args[1])), static_cast<float>(arg_to_float(args[2])));
}

static void m_begin_open_world(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr, GDExtensionCallError*) {
    RAGE_CORE(inst)->begin_open_world();
}

static void m_mount_region_chunk(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 6) return;
    std::vector<float> sbuf, wbuf, bbuf;
    read_pf32_arg(args[3], sbuf);
    read_pf32_arg(args[4], wbuf);
    read_pf32_arg(args[5], bbuf);
    RAGE_CORE(inst)->mount_region_chunk(
        arg_to_std_string(args[0]),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        sbuf.data(), static_cast<int>(sbuf.size()),
        wbuf.data(), static_cast<int>(wbuf.size()),
        bbuf.data(), static_cast<int>(bbuf.size())
    );
}

static void m_unmount_region_chunk(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 1) return;
    RAGE_CORE(inst)->unmount_region_chunk(arg_to_std_string(args[0]));
}

static void m_sync_grounded_actors_bulk(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 1) return;
    std::vector<float> buf;
    read_pf32_arg(args[0], buf);
    RAGE_CORE(inst)->sync_grounded_actors_bulk(buf.data(), static_cast<int>(buf.size()));
}

static void m_set_static_colliders(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 1) return;
    std::vector<float> buf;
    read_pf32_arg(args[0], buf);
    RAGE_CORE(inst)->set_static_colliders(buf.data(), static_cast<int>(buf.size()));
}

static void m_set_water_zones(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 1) return;
    std::vector<float> buf;
    read_pf32_arg(args[0], buf);
    RAGE_CORE(inst)->set_water_zones(buf.data(), static_cast<int>(buf.size()));
}

static void m_set_bridge_zones(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 1) return;
    std::vector<float> buf;
    read_pf32_arg(args[0], buf);
    RAGE_CORE(inst)->set_bridge_zones(buf.data(), static_cast<int>(buf.size()));
}

static void m_spawn_actor(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 7) { ret_int(r_ret, -1); return; }
    const int32_t res = RAGE_CORE(inst)->euphoria.spawn_actor(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<int32_t>(arg_to_int(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<int32_t>(arg_to_int(args[6]))
    );
    ret_int(r_ret, res);
}

static void m_sync_grounded_actor(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 5) return;
    RAGE_CORE(inst)->euphoria.sync_grounded_actor(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4]))
    );
}

static void m_apply_actor_impulse(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 4) return;
    RAGE_CORE(inst)->euphoria.apply_impulse(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3]))
    );
}

static void m_apply_rope_tether_force(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 5) return;
    RAGE_CORE(inst)->euphoria.apply_rope_tether(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4]))
    );
}

static void m_spawn_vehicle(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 7) { ret_int(r_ret, -1); return; }
    const int32_t res = RAGE_CORE(inst)->vehicles.spawn_vehicle(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<int32_t>(arg_to_int(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<float>(arg_to_float(args[6]))
    );
    ret_int(r_ret, res);
}

static void m_set_vehicle_controls(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 5) return;
    RAGE_CORE(inst)->vehicles.set_controls(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<int32_t>(arg_to_int(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        arg_to_bool(args[4])
    );
}

static void m_get_nearest_vehicle(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 3) { ret_int(r_ret, -1); return; }
    ret_int(r_ret, RAGE_CORE(inst)->vehicles.get_nearest_vehicle(
        static_cast<float>(arg_to_float(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2]))
    ));
}

static void m_spawn_destructible(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 6) { ret_int(r_ret, -1); return; }
    ret_int(r_ret, RAGE_CORE(inst)->destruction.spawn_destructible(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<int32_t>(arg_to_int(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        arg_to_bool(args[5])
    ));
}

static void m_trigger_shockwave(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 5) { ret_int(r_ret, 0); return; }
    auto* c = RAGE_CORE(inst);
    ret_int(r_ret, c->destruction.trigger_shockwave(
        static_cast<float>(arg_to_float(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        arg_to_bool(args[4]),
        c->euphoria,
        c->vehicles
    ));
}

static void m_set_weather_and_time(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 2) return;
    RAGE_CORE(inst)->brain.set_weather_and_time(static_cast<int32_t>(arg_to_int(args[0])), static_cast<float>(arg_to_float(args[1])));
}

static void m_get_world_env_state(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    auto* c = RAGE_CORE(inst);
    std::vector<float> out = {
        c->brain.world_hour(),
        static_cast<float>(static_cast<int32_t>(c->brain.weather_kind())),
        c->brain.rain_intensity(),
        c->brain.wetness(),
        static_cast<float>(c->euphoria.count_active_ragdolls()),
        static_cast<float>(c->destruction.active_splinter_count()),
        static_cast<float>(c->destruction.active_fire_count()),
        static_cast<float>(c->brain.get_micro_schedule_slot()),
        static_cast<float>(c->brain.active_encounter_uid())
    };
    ret_pf32(r_ret, out);
}

static void m_prepare_border_transition(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 8) { ret_int(r_ret, 0); return; }
    auto* c = RAGE_CORE(inst);
    ret_int(r_ret, c->brain.prepare_border_transition(
        arg_to_std_string(args[0]),
        arg_to_std_string(args[1]),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<float>(arg_to_float(args[6])),
        static_cast<float>(arg_to_float(args[7])),
        c->euphoria,
        c->vehicles
    ));
}

static void m_consume_border_transfers(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->brain.consume_border_transfers(out);
    ret_pf32(r_ret, out);
}

static void m_step_simulation(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 5) return;
    RAGE_CORE(inst)->step_simulation(
        static_cast<float>(arg_to_float(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4]))
    );
}

static void m_get_actors_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->euphoria.pack_snapshot(out);
    ret_pf32(r_ret, out);
}

static void m_get_vehicles_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->vehicles.pack_snapshot(out);
    ret_pf32(r_ret, out);
}

static void m_get_destructibles_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->destruction.pack_props_snapshot(out);
    ret_pf32(r_ret, out);
}

static void m_get_splinters_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->destruction.pack_splinters_snapshot(out);
    ret_pf32(r_ret, out);
}

static void m_get_detached_parts_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->vehicles.pack_detached_parts(out);
    ret_pf32(r_ret, out);
}

static void m_get_fire_zones_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->destruction.pack_fires_snapshot(out);
    ret_pf32(r_ret, out);
}

static void m_consume_impact_event(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    ret_float(r_ret, static_cast<double>(RAGE_CORE(inst)->vehicles.consume_last_impact_mag()));
}

static void m_damage_vehicle_part(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 2) return;
    auto* c = RAGE_CORE(inst);
    c->vehicles.damage_vehicle_part(static_cast<int32_t>(arg_to_int(args[0])), static_cast<uint32_t>(arg_to_int(args[1])), c->destruction);
}

static void m_whistle_horse(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 2) { ret_int(r_ret, -1); return; }
    ret_int(r_ret, RAGE_CORE(inst)->vehicles.whistle_horse(
        static_cast<float>(arg_to_float(args[0])),
        static_cast<float>(arg_to_float(args[1]))
    ));
}

static void m_set_horse_hitched(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 2) return;
    RAGE_CORE(inst)->vehicles.set_horse_hitched(
        static_cast<int32_t>(arg_to_int(args[0])),
        arg_to_bool(args[1])
    );
}

static void m_trigger_horse_kick(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 1) { ret_int(r_ret, 0); return; }
    auto* c = RAGE_CORE(inst);
    const float ax = (argc >= 3) ? static_cast<float>(arg_to_float(args[1])) : 0.0f;
    const float ay = (argc >= 3) ? static_cast<float>(arg_to_float(args[2])) : 0.0f;
    ret_int(r_ret, c->vehicles.trigger_horse_kick(
        static_cast<int32_t>(arg_to_int(args[0])),
        ax,
        ay,
        c->euphoria,
        c->destruction
    ) ? 1 : 0);
}

static void m_apply_directional_gust(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 7) { ret_int(r_ret, 0); return; }
    auto* c = RAGE_CORE(inst);
    ret_int(r_ret, c->destruction.apply_directional_gust(
        static_cast<float>(arg_to_float(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<float>(arg_to_float(args[6])),
        c->euphoria,
        c->vehicles
    ));
}

static void m_set_actor_carried(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 8) return;
    RAGE_CORE(inst)->euphoria.set_actor_carried(
        static_cast<int32_t>(arg_to_int(args[0])),
        arg_to_bool(args[1]),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<float>(arg_to_float(args[6])),
        static_cast<float>(arg_to_float(args[7]))
    );
}

static void m_set_vehicle_airlifted(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 8) return;
    auto* c = RAGE_CORE(inst);
    c->vehicles.set_vehicle_airlifted(
        static_cast<int32_t>(arg_to_int(args[0])),
        arg_to_bool(args[1]),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<float>(arg_to_float(args[6])),
        static_cast<float>(arg_to_float(args[7])),
        c->destruction,
        c->euphoria
    );
}

static void m_emit_acoustic_event(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 5) return;
    auto* c = RAGE_CORE(inst);
    c->brain.emit_acoustic_event(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        &c->vehicles
    );
}

static void m_register_social_actor(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 3) return;
    RAGE_CORE(inst)->brain.register_social_actor(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<int32_t>(arg_to_int(args[1])),
        static_cast<float>(arg_to_float(args[2]))
    );
}

static void m_record_social_action(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 4) return;
    RAGE_CORE(inst)->brain.record_social_action(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<int32_t>(arg_to_int(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<uint32_t>(arg_to_int(args[3]))
    );
}

static void m_propagate_gossip(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 2) { ret_int(r_ret, 0); return; }
    auto* c = RAGE_CORE(inst);
    ret_int(r_ret, c->brain.propagate_gossip(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        c->euphoria
    ));
}

static void m_get_social_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->brain.pack_social_snapshot(out);
    ret_pf32(r_ret, out);
}

static void m_set_encounter_region(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 2) return;
    RAGE_CORE(inst)->brain.set_encounter_region(
        arg_to_std_string(args[0]),
        static_cast<uint32_t>(arg_to_int(args[1]))
    );
}

static void m_force_trigger_encounter(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 3) { ret_int(r_ret, 0); return; }
    ret_int(r_ret, RAGE_CORE(inst)->brain.force_trigger_encounter(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2]))
    ));
}

static void m_resolve_encounter(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 2) { ret_int(r_ret, 0); return; }
    ret_int(r_ret, RAGE_CORE(inst)->brain.resolve_encounter(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<int32_t>(arg_to_int(args[1]))
    ) ? 1 : 0);
}

static void m_get_active_encounter_snapshot(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_CORE(inst)->brain.pack_active_encounter_snapshot(out);
    ret_pf32(r_ret, out);
}

// --- Class Lifecycle & Registration ---

static GDExtensionObjectPtr rage_create_instance(void*) {
    GDExtensionObjectPtr obj = g_api.classdb_construct_object(g_api.sn_parent_name);
    auto* core = new RageEngineCore();
    g_api.object_set_instance(obj, g_api.sn_class_name, core);
    return obj;
}

static void rage_free_instance(void*, GDExtensionClassInstancePtr p_instance) {
    delete static_cast<RageEngineCore*>(p_instance);
}

static void rage3d_free_instance(void*, GDExtensionClassInstancePtr p_instance) {
    delete static_cast<RageEngine3D*>(p_instance);
}

static GDExtensionObjectPtr rage3d_create_instance(void*) {
    GDExtensionObjectPtr obj = g_api.classdb_construct_object(g_api.sn_parent_name);
    auto* core3d = new RageEngine3D();
    g_api.object_set_instance(obj, g_api.sn_class_name_3d, core3d);
    return obj;
}

#define RAGE_3D(inst) static_cast<RageEngine3D*>(inst)

static void m3d_get_engine_info(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    ret_string(r_ret, RAGE_3D(inst)->get_engine_info_3d());
}

static void m3d_reset(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr, GDExtensionCallError*) {
    RAGE_3D(inst)->reset();
}

static void m3d_clear_ledges(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr, GDExtensionCallError*) {
    RAGE_3D(inst)->clear_ledges();
}

static void m3d_get_ledge_count(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    ret_int(r_ret, RAGE_3D(inst)->get_ledge_count());
}

static void m3d_register_ledge_line(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    if (argc < 12) { ret_int(r_ret, 0); return; }
    ret_int(r_ret, RAGE_3D(inst)->register_ledge_line(
        static_cast<int32_t>(arg_to_int(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<float>(arg_to_float(args[6])),
        static_cast<float>(arg_to_float(args[7])),
        static_cast<float>(arg_to_float(args[8])),
        static_cast<float>(arg_to_float(args[9])),
        static_cast<float>(arg_to_float(args[10])),
        static_cast<int32_t>(arg_to_int(args[11]))
    ));
}

static void m3d_find_best_ledge(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    if (argc >= 9) {
        RAGE_3D(inst)->find_best_ledge(
            static_cast<float>(arg_to_float(args[0])),
            static_cast<float>(arg_to_float(args[1])),
            static_cast<float>(arg_to_float(args[2])),
            static_cast<float>(arg_to_float(args[3])),
            static_cast<float>(arg_to_float(args[4])),
            static_cast<int32_t>(arg_to_int(args[5])),
            static_cast<float>(arg_to_float(args[6])),
            static_cast<float>(arg_to_float(args[7])),
            static_cast<float>(arg_to_float(args[8])),
            out
        );
    }
    ret_pf32(r_ret, out);
}

static void m3d_evaluate_ledge_at(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    if (argc >= 2) {
        RAGE_3D(inst)->evaluate_ledge_at(
            static_cast<int32_t>(arg_to_int(args[0])),
            static_cast<float>(arg_to_float(args[1])),
            out
        );
    }
    ret_pf32(r_ret, out);
}

static void m3d_solve_two_bone_ik_3d(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    if (argc >= 11) {
        RAGE_3D(inst)->solve_two_bone_ik_3d(
            static_cast<float>(arg_to_float(args[0])),
            static_cast<float>(arg_to_float(args[1])),
            static_cast<float>(arg_to_float(args[2])),
            static_cast<float>(arg_to_float(args[3])),
            static_cast<float>(arg_to_float(args[4])),
            static_cast<float>(arg_to_float(args[5])),
            static_cast<float>(arg_to_float(args[6])),
            static_cast<float>(arg_to_float(args[7])),
            static_cast<float>(arg_to_float(args[8])),
            static_cast<float>(arg_to_float(args[9])),
            static_cast<float>(arg_to_float(args[10])),
            out
        );
    }
    ret_pf32(r_ret, out);
}

static void m3d_apply_player_impact(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 4) return;
    RAGE_3D(inst)->apply_player_impact(
        static_cast<float>(arg_to_float(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3]))
    );
}

static void m3d_step_euphoria_3d(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr* args, GDExtensionInt argc, GDExtensionVariantPtr, GDExtensionCallError*) {
    if (argc < 15) return;
    RAGE_3D(inst)->step_euphoria_3d(
        static_cast<float>(arg_to_float(args[0])),
        static_cast<float>(arg_to_float(args[1])),
        static_cast<float>(arg_to_float(args[2])),
        static_cast<float>(arg_to_float(args[3])),
        static_cast<float>(arg_to_float(args[4])),
        static_cast<float>(arg_to_float(args[5])),
        static_cast<float>(arg_to_float(args[6])),
        static_cast<float>(arg_to_float(args[7])),
        static_cast<float>(arg_to_float(args[8])),
        arg_to_bool(args[9]),
        static_cast<float>(arg_to_float(args[10])),
        static_cast<float>(arg_to_float(args[11])),
        static_cast<float>(arg_to_float(args[12])),
        static_cast<float>(arg_to_float(args[13])),
        static_cast<int32_t>(arg_to_int(args[14]))
    );
}

static void m3d_get_pose_snapshot_3d(void*, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr*, GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError*) {
    std::vector<float> out;
    RAGE_3D(inst)->get_pose_snapshot_3d(out);
    ret_pf32(r_ret, out);
}

static void reg_method_for_class(uint8_t* sn_cls, const char* name, GDExtensionClassMethodCall call_fn, GDExtensionVariantType ret_t, const std::vector<std::pair<const char*, GDExtensionVariantType>>& args) {
    StringNameBuf sn_method;
    g_api.sn_new_utf8(sn_method.data, name);

    StringNameBuf sn_empty;
    g_api.sn_new_utf8(sn_empty.data, "");
    StringBuf s_empty;
    g_api.str_new_utf8(s_empty.data, "");

    std::vector<StringNameBuf> arg_names(args.size());
    std::vector<GDExtensionPropertyInfo> arg_infos(args.size());
    std::vector<GDExtensionClassMethodArgumentMetadata> arg_meta(args.size(), GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE);
    for (size_t i = 0; i < args.size(); ++i) {
        g_api.sn_new_utf8(arg_names[i].data, args[i].first);
        arg_infos[i] = {};
        arg_infos[i].type = args[i].second;
        arg_infos[i].name = arg_names[i].data;
        arg_infos[i].class_name = sn_empty.data;
        arg_infos[i].hint = 0;
        arg_infos[i].hint_string = s_empty.data;
        arg_infos[i].usage = 6;
    }

    GDExtensionPropertyInfo ret_info{};
    ret_info.type = ret_t;
    ret_info.name = sn_empty.data;
    ret_info.class_name = sn_empty.data;
    ret_info.hint = 0;
    ret_info.hint_string = s_empty.data;
    ret_info.usage = 6;

    GDExtensionClassMethodInfo mi{};
    mi.name = sn_method.data;
    mi.method_userdata = nullptr;
    mi.call_func = call_fn;
    mi.ptrcall_func = nullptr;
    mi.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT;
    mi.has_return_value = (ret_t != GDEXTENSION_VARIANT_TYPE_NIL) ? 1 : 0;
    mi.return_value_info = (ret_t != GDEXTENSION_VARIANT_TYPE_NIL) ? &ret_info : nullptr;
    mi.return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
    mi.argument_count = static_cast<uint32_t>(args.size());
    mi.arguments_info = arg_infos.empty() ? nullptr : arg_infos.data();
    mi.arguments_metadata = arg_meta.empty() ? nullptr : arg_meta.data();

    g_api.classdb_register_method(g_api.library, sn_cls, &mi);

    for (auto& an : arg_names) g_api.sn_dtor(an.data);
    g_api.sn_dtor(sn_method.data);
    g_api.sn_dtor(sn_empty.data);
    g_api.str_dtor(s_empty.data);
}

static void reg_method(const char* name, GDExtensionClassMethodCall call_fn, GDExtensionVariantType ret_t, const std::vector<std::pair<const char*, GDExtensionVariantType>>& args) {
    reg_method_for_class(g_api.sn_class_name, name, call_fn, ret_t, args);
}

static void reg_method_3d(const char* name, GDExtensionClassMethodCall call_fn, GDExtensionVariantType ret_t, const std::vector<std::pair<const char*, GDExtensionVariantType>>& args) {
    reg_method_for_class(g_api.sn_class_name_3d, name, call_fn, ret_t, args);
}

static void initialize_rage(void*, GDExtensionInitializationLevel p_level) {
    if (p_level != GDEXTENSION_INITIALIZATION_SCENE) return;

    g_api.sn_new_utf8(g_api.sn_class_name, "RageEngineCore");
    g_api.sn_new_utf8(g_api.sn_parent_name, "RefCounted");
    g_api.names_initialized = true;

    GDExtensionClassCreationInfo3 cinfo{};
    cinfo.is_exposed = 1;
    cinfo.create_instance_func = &rage_create_instance;
    cinfo.free_instance_func = &rage_free_instance;
    g_api.classdb_register_class3(g_api.library, g_api.sn_class_name, g_api.sn_parent_name, &cinfo);

    reg_method("get_version", &m_get_version, GDEXTENSION_VARIANT_TYPE_STRING, {});
    reg_method("reset_world", &m_reset_world, GDEXTENSION_VARIANT_TYPE_NIL, {});
    reg_method("begin_region", &m_begin_region, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"region_id", GDEXTENSION_VARIANT_TYPE_STRING},
        {"bounds_w", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"bounds_h", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("begin_open_world", &m_begin_open_world, GDEXTENSION_VARIANT_TYPE_NIL, {});
    reg_method("mount_region_chunk", &m_mount_region_chunk, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"region_id", GDEXTENSION_VARIANT_TYPE_STRING},
        {"offset_x", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"offset_y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"static_cols", GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY},
        {"water_zones", GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY},
        {"bridge_zones", GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY}
    });
    reg_method("unmount_region_chunk", &m_unmount_region_chunk, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"region_id", GDEXTENSION_VARIANT_TYPE_STRING}
    });
    reg_method("sync_grounded_actors_bulk", &m_sync_grounded_actors_bulk, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"buf", GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY}
    });
    reg_method("set_static_colliders", &m_set_static_colliders, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"rects_xywh", GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY}
    });
    reg_method("set_water_zones", &m_set_water_zones, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"rects_xywh", GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY}
    });
    reg_method("set_bridge_zones", &m_set_bridge_zones, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"rects_xywh", GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY}
    });
    reg_method("spawn_actor", &m_spawn_actor, GDEXTENSION_VARIANT_TYPE_INT, {
        {"id", GDEXTENSION_VARIANT_TYPE_INT}, {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"faction", GDEXTENSION_VARIANT_TYPE_INT}, {"courage", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"mass", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"hp", GDEXTENSION_VARIANT_TYPE_INT}
    });
    reg_method("sync_grounded_actor", &m_sync_grounded_actor, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"id", GDEXTENSION_VARIANT_TYPE_INT}, {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"vx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"vy", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("apply_actor_impulse", &m_apply_actor_impulse, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"id", GDEXTENSION_VARIANT_TYPE_INT}, {"ix", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"iy", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"iz", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("apply_rope_tether_force", &m_apply_rope_tether_force, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"actor_id", GDEXTENSION_VARIANT_TYPE_INT}, {"anchor_x", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"anchor_y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"max_len", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"pull_strength", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("spawn_vehicle", &m_spawn_vehicle, GDEXTENSION_VARIANT_TYPE_INT, {
        {"id", GDEXTENSION_VARIANT_TYPE_INT}, {"kind", GDEXTENSION_VARIANT_TYPE_INT},
        {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"heading", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"hx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"hy", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("set_vehicle_controls", &m_set_vehicle_controls, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"id", GDEXTENSION_VARIANT_TYPE_INT}, {"driver_id", GDEXTENSION_VARIANT_TYPE_INT},
        {"throttle", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"steer", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"handbrake", GDEXTENSION_VARIANT_TYPE_BOOL}
    });
    reg_method("get_nearest_vehicle", &m_get_nearest_vehicle, GDEXTENSION_VARIANT_TYPE_INT, {
        {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"max_dist", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("spawn_destructible", &m_spawn_destructible, GDEXTENSION_VARIANT_TYPE_INT, {
        {"id", GDEXTENSION_VARIANT_TYPE_INT}, {"mat_kind", GDEXTENSION_VARIANT_TYPE_INT},
        {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"yield_impulse", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"explosive", GDEXTENSION_VARIANT_TYPE_BOOL}
    });
    reg_method("trigger_shockwave", &m_trigger_shockwave, GDEXTENSION_VARIANT_TYPE_INT, {
        {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"radius", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"impulse", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"ignite", GDEXTENSION_VARIANT_TYPE_BOOL}
    });
    reg_method("set_weather_and_time", &m_set_weather_and_time, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"weather_kind", GDEXTENSION_VARIANT_TYPE_INT}, {"hour", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("get_world_env_state", &m_get_world_env_state, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("prepare_border_transition", &m_prepare_border_transition, GDEXTENSION_VARIANT_TYPE_INT, {
        {"from_region", GDEXTENSION_VARIANT_TYPE_STRING}, {"to_region", GDEXTENSION_VARIANT_TYPE_STRING},
        {"player_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"player_y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"spawn_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"spawn_y", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"dir_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"dir_y", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("consume_border_transfers", &m_consume_border_transfers, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("step_simulation", &m_step_simulation, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"delta", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"player_x", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"player_y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"player_vx", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"player_vy", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("get_actors_snapshot", &m_get_actors_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("get_vehicles_snapshot", &m_get_vehicles_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("get_destructibles_snapshot", &m_get_destructibles_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("get_splinters_snapshot", &m_get_splinters_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("get_detached_parts_snapshot", &m_get_detached_parts_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("get_fire_zones_snapshot", &m_get_fire_zones_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("consume_impact_event", &m_consume_impact_event, GDEXTENSION_VARIANT_TYPE_FLOAT, {});
    reg_method("damage_vehicle_part", &m_damage_vehicle_part, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"veh_id", GDEXTENSION_VARIANT_TYPE_INT}, {"part_bit", GDEXTENSION_VARIANT_TYPE_INT}
    });
    reg_method("whistle_horse", &m_whistle_horse, GDEXTENSION_VARIANT_TYPE_INT, {
        {"tx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"ty", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("set_horse_hitched", &m_set_horse_hitched, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"veh_id", GDEXTENSION_VARIANT_TYPE_INT}, {"hitched", GDEXTENSION_VARIANT_TYPE_BOOL}
    });
    reg_method("trigger_horse_kick", &m_trigger_horse_kick, GDEXTENSION_VARIANT_TYPE_INT, {
        {"veh_id", GDEXTENSION_VARIANT_TYPE_INT},
        {"aim_x", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"aim_y", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("apply_directional_gust", &m_apply_directional_gust, GDEXTENSION_VARIANT_TYPE_INT, {
        {"ox", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"oy", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"dx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"dy", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"range", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"cone_cos", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"impulse", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("set_actor_carried", &m_set_actor_carried, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"actor_id", GDEXTENSION_VARIANT_TYPE_INT}, {"active", GDEXTENSION_VARIANT_TYPE_BOOL},
        {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"vx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"vy", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"vz", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("set_vehicle_airlifted", &m_set_vehicle_airlifted, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"veh_id", GDEXTENSION_VARIANT_TYPE_INT}, {"active", GDEXTENSION_VARIANT_TYPE_BOOL},
        {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"heading", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"vx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"vy", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("emit_acoustic_event", &m_emit_acoustic_event, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"kind", GDEXTENSION_VARIANT_TYPE_INT}, {"x", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"radius", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"intensity", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("register_social_actor", &m_register_social_actor, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"actor_id", GDEXTENSION_VARIANT_TYPE_INT}, {"faction", GDEXTENSION_VARIANT_TYPE_INT},
        {"base_mood", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("record_social_action", &m_record_social_action, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"actor_id", GDEXTENSION_VARIANT_TYPE_INT}, {"action_kind", GDEXTENSION_VARIANT_TYPE_INT},
        {"delta_mood", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"mem_bit", GDEXTENSION_VARIANT_TYPE_INT}
    });
    reg_method("propagate_gossip", &m_propagate_gossip, GDEXTENSION_VARIANT_TYPE_INT, {
        {"from_actor_id", GDEXTENSION_VARIANT_TYPE_INT}, {"radius", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("get_social_snapshot", &m_get_social_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
    reg_method("set_encounter_region", &m_set_encounter_region, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"region_id", GDEXTENSION_VARIANT_TYPE_STRING}, {"biome_mask", GDEXTENSION_VARIANT_TYPE_INT}
    });
    reg_method("force_trigger_encounter", &m_force_trigger_encounter, GDEXTENSION_VARIANT_TYPE_INT, {
        {"kind", GDEXTENSION_VARIANT_TYPE_INT}, {"x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"y", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method("resolve_encounter", &m_resolve_encounter, GDEXTENSION_VARIANT_TYPE_INT, {
        {"uid", GDEXTENSION_VARIANT_TYPE_INT}, {"outcome_state", GDEXTENSION_VARIANT_TYPE_INT}
    });
    reg_method("get_active_encounter_snapshot", &m_get_active_encounter_snapshot, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});

    // --- Register dedicated 3D RAGE Engine class (`RageEngine3D`) ---
    g_api.sn_new_utf8(g_api.sn_class_name_3d, "RageEngine3D");
    GDExtensionClassCreationInfo3 cinfo3d{};
    cinfo3d.is_exposed = 1;
    cinfo3d.create_instance_func = &rage3d_create_instance;
    cinfo3d.free_instance_func = &rage3d_free_instance;
    g_api.classdb_register_class3(g_api.library, g_api.sn_class_name_3d, g_api.sn_parent_name, &cinfo3d);

    reg_method_3d("get_engine_info_3d", &m3d_get_engine_info, GDEXTENSION_VARIANT_TYPE_STRING, {});
    reg_method_3d("reset", &m3d_reset, GDEXTENSION_VARIANT_TYPE_NIL, {});
    reg_method_3d("clear_ledges", &m3d_clear_ledges, GDEXTENSION_VARIANT_TYPE_NIL, {});
    reg_method_3d("get_ledge_count", &m3d_get_ledge_count, GDEXTENSION_VARIANT_TYPE_INT, {});
    reg_method_3d("register_ledge_line", &m3d_register_ledge_line, GDEXTENSION_VARIANT_TYPE_INT, {
        {"id", GDEXTENSION_VARIANT_TYPE_INT},
        {"ax", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"ay", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"az", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"bx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"by", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"bz", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"nx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"ny", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"nz", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"top_depth", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"kind", GDEXTENSION_VARIANT_TYPE_INT}
    });
    reg_method_3d("find_best_ledge", &m3d_find_best_ledge, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {
        {"px", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"py", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"pz", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"fwd_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"fwd_z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"mode", GDEXTENSION_VARIANT_TYPE_INT},
        {"min_h", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"max_h", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"max_dist", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method_3d("evaluate_ledge_at", &m3d_evaluate_ledge_at, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {
        {"ledge_id", GDEXTENSION_VARIANT_TYPE_INT}, {"t_param", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method_3d("solve_two_bone_ik_3d", &m3d_solve_two_bone_ik_3d, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {
        {"sh_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"sh_y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"sh_z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"tgt_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"tgt_y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"tgt_z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"pole_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"pole_y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"pole_z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"len_upper", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"len_lower", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method_3d("apply_player_impact", &m3d_apply_player_impact, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"ix", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"iy", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"iz", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"severity", GDEXTENSION_VARIANT_TYPE_FLOAT}
    });
    reg_method_3d("step_euphoria_3d", &m3d_step_euphoria_3d, GDEXTENSION_VARIANT_TYPE_NIL, {
        {"dt", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"pos_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"pos_y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"pos_z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"vel_x", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"vel_y", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"vel_z", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"yaw", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"yaw_rate", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"on_floor", GDEXTENSION_VARIANT_TYPE_BOOL},
        {"ground_nx", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"ground_ny", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"ground_nz", GDEXTENSION_VARIANT_TYPE_FLOAT},
        {"submersion", GDEXTENSION_VARIANT_TYPE_FLOAT}, {"loco_state", GDEXTENSION_VARIANT_TYPE_INT}
    });
    reg_method_3d("get_pose_snapshot_3d", &m3d_get_pose_snapshot_3d, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, {});
}

static void deinitialize_rage(void*, GDExtensionInitializationLevel p_level) {
    if (p_level != GDEXTENSION_INITIALIZATION_SCENE) return;
    if (g_api.names_initialized) {
        g_api.classdb_unregister_class(g_api.library, g_api.sn_class_name_3d);
        g_api.sn_dtor(g_api.sn_class_name_3d);
        g_api.classdb_unregister_class(g_api.library, g_api.sn_class_name);
        g_api.sn_dtor(g_api.sn_class_name);
        g_api.sn_dtor(g_api.sn_parent_name);
        g_api.names_initialized = false;
    }
}

} // namespace rage

extern "C" {

#ifdef _WIN32
__declspec(dllexport)
#endif
GDExtensionBool wotb_rage_library_init(
    GDExtensionInterfaceGetProcAddress p_get_proc_address,
    GDExtensionClassLibraryPtr p_library,
    GDExtensionInitialization* r_initialization
) {
    using namespace rage;
    g_api.library = p_library;
    g_api.get_proc = p_get_proc_address;

    auto gp = [&](const char* name) { return p_get_proc_address(name); };

    g_api.classdb_construct_object = reinterpret_cast<GDExtensionInterfaceClassdbConstructObject>(gp("classdb_construct_object"));
    g_api.classdb_register_class3 = reinterpret_cast<GDExtensionInterfaceClassdbRegisterExtensionClass3>(gp("classdb_register_extension_class3"));
    g_api.classdb_register_method = reinterpret_cast<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>(gp("classdb_register_extension_class_method"));
    g_api.classdb_unregister_class = reinterpret_cast<GDExtensionInterfaceClassdbUnregisterExtensionClass>(gp("classdb_unregister_extension_class"));
    g_api.object_set_instance = reinterpret_cast<GDExtensionInterfaceObjectSetInstance>(gp("object_set_instance"));

    g_api.variant_get_type = reinterpret_cast<GDExtensionInterfaceVariantGetType>(gp("variant_get_type"));
    g_api.variant_destroy = reinterpret_cast<GDExtensionInterfaceVariantDestroy>(gp("variant_destroy"));
    g_api.get_var_from_type = reinterpret_cast<GDExtensionInterfaceGetVariantFromTypeConstructor>(gp("get_variant_from_type_constructor"));
    g_api.get_type_from_var = reinterpret_cast<GDExtensionInterfaceGetVariantToTypeConstructor>(gp("get_variant_to_type_constructor"));
    g_api.var_get_ptr_ctor = reinterpret_cast<GDExtensionInterfaceVariantGetPtrConstructor>(gp("variant_get_ptr_constructor"));
    g_api.var_get_ptr_dtor = reinterpret_cast<GDExtensionInterfaceVariantGetPtrDestructor>(gp("variant_get_ptr_destructor"));
    g_api.var_get_ptr_builtin = reinterpret_cast<GDExtensionInterfaceVariantGetPtrBuiltinMethod>(gp("variant_get_ptr_builtin_method"));

    g_api.sn_new_utf8 = reinterpret_cast<GDExtensionInterfaceStringNameNewWithUtf8Chars>(gp("string_name_new_with_utf8_chars"));
    g_api.str_new_utf8 = reinterpret_cast<GDExtensionInterfaceStringNewWithUtf8Chars>(gp("string_new_with_utf8_chars"));
    g_api.str_to_utf8 = reinterpret_cast<GDExtensionInterfaceStringToUtf8Chars>(gp("string_to_utf8_chars"));

    g_api.pf32_index = reinterpret_cast<GDExtensionInterfacePackedFloat32ArrayOperatorIndex>(gp("packed_float32_array_operator_index"));
    g_api.pf32_index_const = reinterpret_cast<GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst>(gp("packed_float32_array_operator_index_const"));

    g_api.pf32_ctor = g_api.var_get_ptr_ctor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, 0);
    g_api.pf32_dtor = g_api.var_get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);
    g_api.sn_dtor = g_api.var_get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    g_api.str_dtor = g_api.var_get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_STRING);

    StringNameBuf sn_resize, sn_size;
    g_api.sn_new_utf8(sn_resize.data, "resize");
    g_api.sn_new_utf8(sn_size.data, "size");
    g_api.pf32_resize = g_api.var_get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, sn_resize.data, 848867239);
    g_api.pf32_size = g_api.var_get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, sn_size.data, 3173160232);
    g_api.sn_dtor(sn_resize.data);
    g_api.sn_dtor(sn_size.data);

    g_api.var_from_bool = g_api.get_var_from_type(GDEXTENSION_VARIANT_TYPE_BOOL);
    g_api.var_from_int = g_api.get_var_from_type(GDEXTENSION_VARIANT_TYPE_INT);
    g_api.var_from_float = g_api.get_var_from_type(GDEXTENSION_VARIANT_TYPE_FLOAT);
    g_api.var_from_string = g_api.get_var_from_type(GDEXTENSION_VARIANT_TYPE_STRING);
    g_api.var_from_pf32 = g_api.get_var_from_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);

    g_api.bool_from_var = g_api.get_type_from_var(GDEXTENSION_VARIANT_TYPE_BOOL);
    g_api.int_from_var = g_api.get_type_from_var(GDEXTENSION_VARIANT_TYPE_INT);
    g_api.float_from_var = g_api.get_type_from_var(GDEXTENSION_VARIANT_TYPE_FLOAT);
    g_api.string_from_var = g_api.get_type_from_var(GDEXTENSION_VARIANT_TYPE_STRING);
    g_api.pf32_from_var = g_api.get_type_from_var(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);

    r_initialization->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    r_initialization->userdata = nullptr;
    r_initialization->initialize = &initialize_rage;
    r_initialization->deinitialize = &deinitialize_rage;
    return 1;
}

} // extern "C"
