//! Victoria 3-style dynamic 8-good market engine (`M-049`..=`M-063`).
//!
//! Fixed-point deterministic math (`i64`/`i128` bps):
//! - Exact ±75% price curve: `base * (1 + 0.75 * clamp((buy - sell) / max(1, min(buy, sell)), -1, 1))`.
//! - Local MAPI blending: `local = MAPI * market_price + (1 - MAPI) * state_price`.
//! - Shortage cascade when `buy >= 2 * sell` (or zero supply): `-5%` ramping down to `-75%`.
//! - Bilateral trade routes with conserved transit loss, tariffs, subventions, embargoes, and customs unions.

use crate::v2_mechanics::{TransportMode, clamp_bps, mul_bps};
use civ_protocol::v2::{BPS_SCALE, StrategicGood};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// Base reference price per unit in copper coins (fixed-point integer).
#[must_use]
pub const fn base_price_of(good: StrategicGood) -> i64 {
    match good {
        StrategicGood::Grain => 20,
        StrategicGood::Timber => 25,
        StrategicGood::StoneClay => 22,
        StrategicGood::Copper => 45,
        StrategicGood::Tin => 65,
        StrategicGood::Iron => 55,
        StrategicGood::Coal => 40,
        StrategicGood::Oil => 85,
    }
}

/// Chinese display name for each strategic good.
#[must_use]
pub const fn good_name_zh(good: StrategicGood) -> &'static str {
    match good {
        StrategicGood::Grain => "粮谷",
        StrategicGood::Timber => "木材",
        StrategicGood::StoneClay => "石料黏土",
        StrategicGood::Copper => "铜矿",
        StrategicGood::Tin => "锡矿",
        StrategicGood::Iron => "铁矿",
        StrategicGood::Coal => "煤炭",
        StrategicGood::Oil => "石油",
    }
}

/// Exact Victoria 3 market price ratio in bps (`[2500, 17500]`, i.e., `[-75%, +75%]`).
#[must_use]
pub fn price_ratio_bps(buy_orders: i64, sell_orders: i64) -> i64 {
    let buy = buy_orders.max(0);
    let sell = sell_orders.max(0);
    if buy == 0 && sell == 0 {
        return BPS_SCALE;
    }
    if sell == 0 {
        return 17_500;
    }
    if buy == 0 {
        return 2_500;
    }
    let denom = buy.min(sell).max(1);
    let diff = buy - sell;
    let imbalance_bps = clamp_bps(
        ((i128::from(diff) * i128::from(BPS_SCALE)) / i128::from(denom)) as i64,
        -BPS_SCALE,
        BPS_SCALE,
    );
    BPS_SCALE + mul_bps(imbalance_bps, 7500)
}

/// Exact Victoria 3 price in copper coins (`base * ratio`).
#[must_use]
pub fn market_price_coins(good: StrategicGood, buy_orders: i64, sell_orders: i64) -> i64 {
    mul_bps(
        base_price_of(good),
        price_ratio_bps(buy_orders, sell_orders),
    )
    .max(1)
}

/// Blend national market price with local state price using MAPI (`[0, 10000] bps`).
#[must_use]
pub fn local_price_coins(market_price: i64, state_price: i64, mapi_bps: i64) -> i64 {
    let m = clamp_bps(mapi_bps, 0, BPS_SCALE);
    ((i128::from(market_price) * i128::from(m)
        + i128::from(state_price) * i128::from(BPS_SCALE - m))
        / i128::from(BPS_SCALE)) as i64
}

/// Shortage step following Vic3 rule (`buy >= 2 * sell` triggers penalty ramping to `-50%`, or `-75%` if zero sell).
#[must_use]
pub fn next_shortage_penalty_bps(current_bps: i64, buy_orders: i64, sell_orders: i64) -> i64 {
    let buy = buy_orders.max(0);
    let sell = sell_orders.max(0);
    let severe_zero = buy > 0 && sell == 0;
    let in_shortage = buy > 0 && buy >= sell.saturating_mul(2);
    if severe_zero {
        (current_bps + 1200).min(7500)
    } else if in_shortage {
        if current_bps == 0 {
            500
        } else {
            (current_bps + 800).min(5000)
        }
    } else {
        (current_bps - 1000).max(0)
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct GoodMarketState {
    pub buy_orders: i64,
    pub sell_orders: i64,
    pub price_ratio_bps: i64,
    pub price_coins: i64,
    pub shortage_penalty_bps: i64,
    /// Tariff rate in `[-2500, 5000]` bps (negative = subvention/subsidy).
    pub tariff_bps: i64,
    pub stock: i64,
}

impl GoodMarketState {
    #[must_use]
    pub fn new(good: StrategicGood, stock: i64) -> Self {
        let price = base_price_of(good);
        Self {
            buy_orders: 100,
            sell_orders: 100,
            price_ratio_bps: BPS_SCALE,
            price_coins: price,
            shortage_penalty_bps: 0,
            tariff_bps: 1000,
            stock,
        }
    }

    pub fn recompute(&mut self, good: StrategicGood) {
        self.price_ratio_bps = price_ratio_bps(self.buy_orders, self.sell_orders);
        self.price_coins = market_price_coins(good, self.buy_orders, self.sell_orders);
        self.shortage_penalty_bps =
            next_shortage_penalty_bps(self.shortage_penalty_bps, self.buy_orders, self.sell_orders);
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct TradeRoute {
    pub id: u64,
    pub from_polity: u64,
    pub to_polity: u64,
    pub good: StrategicGood,
    pub volume: i64,
    pub mode: TransportMode,
    pub active: bool,
}

impl TradeRoute {
    #[must_use]
    pub fn delivered_and_loss(&self) -> (i64, i64) {
        let v = self.volume.max(0);
        let loss = mul_bps(v, self.mode.loss_bps());
        (v - loss, loss)
    }
}

/// Complete dynamic market ledger for one polity (or customs union member).
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct PolityMarket {
    pub goods: BTreeMap<StrategicGood, GoodMarketState>,
    /// Base Market Access Price Impact (`7500 bps` = 75% in Vic3).
    pub base_mapi_bps: i64,
    pub customs_union_leader: Option<u64>,
    pub trade_income_last_q: i64,
    pub tariff_revenue_last_q: i64,
    pub gdp_estimate: i64,
}

impl Default for PolityMarket {
    fn default() -> Self {
        let mut goods = BTreeMap::new();
        for g in StrategicGood::ALL {
            let init_stock = match g {
                StrategicGood::Grain => 400,
                StrategicGood::Timber => 180,
                StrategicGood::StoneClay => 140,
                StrategicGood::Copper => 40,
                StrategicGood::Tin => 15,
                StrategicGood::Iron => 25,
                StrategicGood::Coal => 10,
                StrategicGood::Oil => 0,
            };
            goods.insert(g, GoodMarketState::new(g, init_stock));
        }
        Self {
            goods,
            base_mapi_bps: 7500,
            customs_union_leader: None,
            trade_income_last_q: 0,
            tariff_revenue_last_q: 0,
            gdp_estimate: 1000,
        }
    }
}

impl PolityMarket {
    /// Update buy/sell orders from aggregate polity stats and recompute prices & GDP.
    pub fn refresh_orders(
        &mut self,
        total_pop: i64,
        grain_prod_t: i64,
        epoch_index: usize,
        has_iron_pm: bool,
        war_mobilized_troops: i64,
        mapi_bonus_bps: i64,
    ) {
        self.base_mapi_bps = clamp_bps(
            7000 + (epoch_index as i64) * 250 + mapi_bonus_bps,
            4500,
            9500,
        );
        let pop_k = (total_pop / 100).max(1);
        let mut gdp = 0i64;
        for g in StrategicGood::ALL {
            let Some(st) = self.goods.get_mut(&g) else {
                continue;
            };
            let (buy, sell) = match g {
                StrategicGood::Grain => {
                    (pop_k * 28 + war_mobilized_troops / 10, grain_prod_t.max(10))
                }
                StrategicGood::Timber => {
                    (pop_k * 12 + (epoch_index as i64) * 8, 220 + st.stock / 3)
                }
                StrategicGood::StoneClay => {
                    (pop_k * 10 + (epoch_index as i64) * 6, 180 + st.stock / 3)
                }
                StrategicGood::Copper => (
                    if epoch_index >= 2 { 35 + pop_k * 3 } else { 8 },
                    if epoch_index >= 2 {
                        45 + st.stock / 4
                    } else {
                        10
                    },
                ),
                StrategicGood::Tin => (
                    if epoch_index >= 3 { 24 + pop_k * 2 } else { 4 },
                    if epoch_index >= 3 {
                        20 + st.stock / 5
                    } else {
                        5
                    },
                ),
                StrategicGood::Iron => (
                    if epoch_index >= 5 || has_iron_pm {
                        48 + war_mobilized_troops / 2 + pop_k * 3
                    } else {
                        5
                    },
                    if epoch_index >= 5 || has_iron_pm {
                        42 + st.stock / 4
                    } else {
                        6
                    },
                ),
                StrategicGood::Coal => (
                    if epoch_index >= 8 { 60 + pop_k * 5 } else { 2 },
                    if epoch_index >= 8 {
                        55 + st.stock / 4
                    } else {
                        2
                    },
                ),
                StrategicGood::Oil => (
                    if epoch_index >= 9 { 50 + pop_k * 4 } else { 0 },
                    if epoch_index >= 9 {
                        35 + st.stock / 5
                    } else {
                        0
                    },
                ),
            };
            st.buy_orders = buy.max(0);
            st.sell_orders = sell.max(0);
            st.recompute(g);
            gdp = gdp.saturating_add(st.sell_orders.saturating_mul(st.price_coins) / 4);
        }
        self.gdp_estimate = gdp.max(100);
    }

    pub fn set_tariff(&mut self, good: StrategicGood, tariff_bps: i64) {
        if let Some(st) = self.goods.get_mut(&good) {
            st.tariff_bps = clamp_bps(tariff_bps, -2500, 5000);
        }
    }

    #[must_use]
    pub fn shortage_count(&self) -> usize {
        self.goods
            .values()
            .filter(|st| st.shortage_penalty_bps > 0)
            .count()
    }

    /// Return the most expensive scarce good (`price_ratio_bps > 11500`) for AI trade targeting.
    #[must_use]
    pub fn most_needed_good(&self) -> Option<StrategicGood> {
        self.goods
            .iter()
            .filter(|(_, st)| st.buy_orders > st.sell_orders && st.price_ratio_bps >= 11_500)
            .max_by_key(|(_, st)| st.price_ratio_bps)
            .map(|(g, _)| *g)
    }

    /// Return the cheapest surplus good for AI export targeting.
    #[must_use]
    pub fn best_export_good(&self) -> Option<StrategicGood> {
        self.goods
            .iter()
            .filter(|(_, st)| st.sell_orders > st.buy_orders && st.stock > 20)
            .min_by_key(|(_, st)| st.price_ratio_bps)
            .map(|(g, _)| *g)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn vic3_price_formula_respects_exact_bounds() {
        assert_eq!(price_ratio_bps(100, 100), BPS_SCALE);
        assert_eq!(price_ratio_bps(300, 100), 17_500);
        assert_eq!(price_ratio_bps(100, 300), 2_500);
        assert_eq!(price_ratio_bps(150, 100), 13_750);
        assert_eq!(local_price_coins(100, 200, 7500), 125);
        assert_eq!(next_shortage_penalty_bps(0, 200, 100), 500);
        assert_eq!(next_shortage_penalty_bps(500, 200, 100), 1300);
        assert_eq!(next_shortage_penalty_bps(7000, 50, 0), 7500);
    }

    #[test]
    fn trade_route_conserves_volume_with_transit_loss() {
        let route = TradeRoute {
            id: 1,
            from_polity: 1,
            to_polity: 2,
            good: StrategicGood::Iron,
            volume: 1000,
            mode: TransportMode::River,
            active: true,
        };
        let (delivered, loss) = route.delivered_and_loss();
        assert_eq!(delivered + loss, 1000);
        assert_eq!(loss, 8);
    }
}
