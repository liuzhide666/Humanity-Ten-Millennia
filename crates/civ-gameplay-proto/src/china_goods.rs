//! V4.0 Ten Chinese Strategic Goods (retiring `Coal` and `Oil` for 6000 BCE – 1 CE).
//!
//! Backed by compile-time generated descriptors in `generated_goods_v4.rs`.

use crate::generated_goods_v4::{CHINA_GOOD_COUNT, CHINA_GOODS_V4, ChinaGoodDef};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// Canonical V4.0 Chinese strategic good enum (`6000 BCE – 1 CE`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[repr(u8)]
pub enum ChinaGood {
    Grain = 1,
    Salt = 2,
    CopperTin = 3,
    Iron = 4,
    Silk = 5,
    LacquerWood = 6,
    Jade = 7,
    Warhorse = 8,
    ChariotArms = 9,
    BambooSlips = 10,
}

impl ChinaGood {
    pub const ALL: [ChinaGood; CHINA_GOOD_COUNT] = [
        Self::Grain,
        Self::Salt,
        Self::CopperTin,
        Self::Iron,
        Self::Silk,
        Self::LacquerWood,
        Self::Jade,
        Self::Warhorse,
        Self::ChariotArms,
        Self::BambooSlips,
    ];

    #[must_use]
    pub const fn def(self) -> &'static ChinaGoodDef {
        &CHINA_GOODS_V4[(self as usize) - 1]
    }

    #[must_use]
    pub const fn code(self) -> &'static str {
        self.def().code
    }

    #[must_use]
    pub const fn name_zh(self) -> &'static str {
        self.def().name_zh
    }

    #[must_use]
    pub const fn base_price(self) -> i64 {
        self.def().base_price
    }

    #[must_use]
    pub const fn priority_tier(self) -> u8 {
        self.def().priority_tier
    }

    #[must_use]
    pub const fn weight_per_unit(self) -> i64 {
        self.def().weight_per_unit
    }

    #[must_use]
    pub const fn era_unlock(self) -> u8 {
        self.def().era_unlock
    }

    #[must_use]
    pub fn from_code(code: &str) -> Option<Self> {
        let lower = code.trim().to_ascii_lowercase();
        match lower.as_str() {
            "grain" => Some(Self::Grain),
            "salt" => Some(Self::Salt),
            "copper_tin" | "copper" | "tin" | "bronze" => Some(Self::CopperTin),
            "iron" => Some(Self::Iron),
            "silk" => Some(Self::Silk),
            "lacquer_wood" | "timber" | "wood" | "lacquer" => Some(Self::LacquerWood),
            "jade" => Some(Self::Jade),
            "warhorse" | "horse" | "horses" => Some(Self::Warhorse),
            "chariot_arms" | "arms" | "chariot" => Some(Self::ChariotArms),
            "bamboo_slips" | "slips" | "bamboo" => Some(Self::BambooSlips),
            _ => None,
        }
    }

    #[must_use]
    pub fn from_id(id: u8) -> Option<Self> {
        Self::ALL.into_iter().find(|g| *g as u8 == id)
    }

    /// Computes total physical weight in grams/units using `i128` widening to prevent overflow.
    #[must_use]
    pub fn total_weight(self, units: i64) -> i128 {
        i128::from(units) * i128::from(self.weight_per_unit())
    }
}

/// Deterministic integer stock ledger for a settlement or polity across the 10 goods.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct ChinaGoodsLedger {
    pub stocks: BTreeMap<ChinaGood, i64>,
}

impl ChinaGoodsLedger {
    #[must_use]
    pub fn get(&self, good: ChinaGood) -> i64 {
        self.stocks.get(&good).copied().unwrap_or(0)
    }

    /// Adds `delta` safely without allowing negative stock.
    pub fn try_apply(&mut self, good: ChinaGood, delta: i64) -> Result<i64, String> {
        let cur = i128::from(self.get(good));
        let next = cur + i128::from(delta);
        if next < 0 {
            return Err(format!(
                "insufficient {} stock: cur={} delta={}",
                good.code(),
                cur,
                delta
            ));
        }
        let next_i64 =
            i64::try_from(next).map_err(|_| format!("{} stock overflow: {}", good.code(), next))?;
        if next_i64 == 0 {
            self.stocks.remove(&good);
        } else {
            self.stocks.insert(good, next_i64);
        }
        Ok(next_i64)
    }

    /// Conserved bilateral transfer between two ledgers (with optional integer transit loss).
    pub fn transfer_conserved(
        from: &mut Self,
        to: &mut Self,
        good: ChinaGood,
        gross: i64,
        loss_bps: u32,
    ) -> Result<(i64, i64), String> {
        if gross < 0 {
            return Err("negative transfer gross disallowed".to_string());
        }
        if loss_bps > 10_000 {
            return Err(format!("loss_bps out of range: {}", loss_bps));
        }
        let loss = ((i128::from(gross) * i128::from(loss_bps)) / 10_000) as i64;
        let delivered = gross - loss;
        from.try_apply(good, -gross)?;
        if let Err(err) = to.try_apply(good, delivered) {
            // Roll back sender on receiver overflow
            let _ = from.try_apply(good, gross);
            return Err(err);
        }
        Ok((delivered, loss))
    }

    #[must_use]
    pub fn total_units(&self, good: ChinaGood) -> i128 {
        i128::from(self.get(good))
    }
}
