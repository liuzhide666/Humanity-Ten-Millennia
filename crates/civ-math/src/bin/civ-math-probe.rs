use std::io::{self, BufRead, Write};

fn main() -> io::Result<()> {
    let evaluate = match std::env::args().nth(1).as_deref() {
        None => civ_math::log1p,
        Some("--exp") => civ_math::exp,
        _ => {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "unknown probe operation",
            ));
        }
    };
    let mut output = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let line = line?;
        let input = u64::from_str_radix(&line, 16)
            .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error))?;
        writeln!(output, "{:016x}", evaluate(f64::from_bits(input)).to_bits())?;
    }
    output.flush()
}
