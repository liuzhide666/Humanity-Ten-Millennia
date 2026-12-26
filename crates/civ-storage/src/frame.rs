//! QA-H1 CTMSNAP, exactly one checksummed Zstd frame. H_file lives outside.
use super::Result;
use civ_protocol::numeric::{canonical, sha256};
use serde_json::{Value as V, json};
use std::io::{Read, Write};
const MAGIC: &[u8; 12] = b"CTMSNAP\0\x02\0\x01\0";
const CAP: u64 = 512 * 1024 * 1024;
pub const FILE_CAP: u64 = CAP + 8 * 1024 * 1024;
pub struct Decoded {
    pub body: V,
    pub generation: u64,
    pub h_save: String,
    pub size: u64,
}
fn header(body: &V, g: u64, h: &str, n: u64) -> V {
    json!({"world_id":body["world_id"],"generation_id":g,"tick":body["tick"],
        "H_snapshot":body["snapshot"]["hashes"]["H_snapshot"],"H_save":h,"uncompressed_size":n})
}
pub fn encode(body: &V, g: u64) -> Result<Vec<u8>> {
    if !body.is_object()
        || body.get("H_file").is_some()
        || body.get("H_save").is_some()
        || body.get("generation_id").is_some()
        || g == 0
        || g > i64::MAX as u64
    {
        return Err("invalid logical envelope".into());
    }
    let mut payload = body.clone();
    payload["generation_id"] = json!(g);
    let h = sha256(canonical(&payload));
    payload["H_save"] = json!(h);
    let raw = canonical(&payload);
    let n = raw.len() as u64;
    if n > CAP {
        return Err("logical payload too large".into());
    }
    let hdr = canonical(&header(body, g, &h, n));
    if hdr.len() > 65536 {
        return Err("header too large".into());
    }
    let mut out = Vec::from(*MAGIC);
    out.extend((hdr.len() as u32).to_le_bytes());
    out.extend(hdr.as_bytes());
    let mut encoder = zstd::stream::Encoder::new(out, 3)?;
    encoder.include_checksum(true)?;
    encoder.set_pledged_src_size(Some(n))?;
    encoder.write_all(raw.as_bytes())?;
    Ok(encoder.finish()?)
}
pub fn decode(file: &[u8], expected: &str) -> Result<Decoded> {
    if file.len() < 16
        || file.len() as u64 > FILE_CAP
        || sha256(file) != expected
        || &file[..12] != MAGIC
    {
        return Err("size, H_file or prefix invalid".into());
    }
    let len = u32::from_le_bytes(file[12..16].try_into()?) as usize;
    if !(1..=65536).contains(&len) || file.len() < 16 + len + 6 {
        return Err("invalid header length".into());
    }
    let (raw, frame) = file[16..].split_at(len);
    let hdr: V = serde_json::from_slice(raw)?;
    let n = hdr["uncompressed_size"]
        .as_u64()
        .filter(|x| (1..=CAP).contains(x))
        .ok_or("invalid logical size")?;
    if frame[..4] != [40, 181, 47, 253]
        || frame[4] & 4 == 0
        || zstd::zstd_safe::find_frame_compressed_size(frame) != Ok(frame.len())
        || zstd::zstd_safe::get_frame_content_size(frame).ok() != Some(Some(n))
    {
        return Err("frame size, count or checksum flag invalid".into());
    }
    let mut decoder = zstd::stream::Decoder::new(frame)?;
    decoder.window_log_max(27)?;
    let mut data = Vec::new();
    decoder.take(n + 1).read_to_end(&mut data)?;
    if data.len() as u64 != n {
        return Err("decompressed length mismatch".into());
    }
    let mut body: V = serde_json::from_slice(&data)?;
    if canonical(&body).as_bytes() != data
        || body.get("H_file").is_some()
        || body["format_version"] != 2
    {
        return Err("noncanonical JSON or unknown format".into());
    }
    let h_save = body
        .as_object_mut()
        .ok_or("expected object")?
        .remove("H_save")
        .ok_or("missing H_save")?
        .as_str()
        .ok_or("H_save type")?
        .to_owned();
    if sha256(canonical(&body)) != h_save {
        return Err("H_save mismatch".into());
    }
    let g = body
        .as_object_mut()
        .unwrap()
        .remove("generation_id")
        .and_then(|x| x.as_u64())
        .filter(|&x| x > 0 && x <= i64::MAX as u64)
        .ok_or("generation")?;
    if raw != canonical(&header(&body, g, &h_save, n)).as_bytes() {
        return Err("plaintext header mismatch".into());
    }
    for f in ["commands", "history", "mods"] {
        if body[format!("H_{f}")] != sha256(canonical(&body[f])) {
            return Err(format!("H_{f} mismatch").into());
        }
    }
    let snapshot: civ_protocol::model::Snapshot = serde_json::from_value(body["snapshot"].clone())?;
    snapshot.validate()?;
    Ok(Decoded {
        body,
        generation: g,
        h_save,
        size: n,
    })
}
