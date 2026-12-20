#pragma once

#include "gdextension_interface.h"
#include "rage3d_engine.hpp"
#include "rage_destruction.hpp"
#include "rage_euphoria.hpp"
#include "rage_types.hpp"
#include "rage_vehicles.hpp"
#include "rage_world_brain.hpp"

#include <cstdint>
#include <string>
#include <unordered_map>
#include <vector>

namespace rage {

struct GdextApi {
    GDExtensionClassLibraryPtr library = nullptr;
    GDExtensionInterfaceGetProcAddress get_proc = nullptr;

    GDExtensionInterfaceClassdbConstructObject classdb_construct_object = nullptr;
    GDExtensionInterfaceClassdbRegisterExtensionClass3 classdb_register_class3 = nullptr;
    GDExtensionInterfaceClassdbRegisterExtensionClassMethod classdb_register_method = nullptr;
    GDExtensionInterfaceClassdbUnregisterExtensionClass classdb_unregister_class = nullptr;
    GDExtensionInterfaceObjectSetInstance object_set_instance = nullptr;

    GDExtensionInterfaceVariantGetType variant_get_type = nullptr;
    GDExtensionInterfaceVariantDestroy variant_destroy = nullptr;
    GDExtensionInterfaceGetVariantFromTypeConstructor get_var_from_type = nullptr;
    GDExtensionInterfaceGetVariantToTypeConstructor get_type_from_var = nullptr;
    GDExtensionInterfaceVariantGetPtrConstructor var_get_ptr_ctor = nullptr;
    GDExtensionInterfaceVariantGetPtrDestructor var_get_ptr_dtor = nullptr;
    GDExtensionInterfaceVariantGetPtrBuiltinMethod var_get_ptr_builtin = nullptr;

    GDExtensionInterfaceStringNameNewWithUtf8Chars sn_new_utf8 = nullptr;
    GDExtensionInterfaceStringNewWithUtf8Chars str_new_utf8 = nullptr;
    GDExtensionInterfaceStringToUtf8Chars str_to_utf8 = nullptr;

    GDExtensionInterfacePackedFloat32ArrayOperatorIndex pf32_index = nullptr;
    GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst pf32_index_const = nullptr;

    GDExtensionPtrConstructor pf32_ctor = nullptr;
    GDExtensionPtrDestructor pf32_dtor = nullptr;
    GDExtensionPtrDestructor sn_dtor = nullptr;
    GDExtensionPtrDestructor str_dtor = nullptr;
    GDExtensionPtrBuiltInMethod pf32_resize = nullptr;
    GDExtensionPtrBuiltInMethod pf32_size = nullptr;

    GDExtensionVariantFromTypeConstructorFunc var_from_bool = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_int = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_float = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_string = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_pf32 = nullptr;

    GDExtensionTypeFromVariantConstructorFunc bool_from_var = nullptr;
    GDExtensionTypeFromVariantConstructorFunc int_from_var = nullptr;
    GDExtensionTypeFromVariantConstructorFunc float_from_var = nullptr;
    GDExtensionTypeFromVariantConstructorFunc string_from_var = nullptr;
    GDExtensionTypeFromVariantConstructorFunc pf32_from_var = nullptr;

    alignas(8) uint8_t sn_class_name[8]{};
    alignas(8) uint8_t sn_class_name_3d[8]{};
    alignas(8) uint8_t sn_parent_name[8]{};
    bool names_initialized = false;
};

class RageEngineCore {
public:
    WorldCollisionEnv env;
    EuphoriaSystem euphoria;
    VehicleSystem vehicles;
    DestructionSystem destruction;
    WorldBrain brain;
    std::string current_region_id;
    std::unordered_map<std::string, ChunkEnvData> mounted_chunks;
    bool open_world_mode = false;

    void reset_world();
    void begin_region(const std::string& region_id, float bounds_w, float bounds_h);
    void begin_open_world();
    void mount_region_chunk(
        const std::string& region_id,
        float offset_x, float offset_y,
        const float* static_cols, int static_cols_count,
        const float* water_zones, int water_zones_count,
        const float* bridge_zones, int bridge_zones_count
    );
    void unmount_region_chunk(const std::string& region_id);
    void rebuild_env_from_chunks();
    void sync_grounded_actors_bulk(const float* data, int count_floats);
    void set_static_colliders(const float* data, int count_floats);
    void set_water_zones(const float* data, int count_floats);
    void set_bridge_zones(const float* data, int count_floats);
    void step_simulation(float delta, float player_x, float player_y, float player_vx, float player_vy);
};

} // namespace rage
