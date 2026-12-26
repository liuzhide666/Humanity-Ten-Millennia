use crate::Checked;
use serde::{Deserialize, Deserializer, Serializer};
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::fmt::Write;

const FRACTION_MASK: u64 = (1 << 52) - 1;

pub fn py_hex(value: f64) -> Checked<String> {
    if !value.is_finite() {
        return Err("non-finite binary64".into());
    }
    let bits = value.to_bits();
    let sign = if bits >> 63 == 1 { "-" } else { "" };
    let exponent = ((bits >> 52) & 0x7ff) as i32;
    let fraction = bits & FRACTION_MASK;
    Ok(match (exponent, fraction) {
        (0, 0) => format!("{sign}0x0.0p+0"),
        (0, _) => format!("{sign}0x0.{fraction:013x}p-1022"),
        (_, _) => format!("{sign}0x1.{fraction:013x}p{:+}", exponent - 1023),
    })
}

pub fn decode_hex(text: &str) -> Checked<f64> {
    let invalid = || format!("noncanonical Python float.hex: {text}");
    let (base, sign) = text
        .strip_prefix('-')
        .map_or((text, 0), |x| (x, 1u64 << 63));
    if base == "0x0.0p+0" {
        return Ok(f64::from_bits(sign));
    }
    let (significand, exponent) = base
        .strip_prefix("0x")
        .and_then(|x| x.split_once('p'))
        .ok_or_else(invalid)?;
    let (leading, fraction) = significand.split_once('.').ok_or_else(invalid)?;
    if fraction.len() != 13 || !matches!(leading, "0" | "1") {
        return Err(invalid());
    }
    let fraction = u64::from_str_radix(fraction, 16).map_err(|_| invalid())?;
    let exponent: i32 = exponent.parse().map_err(|_| invalid())?;
    let exponent_bits = match (leading, exponent) {
        ("0", -1022) if fraction != 0 => 0,
        ("1", -1022..=1023) => (exponent + 1023) as u64,
        _ => return Err(invalid()),
    };
    let value = f64::from_bits(sign | (exponent_bits << 52) | fraction);
    if py_hex(value)? != text {
        return Err(invalid());
    }
    Ok(value)
}

pub fn serialize<S: Serializer>(value: &f64, serializer: S) -> Result<S::Ok, S::Error> {
    serializer.serialize_str(&py_hex(*value).map_err(serde::ser::Error::custom)?)
}

pub fn deserialize<'de, D: Deserializer<'de>>(deserializer: D) -> Result<f64, D::Error> {
    let repr = String::deserialize(deserializer)?;
    decode_hex(&repr).map_err(serde::de::Error::custom)
}

pub fn truncated_account(value: f64) -> Checked<i64> {
    if !value.is_finite()
        || !(-9_223_372_036_854_775_808.0..9_223_372_036_854_775_808.0).contains(&value)
    {
        return Err(format!("binary64 outside signed i64 range: {value}"));
    }
    Ok(value as i64)
}

pub fn rounded_account(value: f64) -> Checked<i64> {
    truncated_account(value.round_ties_even())
}

pub fn wide_account(value: i128) -> Checked<i64> {
    i64::try_from(value).map_err(|_| format!("wide account overflow: {value}"))
}

pub fn round_decimal(value: f64, digits: usize) -> f64 {
    // Like CPython's round(x, ndigits), round the actual binary input to decimal,
    // then convert that decimal back to binary64. Scaling the input can double-round.
    format!("{value:.digits$}")
        .parse()
        .expect("formatted binary64 must parse")
}

fn write_string(s: &str, output: &mut String) {
    output.push('"');
    for unit in s.encode_utf16() {
        match unit {
            0x22 => output.push_str("\\\""),
            0x5c => output.push_str("\\\\"),
            8 => output.push_str("\\b"),
            9 => output.push_str("\\t"),
            10 => output.push_str("\\n"),
            12 => output.push_str("\\f"),
            13 => output.push_str("\\r"),
            0x20..=0x7e => output.push(char::from(unit as u8)),
            _ => write!(output, "\\u{unit:04x}").expect("writing to String is infallible"),
        }
    }
    output.push('"');
}

pub fn canonical(value: &Value) -> String {
    fn write_json(value: &Value, output: &mut String) {
        match value {
            Value::Null => output.push_str("null"),
            Value::Bool(b) => output.push_str(if *b { "true" } else { "false" }),
            Value::Number(n) => write!(output, "{n}").expect("writing to String is infallible"),
            Value::String(s) => write_string(s, output),
            Value::Array(items) => {
                output.push('[');
                for (i, item) in items.iter().enumerate() {
                    if i != 0 {
                        output.push(',');
                    }
                    write_json(item, output);
                }
                output.push(']');
            }
            Value::Object(fields) => {
                output.push('{');
                let mut ordered: Vec<_> = fields.iter().collect();
                ordered.sort_unstable_by(|a, b| a.0.cmp(b.0));
                for (i, (key, item)) in ordered.into_iter().enumerate() {
                    if i != 0 {
                        output.push(',');
                    }
                    write_string(key, output);
                    output.push(':');
                    write_json(item, output);
                }
                output.push('}');
            }
        }
    }
    let mut output = String::new();
    write_json(value, &mut output);
    output
}

pub fn sha256(bytes: impl AsRef<[u8]>) -> String {
    format!("{:x}", Sha256::digest(bytes))
}
