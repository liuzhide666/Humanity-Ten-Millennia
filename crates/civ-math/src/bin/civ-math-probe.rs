use std::io::{self, BufRead, Write};

fn main() -> io::Result<()> {
    let mut output = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let line = line?;
        let input = u64::from_str_radix(&line, 16)
            .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error))?;
        writeln!(
            output,
            "{:016x}",
            civ_math::log1p(f64::from_bits(input)).to_bits()
        )?;
    }
    output.flush()
}
