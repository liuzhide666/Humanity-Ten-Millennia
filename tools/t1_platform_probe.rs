use std::io::{self, BufRead};

fn number(field: &str) -> f64 {
    std::hint::black_box(f64::from_bits(u64::from_str_radix(field, 16).unwrap()))
}

fn main() -> io::Result<()> {
    let mut mxcsr = 0u32;
    let mut x87 = 0u16;
    // Diagnostic only. Both instructions write into these properly aligned locals.
    unsafe {
        std::arch::asm!("stmxcsr [{data}]", data = in(reg) &mut mxcsr, options(nostack, preserves_flags));
        std::arch::asm!("fnstcw [{data}]", data = in(reg) &mut x87, options(nostack, preserves_flags));
    }
    eprintln!("MXCSR={mxcsr:#010x} X87_CW={x87:#06x}");
    for line in io::stdin().lock().lines() {
        let wire = line?;
        let mut fields = wire.split_ascii_whitespace();
        let method = fields.next().unwrap();
        let x = number(fields.next().unwrap());
        let result = match method {
            "exp" => x.exp(),
            "expm1" => x.exp_m1(),
            "log" => x.ln(),
            "log1p" => x.ln_1p(),
            "sqrt" => x.sqrt(),
            "pow" => x.powf(number(fields.next().unwrap())),
            "sin" => x.sin(),
            "cos" => x.cos(),
            "tan" => x.tan(),
            "ceil" => x.ceil(),
            "floor" => x.floor(),
            "round_even" => x.round_ties_even(),
            _ => panic!("unexpected diagnostic test {method}"),
        };
        if result.is_nan() {
            println!("nan");
        } else {
            println!("{:016x}", result.to_bits());
        }
    }
    Ok(())
}
