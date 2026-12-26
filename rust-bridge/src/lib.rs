use godot::prelude::*;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct HtmProbe;

#[godot_api]
impl HtmProbe {
    #[func]
    fn evaluate_probe(&self, input: PackedByteArray) -> PackedByteArray {
        match civ_probe::evaluate_probe(input.as_slice()) {
            Ok(result) => PackedByteArray::from(result.as_slice()),
            Err(error) => {
                godot_error!("Civilization probe: {error}");
                PackedByteArray::new()
            }
        }
    }
}

struct HtmExtension;

// The extension registers one RefCounted bridge on Godot's scene thread.
// Native simulation code receives byte slices and never retains Godot objects.
#[gdextension]
unsafe impl ExtensionLibrary for HtmExtension {}
