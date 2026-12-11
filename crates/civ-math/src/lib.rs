#![forbid(unsafe_code)]

//! Bit-compatible numerical operations for the frozen QA1 reference.
//! The T1 candidate implements the observed binary64 FMA schedule of log1p and exp.

mod exp;
mod log1p;

pub use exp::exp;
pub use log1p::log1p;
