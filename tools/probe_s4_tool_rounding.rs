//! Diagnostic for the first two Windows S4 differences. This tool is outside the core.

fn measure(name: &str, input_bits: [u64; 9]) {
    let [
        log_input,
        craft,
        per_worker,
        timber_limit,
        stone_limit,
        previous_tools,
        depreciation,
        stone_before,
        stone_per_tool,
    ] = input_bits.map(|bits| f64::from_bits(std::hint::black_box(bits)));
    let log_value = log_input.ln_1p();
    let labor_limit = craft * per_worker * (1.0 + 0.10 * log_value);
    let new_tools = labor_limit.min(timber_limit).min(stone_limit).max(0.0);
    let tools = (previous_tools * (1.0 - depreciation) + new_tools).max(0.0);
    let stone = (stone_before - new_tools * stone_per_tool).max(0.0);
    println!(
        "{name} input={:016x} ln_1p={:016x} max_by_labor={:016x} new_tools={:016x} tools_units={:016x} stone_kg={:016x}",
        log_input.to_bits(),
        log_value.to_bits(),
        labor_limit.to_bits(),
        new_tools.to_bits(),
        tools.to_bits(),
        stone.to_bits(),
    );
}

fn main() {
    // Inputs captured before tool production from the exact common state at S0 quarter 953.
    measure(
        "BENCH-02/S2/q954",
        [
            0x400c519a57707456,
            0x403da6efd06efd08,
            0x3fe199999999999a,
            0x41039370f8ec1bf6,
            0x40d65c568fa21a71,
            0x407fe14ed9e5d714,
            0x3fa999999999999a,
            0x41065c568fa21a71,
            0x4020000000000000,
        ],
    );
    // Synthetic settlement 10001. The common starting state is S0 quarter 127.
    measure(
        "BENCH-03-n64/10001/q128",
        [
            0x3fd636c00bfa3620,
            0x403ae147ae147ae2,
            0x3fe199999999999a,
            0x40b0e9f6eefb604c,
            0x4049743c43a02268,
            0x4071ff47736d7130,
            0x3fa999999999999a,
            0x4079743c43a02268,
            0x4020000000000000,
        ],
    );
}
