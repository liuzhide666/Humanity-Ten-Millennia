#include "probe.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <algorithm>
#include <exception>

namespace {
class HtmProbe : public godot::RefCounted {
    GDCLASS(HtmProbe, godot::RefCounted)

protected:
    static void _bind_methods() {
        godot::ClassDB::bind_method(godot::D_METHOD("evaluate_probe", "input"), &HtmProbe::evaluate_probe);
    }

public:
    godot::PackedByteArray evaluate_probe(const godot::PackedByteArray &input) const {
        try {
            const auto result = htm::evaluate_probe({input.ptr(), static_cast<std::size_t>(input.size())});
            godot::PackedByteArray packed;
            if (packed.resize(static_cast<int64_t>(result.size())) != 0) return {};
            std::copy(result.begin(), result.end(), packed.ptrw());
            return packed;
        } catch (const std::exception &error) {
            godot::UtilityFunctions::push_error(godot::String("Civilization probe: ") + error.what());
            return {};
        }
    }
};

void initialize(godot::ModuleInitializationLevel level) {
    if (level == godot::MODULE_INITIALIZATION_LEVEL_SCENE) godot::ClassDB::register_class<HtmProbe>();
}

void terminate(godot::ModuleInitializationLevel) {}
}

extern "C" {
GDExtensionBool GDE_EXPORT htm_cpp_init(
    GDExtensionInterfaceGetProcAddress get_proc_address,
    GDExtensionClassLibraryPtr library,
    GDExtensionInitialization *initialization
) {
    godot::GDExtensionBinding::InitObject object(get_proc_address, library, initialization);
    object.register_initializer(initialize);
    object.register_terminator(terminate);
    object.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return object.init();
}
}
