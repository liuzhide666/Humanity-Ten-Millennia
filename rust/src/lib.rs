pub mod pcg;

use pcg::Pcg64;
use std::collections::HashSet;

const SLOTS: usize = 400;
const MAX_ACCOUNT: u64 = i64::MAX as u64;
pub const MAX_PROBE_BYTES: usize = (807 + 4 * 1024) * 8;
type ProbeResult<T> = Result<T, &'static str>;

struct Reader<'a>(&'a [u8]);

impl Reader<'_> {
    fn word(&mut self) -> ProbeResult<u64> {
        let (bytes, rest) = self.0.split_first_chunk::<8>().ok_or("truncated word")?;
        self.0 = rest;
        Ok(u64::from_le_bytes(*bytes))
    }

    fn account(&mut self) -> ProbeResult<u64> {
        let value = self.word()?;
        (value <= MAX_ACCOUNT)
            .then_some(value)
            .ok_or("invalid i64 account")
    }
}

fn join(upper: u64, lower: u64) -> u128 {
    (u128::from(upper) << 64) | u128::from(lower)
}

struct Order {
    requested: u64,
    tie: u128,
    remainder: u128,
    granted: u64,
}

fn apportion(reader: &mut Reader<'_>) -> ProbeResult<Vec<u64>> {
    let count = reader.word()?;
    let available = reader.account()?;
    if count > 1024 {
        return Err("too many orders");
    }
    let mut ids = HashSet::new();
    let mut orders = Vec::new();
    let mut total = 0;
    for _ in 0..count {
        if !ids.insert(reader.word()?) {
            return Err("duplicate order id");
        }
        let requested = reader.account()?;
        let tie = join(reader.word()?, reader.word()?);
        total += u128::from(requested);
        orders.push(Order {
            requested,
            tie,
            remainder: 0,
            granted: 0,
        });
    }
    let target = total.min(u128::from(available));
    if target == 0 {
        return Ok(vec![0; orders.len()]);
    }
    let mut left = target as u64;
    for order in &mut orders {
        let scaled = u128::from(order.requested) * target;
        order.granted = (scaled / total) as u64;
        order.remainder = scaled % total;
        left -= order.granted;
    }
    let mut priority: Vec<_> = (0..orders.len()).collect();
    priority.sort_by(|&a, &b| {
        orders[b]
            .remainder
            .cmp(&orders[a].remainder)
            .then(orders[a].tie.cmp(&orders[b].tie))
    });
    for index in priority.into_iter().take(left as usize) {
        orders[index].granted += 1;
    }
    Ok(orders.into_iter().map(|order| order.granted).collect())
}

pub fn evaluate_probe(input: &[u8]) -> ProbeResult<Vec<u8>> {
    if input.len() > MAX_PROBE_BYTES {
        return Err("probe too large");
    }
    let mut reader = Reader(input);
    if reader.word()? != u64::from_le_bytes(*b"HTMPROB1") {
        return Err("invalid probe magic");
    }
    let low = reader.word()?;
    let high = reader.word()?;
    let rate = f64::from_bits(reader.word()?);
    if !(0.0..10.0).contains(&rate) {
        return Err("rate outside probe range");
    }

    let mut cohorts = [0; SLOTS];
    let mut initial_pop = 0;
    for cohort in &mut cohorts {
        *cohort = reader.account()?;
        initial_pop += u128::from(*cohort);
    }
    if initial_pop > u128::from(MAX_ACCOUNT) {
        return Err("population overflow");
    }
    let mut survivors = 0;
    for cohort in &mut cohorts {
        *cohort = cohort
            .checked_sub(reader.account()?)
            .ok_or("deaths exceed cohort")?;
        survivors += u128::from(*cohort);
    }
    let births = reader.account()?;
    let final_pop = survivors + u128::from(births);
    if (initial_pop == 0 && births != 0) || final_pop > u128::from(MAX_ACCOUNT) {
        return Err("invalid births");
    }
    let allocations = apportion(&mut reader)?;
    if !reader.0.is_empty() {
        return Err("trailing probe data");
    }

    let mut rng = Pcg64::from_entropy(join(high, low));
    let mut result = Vec::with_capacity((417 + allocations.len()) * 8);
    result.extend(b"HTMRES01");
    result.extend(rng.state().state.to_le_bytes());
    result.extend(rng.state().increment.to_le_bytes());
    for _ in 0..8 {
        result.extend(rng.raw().to_le_bytes());
    }
    result.extend(rng.small_poisson(rate).to_le_bytes());
    result.extend(rng.state().state.to_le_bytes());
    result.extend(births.to_le_bytes());
    for cohort in &cohorts[..SLOTS - 2] {
        result.extend(cohort.to_le_bytes());
    }
    result.extend((cohorts[398] + cohorts[399]).to_le_bytes());
    result.extend((final_pop as u64).to_le_bytes());
    for allocation in allocations {
        result.extend(allocation.to_le_bytes());
    }
    Ok(result)
}
