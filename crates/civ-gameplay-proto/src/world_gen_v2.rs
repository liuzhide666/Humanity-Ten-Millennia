//! Deterministic 64-node continental generator (`ID 101..=164`):
//! 4 river basins × 12 nodes + North Highland corridor 8 + Coastal Delta arc 8.

use crate::topology::{
    EdgeKind, GovernanceTopology, Season, SettlementId, TopologyEdge, TopologyError,
};
use civ_protocol::numeric::sha256;
use civ_protocol::v2::{BiomeKind, DEFAULT_MAP_SETTLEMENTS};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

pub const FIRST_SETTLEMENT_ID: u64 = 101;
pub const LAST_SETTLEMENT_ID: u64 = FIRST_SETTLEMENT_ID + DEFAULT_MAP_SETTLEMENTS as u64 - 1;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct BasinMeta {
    pub index: u8,
    pub name_zh: &'static str,
}

pub const BASINS: [BasinMeta; 6] = [
    BasinMeta {
        index: 0,
        name_zh: "西河流域",
    },
    BasinMeta {
        index: 1,
        name_zh: "中州大河",
    },
    BasinMeta {
        index: 2,
        name_zh: "东川盆地",
    },
    BasinMeta {
        index: 3,
        name_zh: "南江谷地",
    },
    BasinMeta {
        index: 4,
        name_zh: "北原高地",
    },
    BasinMeta {
        index: 5,
        name_zh: "沧海三角洲",
    },
];

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SettlementNodeV2 {
    pub id: SettlementId,
    pub name_zh: String,
    pub basin: u8,
    pub biome: BiomeKind,
    /// Fixed-point world coordinate in `[-500, 500]`.
    pub x: i32,
    pub y: i32,
    pub elevation_m: i32,
    pub arable_ha: i64,
    pub forest_max_m3: i64,
    pub initial_polity_id: u64,
}

#[derive(Clone, Copy, Debug)]
struct LinkSpec {
    from: u64,
    to: u64,
    kind: EdgeKind,
    base_cost_bps: u32,
    winter_penalty_bps: u32,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct WorldMapV2 {
    pub seed: u64,
    pub nodes: BTreeMap<SettlementId, SettlementNodeV2>,
    pub topology: GovernanceTopology,
    pub map_hash: String,
}

fn mix64(mut x: u64) -> u64 {
    x = (x ^ (x >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    x = (x ^ (x >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    x ^ (x >> 31)
}

fn add_bidirectional(topo: &mut GovernanceTopology, spec: LinkSpec) -> Result<(), TopologyError> {
    topo.add_edge(TopologyEdge {
        from: SettlementId(spec.from),
        to: SettlementId(spec.to),
        kind: spec.kind,
        base_cost_bps: spec.base_cost_bps,
        winter_penalty_bps: spec.winter_penalty_bps,
    })?;
    let rev_kind = match spec.kind {
        EdgeKind::RiverDownstream => EdgeKind::RiverUpstream,
        EdgeKind::RiverUpstream => EdgeKind::RiverDownstream,
        other => other,
    };
    let rev_cost = match spec.kind {
        EdgeKind::RiverDownstream => spec.base_cost_bps.saturating_add(900),
        _ => spec.base_cost_bps,
    };
    topo.add_edge(TopologyEdge {
        from: SettlementId(spec.to),
        to: SettlementId(spec.from),
        kind: rev_kind,
        base_cost_bps: rev_cost,
        winter_penalty_bps: spec.winter_penalty_bps,
    })
}

/// Generate the deterministic 64-node continent map (`ID 101..=164`).
pub fn generate_continent_v2(seed: u64) -> Result<WorldMapV2, TopologyError> {
    let mut nodes = BTreeMap::new();
    let mut topology = GovernanceTopology::new();

    // 4 major river basins × 12 nodes = 48 nodes (IDs 101..=148)
    let basin_centers: [(i32, i32); 4] = [(-260, -80), (-60, 40), (160, 20), (40, -240)];
    let basin_biomes = [
        BiomeKind::RiverBend,
        BiomeKind::AlluvialFan,
        BiomeKind::LoessTerrace,
        BiomeKind::MarshEdge,
        BiomeKind::Foothills,
        BiomeKind::DenseForest,
    ];

    let mut next_id = FIRST_SETTLEMENT_ID;
    for (basin_idx, &(cx, cy)) in basin_centers.iter().enumerate() {
        for local in 0..12u64 {
            let id = next_id;
            next_id += 1;
            let h = mix64(seed ^ (id.wrapping_mul(0x9e37_79b9_7f4a_7c15)));
            let jitter_x = ((h & 0xff) as i32) % 37 - 18;
            let jitter_y = (((h >> 8) & 0xff) as i32) % 37 - 18;
            let col = (local % 4) as i32;
            let row = (local / 4) as i32;
            let x = (cx + (col - 1) * 58 + jitter_x).clamp(-500, 500);
            let y = (cy + (row - 1) * 62 + jitter_y).clamp(-500, 500);
            let biome = if local < 4 {
                BiomeKind::RiverBend
            } else {
                basin_biomes[((h >> 16) as usize + local as usize) % basin_biomes.len()]
            };
            let elevation_m = 40 + (3 - row) * 65 + ((h >> 24) as i32 % 40).abs();
            let arable_ha = 220 + ((h >> 32) % 180) as i64;
            let forest_max_m3 = 8000 + ((h >> 40) % 6000) as i64;
            let sid = SettlementId(id);
            topology.add_node(sid)?;
            nodes.insert(
                sid,
                SettlementNodeV2 {
                    id: sid,
                    name_zh: format!("{}·{:02}", BASINS[basin_idx].name_zh, local + 1),
                    basin: basin_idx as u8,
                    biome,
                    x,
                    y,
                    elevation_m,
                    arable_ha,
                    forest_max_m3,
                    initial_polity_id: (basin_idx as u64) + 1,
                },
            );
        }
    }

    // North Highland corridor: 8 nodes (IDs 149..=156)
    for local in 0..8u64 {
        let id = next_id;
        next_id += 1;
        let h = mix64(seed ^ (id.wrapping_mul(0x517c_c1b7_2722_0a95)));
        let x = (-300 + local as i32 * 85 + ((h & 0x1f) as i32 - 15)).clamp(-500, 500);
        let y = (300 + (((h >> 8) & 0x3f) as i32 - 31)).clamp(-500, 500);
        let biome = if local == 2 || local == 5 {
            BiomeKind::MountainPass
        } else {
            BiomeKind::HighlandSteppe
        };
        let sid = SettlementId(id);
        topology.add_node(sid)?;
        nodes.insert(
            sid,
            SettlementNodeV2 {
                id: sid,
                name_zh: format!("北原高地·{:02}", local + 1),
                basin: 4,
                biome,
                x,
                y,
                elevation_m: 420 + ((h >> 16) as i32 % 280).abs(),
                arable_ha: 140 + ((h >> 32) % 90) as i64,
                forest_max_m3: 4500 + ((h >> 40) % 3000) as i64,
                initial_polity_id: 5,
            },
        );
    }

    // Coastal Delta island arc: 8 nodes (IDs 157..=164)
    for local in 0..8u64 {
        let id = next_id;
        next_id += 1;
        let h = mix64(seed ^ (id.wrapping_mul(0x94d0_49bb_1331_11eb)));
        let x = (280 + ((local % 4) as i32 * 52) + ((h & 0x1f) as i32 - 15)).clamp(-500, 500);
        let y = (-260 + (local as i32 * 45) + (((h >> 8) & 0x1f) as i32 - 15)).clamp(-500, 500);
        let biome = if local < 4 {
            BiomeKind::CoastalDelta
        } else {
            BiomeKind::IslandArc
        };
        let sid = SettlementId(id);
        topology.add_node(sid)?;
        nodes.insert(
            sid,
            SettlementNodeV2 {
                id: sid,
                name_zh: format!("沧海三角洲·{:02}", local + 1),
                basin: 5,
                biome,
                x,
                y,
                elevation_m: 5 + ((h >> 16) as i32 % 25).abs(),
                arable_ha: 200 + ((h >> 32) % 140) as i64,
                forest_max_m3: 5200 + ((h >> 40) % 3500) as i64,
                initial_polity_id: 6,
            },
        );
    }

    // Internal river & tributary edges within each 12-node basin.
    for basin_idx in 0..4u64 {
        let base = FIRST_SETTLEMENT_ID + basin_idx * 12;
        for step in 0..3u64 {
            add_bidirectional(
                &mut topology,
                LinkSpec {
                    from: base + step,
                    to: base + step + 1,
                    kind: EdgeKind::RiverDownstream,
                    base_cost_bps: 1200,
                    winter_penalty_bps: 450,
                },
            )?;
        }
        for local in 4..12u64 {
            let parent = base + (local % 4);
            add_bidirectional(
                &mut topology,
                LinkSpec {
                    from: parent,
                    to: base + local,
                    kind: EdgeKind::OverlandTrack,
                    base_cost_bps: 2200,
                    winter_penalty_bps: 700,
                },
            )?;
            if local < 11 && (local - 4) % 4 != 3 {
                add_bidirectional(
                    &mut topology,
                    LinkSpec {
                        from: base + local,
                        to: base + local + 1,
                        kind: EdgeKind::OverlandTrack,
                        base_cost_bps: 2500,
                        winter_penalty_bps: 650,
                    },
                )?;
            }
        }
    }

    // North Highland chain (149..=156) & Coastal Delta arc (157..=164).
    for id in 149..156u64 {
        add_bidirectional(
            &mut topology,
            LinkSpec {
                from: id,
                to: id + 1,
                kind: EdgeKind::MountainPass,
                base_cost_bps: 3100,
                winter_penalty_bps: 1800,
            },
        )?;
    }
    for id in 157..164u64 {
        add_bidirectional(
            &mut topology,
            LinkSpec {
                from: id,
                to: id + 1,
                kind: EdgeKind::RiverDownstream,
                base_cost_bps: 1500,
                winter_penalty_bps: 350,
            },
        )?;
    }

    // Inter-basin strategic passes & trade corridors.
    let bridges = [
        LinkSpec {
            from: 104,
            to: 113,
            kind: EdgeKind::OverlandTrack,
            base_cost_bps: 2800,
            winter_penalty_bps: 900,
        },
        LinkSpec {
            from: 116,
            to: 125,
            kind: EdgeKind::OverlandTrack,
            base_cost_bps: 2600,
            winter_penalty_bps: 850,
        },
        LinkSpec {
            from: 114,
            to: 137,
            kind: EdgeKind::MountainPass,
            base_cost_bps: 3400,
            winter_penalty_bps: 1500,
        },
        LinkSpec {
            from: 128,
            to: 140,
            kind: EdgeKind::OverlandTrack,
            base_cost_bps: 2900,
            winter_penalty_bps: 950,
        },
        LinkSpec {
            from: 109,
            to: 149,
            kind: EdgeKind::MountainPass,
            base_cost_bps: 3600,
            winter_penalty_bps: 1900,
        },
        LinkSpec {
            from: 122,
            to: 152,
            kind: EdgeKind::MountainPass,
            base_cost_bps: 3500,
            winter_penalty_bps: 1850,
        },
        LinkSpec {
            from: 135,
            to: 155,
            kind: EdgeKind::MountainPass,
            base_cost_bps: 3550,
            winter_penalty_bps: 1900,
        },
        LinkSpec {
            from: 128,
            to: 160,
            kind: EdgeKind::RiverDownstream,
            base_cost_bps: 1800,
            winter_penalty_bps: 400,
        },
        LinkSpec {
            from: 140,
            to: 157,
            kind: EdgeKind::OverlandTrack,
            base_cost_bps: 2400,
            winter_penalty_bps: 600,
        },
    ];
    for bridge in bridges {
        add_bidirectional(&mut topology, bridge)?;
    }

    // Deterministic map hash over node coordinates, biomes, and topology version.
    let mut hasher_input = format!("HTM-MAP-V2|{seed}|{}", nodes.len());
    for (sid, n) in &nodes {
        hasher_input.push_str(&format!(
            "|{}:{}:{}:{}:{}:{:?}",
            sid.0, n.basin, n.x, n.y, n.elevation_m, n.biome
        ));
    }
    let map_hash = sha256(hasher_input);

    Ok(WorldMapV2 {
        seed,
        nodes,
        topology,
        map_hash,
    })
}

/// Verify all 64 nodes are reachable from root 101 and winter cost >= spring cost.
pub fn verify_connectivity(map: &mut WorldMapV2) -> Result<(), String> {
    let spring = map
        .topology
        .distances_from(SettlementId(FIRST_SETTLEMENT_ID), Season::Spring)
        .map_err(|e| format!("spring dijkstra failed: {e:?}"))?
        .clone();
    let winter = map
        .topology
        .distances_from(SettlementId(FIRST_SETTLEMENT_ID), Season::Winter)
        .map_err(|e| format!("winter dijkstra failed: {e:?}"))?
        .clone();
    for id in FIRST_SETTLEMENT_ID..=LAST_SETTLEMENT_ID {
        let sid = SettlementId(id);
        let s = spring
            .get(&sid)
            .copied()
            .flatten()
            .ok_or_else(|| format!("node {id} unreachable in spring"))?;
        let w = winter
            .get(&sid)
            .copied()
            .flatten()
            .ok_or_else(|| format!("node {id} unreachable in winter"))?;
        if w < s {
            return Err(format!("winter cost {w} < spring cost {s} at node {id}"));
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn generates_64_connected_deterministic_nodes() {
        let mut m1 = generate_continent_v2(20_261_206).expect("map1");
        let m2 = generate_continent_v2(20_261_206).expect("map2");
        assert_eq!(m1.nodes.len(), DEFAULT_MAP_SETTLEMENTS);
        assert_eq!(m1.topology.node_count(), 64);
        assert_eq!(m1.map_hash, m2.map_hash);
        verify_connectivity(&mut m1).expect("connected with winter >= spring");
        assert!(m1.nodes.contains_key(&SettlementId(101)));
        assert!(m1.nodes.contains_key(&SettlementId(164)));
        for n in m1.nodes.values() {
            assert!((-500..=500).contains(&n.x));
            assert!((-500..=500).contains(&n.y));
        }
    }
}
