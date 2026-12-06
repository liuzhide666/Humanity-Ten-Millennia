#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
《文明纪元：人类万年史》MODEL V2.5.1 (DEC-0009) 工程交接修订版参考引擎
修复 QA-V25-01 (直接指向 ../../packages/model-spec/v01_canonical_registry_v251.json)、
QA-V25-02 (仓库根目录直接可导入)、QA-V25-10 (三层存档分离核心状态与UI历史遥测完整恢复)。
"""

from __future__ import annotations
import copy
import hashlib
import json
import math
import os
import struct
from dataclasses import dataclass, field, asdict
from typing import Any, Dict, List, Optional, Tuple
import numpy as np


# 修复 QA-V25-01: 严格指向 Monorepo 实际注册表路径 packages/model-spec/v01_canonical_registry_v251.json
_THIS_DIR = os.path.dirname(os.path.abspath(__file__))
REGISTRY_PATH = os.path.normpath(
    os.path.join(_THIS_DIR, "..", "..", "packages", "model-spec", "v01_canonical_registry_v251.json")
)


def load_canonical_registry(path: str = REGISTRY_PATH) -> Dict[str, Any]:
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


class StreamId:
    CLIMATE = 1
    DEMOGRAPHY = 2
    CLEARING_TIEBREAK = 3


def derive_seed_128(world_seed: int, stream_id: int, quarter_index: int, entity_stable_id: int) -> int:
    if not (0 <= world_seed <= 0xFFFFFFFFFFFFFFFF):
        raise ValueError(f"world_seed must be uint64 [0, 2^64-1], got {world_seed}")
    payload = struct.pack(
        "<QQQQ",
        world_seed,
        stream_id & 0xFFFFFFFFFFFFFFFF,
        quarter_index & 0xFFFFFFFFFFFFFFFF,
        entity_stable_id & 0xFFFFFFFFFFFFFFFF,
    )
    digest = hashlib.blake2b(payload, digest_size=16, person=b"HTM_V01_RNG_251\x00").digest()
    return int.from_bytes(digest, byteorder="little", signed=False)


def derive_pcg64(world_seed: int, stream_id: int, quarter_index: int, entity_stable_id: int) -> np.random.Generator:
    return np.random.Generator(np.random.PCG64(derive_seed_128(world_seed, stream_id, quarter_index, entity_stable_id)))


def deterministic_tiebreak_key(world_seed: int, quarter_index: int, entity_stable_id: int) -> bytes:
    payload = struct.pack(
        "<QQQ",
        world_seed & 0xFFFFFFFFFFFFFFFF,
        quarter_index & 0xFFFFFFFFFFFFFFFF,
        entity_stable_id & 0xFFFFFFFFFFFFFFFF,
    )
    return hashlib.blake2b(payload, digest_size=16, person=b"HTM_V01_TIE_251\x00").digest()


def _f2hex(x: float) -> str:
    return float(x).hex()


def _hex2f(s: str) -> float:
    return float.fromhex(s)


@dataclass
class V01Config:
    model_identity: str
    registry_version: str
    world_seed: int
    dt_years: float
    kcal_demand_per_cap_q: float
    kcal_per_kg_grain: float
    kcal_per_kg_fresh: float
    grain_yield_base_kg_ha_yr: float
    grain_labor_cap_kg_worker_yr: float
    forage_max_kg_yr: float
    annual_spoilage_in: float
    annual_spoilage_over: float
    soil_rec_yr: float
    soil_dep_yr: float
    forest_regen_r_yr: float
    forest_max_m3: float
    tool_depreciation_q: float
    granary_max_cap_g: int
    clim_ar1_rho: float
    clim_sigma_q: float
    fert_nat_yr: float
    repro_slot_lo: int
    repro_slot_hi: int
    work_slot_lo: int
    work_slot_hi: int
    infant_mu_yr: float
    child_mu_yr: float
    adult_mu_yr: float
    senior_mu_yr: float
    open_399_mu_yr: float
    famine_alpha: float
    famine_gamma: float
    starvation_threshold_ratio: float
    starvation_max_mu_yr: float
    crowding_k_mu: float
    scarcity_adjust_k: float
    scarcity_reversion_lambda: float
    scarcity_clip_a: float
    scarcity_min: float
    scarcity_max: float
    tool_timber_m3: float
    tool_stone_kg: float
    tool_max_per_worker_q: float
    granary_timber_m3_per_ton: float
    granary_stone_kg_per_ton: float
    granary_labor_per_ton: float
    quarry_stone_kg_per_worker_q: float
    logging_timber_m3_per_worker_q: float
    fuel_m3_per_cap_yr: float
    factor_granary_reserve: bool = True
    factor_org_coord_bonus: bool = True
    strict_assertions: bool = True

    @property
    def spoilage_in_q(self) -> float:
        return 1.0 - ((1.0 - self.annual_spoilage_in) ** 0.25)

    @property
    def spoilage_over_q(self) -> float:
        return 1.0 - ((1.0 - self.annual_spoilage_over) ** 0.25)

    @classmethod
    def from_registry(cls, world_seed: int = 2026120601, **overrides) -> "V01Config":
        if not (0 <= world_seed <= 0xFFFFFFFFFFFFFFFF):
            raise ValueError(f"world_seed out of uint64 range: {world_seed}")
        reg = load_canonical_registry()
        p = reg["parameters"]
        io = reg["io_production_recipes"]
        kw = dict(
            model_identity=reg["model_identity"],
            registry_version=reg["registry_version"],
            world_seed=world_seed,
            dt_years=reg["time_step"]["dt_years"],
            kcal_demand_per_cap_q=p["kcal_demand_per_cap_q"]["value"],
            kcal_per_kg_grain=p["kcal_per_kg_grain"]["value"],
            kcal_per_kg_fresh=p["kcal_per_kg_fresh"]["value"],
            grain_yield_base_kg_ha_yr=p["grain_yield_base_kg_ha_yr"]["value"],
            grain_labor_cap_kg_worker_yr=p["grain_labor_cap_kg_worker_yr"]["value"],
            forage_max_kg_yr=p["forage_max_kg_yr"]["value"],
            annual_spoilage_in=p["annual_spoilage_in"]["value"],
            annual_spoilage_over=p["annual_spoilage_over"]["value"],
            soil_rec_yr=p["soil_rec_yr"]["value"],
            soil_dep_yr=p["soil_dep_yr"]["value"],
            forest_regen_r_yr=p["forest_regen_r_yr"]["value"],
            forest_max_m3=p["forest_max_m3"]["value"],
            tool_depreciation_q=p["tool_depreciation_q"]["value"],
            granary_max_cap_g=int(p["granary_max_cap_g"]["value"]),
            clim_ar1_rho=p["clim_ar1_rho"]["value"],
            clim_sigma_q=p["clim_sigma_q"]["value"],
            fert_nat_yr=p["fert_nat_yr"]["value"],
            repro_slot_lo=p["repro_age_slots"]["value"][0],
            repro_slot_hi=p["repro_age_slots"]["value"][1],
            work_slot_lo=p["working_age_slots"]["value"][0],
            work_slot_hi=p["working_age_slots"]["value"][1],
            infant_mu_yr=p["infant_mu_yr"]["value"],
            child_mu_yr=p["child_mu_yr"]["value"],
            adult_mu_yr=p["adult_mu_yr"]["value"],
            senior_mu_yr=p["senior_mu_yr"]["value"],
            open_399_mu_yr=p["open_399_mu_yr"]["value"],
            famine_alpha=p["famine_alpha"]["value"],
            famine_gamma=p["famine_gamma"]["value"],
            starvation_threshold_ratio=p["starvation_threshold_ratio"]["value"],
            starvation_max_mu_yr=p["starvation_max_mu_yr"]["value"],
            crowding_k_mu=p["crowding_k_mu"]["value"],
            scarcity_adjust_k=p["scarcity_adjust_k"]["value"],
            scarcity_reversion_lambda=p["scarcity_reversion_lambda"]["value"],
            scarcity_clip_a=p["scarcity_clip_a"]["value"],
            scarcity_min=p["scarcity_bounds"]["value"][0],
            scarcity_max=p["scarcity_bounds"]["value"][1],
            tool_timber_m3=io["tool_craft"]["timber_m3_per_unit"],
            tool_stone_kg=io["tool_craft"]["stone_kg_per_unit"],
            tool_max_per_worker_q=io["tool_craft"]["max_units_per_craft_worker_q"],
            granary_timber_m3_per_ton=io["granary_expand_per_ton"]["timber_m3_per_ton"],
            granary_stone_kg_per_ton=io["granary_expand_per_ton"]["stone_kg_per_ton"],
            granary_labor_per_ton=io["granary_expand_per_ton"]["build_labor_per_ton"],
            quarry_stone_kg_per_worker_q=io["stone_quarry"]["stone_kg_per_quarry_worker_q"],
            logging_timber_m3_per_worker_q=io["timber_logging"]["timber_m3_per_logging_worker_q"],
            fuel_m3_per_cap_yr=io["timber_logging"]["fuel_m3_per_cap_yr"],
        )
        kw.update(overrides)
        return cls(**kw)


@dataclass
class InstitutionalVector:
    C: float = 0.25
    P: float = 0.60
    A: float = 0.25
    R: float = 0.40
    U: float = 0.65

    def archetype_label(self) -> str:
        if self.C >= 0.55 and self.A >= 0.50:
            return "BUREAUCRATIC_PROTO_STATE"
        if self.C >= 0.45 and self.R >= 0.50 and self.P < 0.45:
            return "REDISTRIBUTIVE_CHIEFDOM"
        if self.P >= 0.60 and self.U >= 0.60 and self.A >= 0.30:
            return "COUNCIL_CONFEDERATION"
        if self.U >= 0.65 and self.C < 0.30:
            return "EGALITARIAN_COMMONS"
        return "HYBRID_POLITY"


@dataclass
class LaborAllocation:
    agr: float = 0.44
    forage: float = 0.16
    craft: float = 0.12
    build: float = 0.14
    public: float = 0.08
    knowledge: float = 0.06

    def normalized(self) -> "LaborAllocation":
        vals = [max(0.0, self.agr), max(0.0, self.forage), max(0.0, self.craft),
                max(0.0, self.build), max(0.0, self.public), max(0.0, self.knowledge)]
        s = sum(vals)
        if s <= 0.0:
            return LaborAllocation(0, 0, 0, 0, 0, 0)
        return LaborAllocation(*(v / s for v in vals))


@dataclass
class SettlementState:
    settlement_id: int
    name: str
    arable_ha: float
    cultivated_ha: float
    soil_fertility: float
    forest_m3: float
    timber_m3: float
    stone_deposit_kg: float
    stone_kg: float
    tools_units: float
    knowledge_stock: float = 1.0
    crop_biomass_g: int = 0
    granary_cap_g: int = 55_000_000
    grain_stock_g: int = 32_000_000
    age_quarters: np.ndarray = field(default_factory=lambda: np.zeros(400, dtype=np.int64))
    climate_w: float = 1.0
    inst: InstitutionalVector = field(default_factory=InstitutionalVector)
    labor_alloc: LaborAllocation = field(default_factory=LaborAllocation)
    # 可观察历史与 UI 遥测字段 (修复 QA-V25-10: 单独持久化并在读档时完整恢复)
    kcal_intake_per_cap_day: float = 2050.0
    last_births: int = 0
    last_deaths: int = 0
    last_build_split: Tuple[float, float, float] = (0.0, 0.0, 0.0)

    @property
    def total_pop(self) -> int:
        return int(self.age_quarters.sum())


@dataclass
class WorldState:
    quarter_index: int
    grain_scarcity_index: float
    settlements: List[SettlementState]

    @property
    def total_pop(self) -> int:
        return sum(s.total_pop for s in self.settlements)

    @property
    def total_grain_g(self) -> int:
        return sum(s.grain_stock_g for s in self.settlements)


def _encode_cfg_dict(cfg: V01Config) -> Dict[str, Any]:
    return {k: (_f2hex(v) if isinstance(v, float) else v) for k, v in asdict(cfg).items()}


def _decode_cfg_dict(d: Dict[str, Any]) -> V01Config:
    sample = asdict(V01Config.from_registry())
    return V01Config(**{k: (_hex2f(v) if isinstance(sample.get(k), float) and isinstance(v, str) else v) for k, v in d.items()})


def _encode_core_state_dict(state: WorldState) -> Dict[str, Any]:
    """核心演化状态 (用于计算 H_X 指纹)."""
    ordered = sorted(state.settlements, key=lambda s: s.settlement_id)
    return {
        "quarter_index": int(state.quarter_index),
        "grain_scarcity_index": _f2hex(state.grain_scarcity_index),
        "settlements": [
            {
                "settlement_id": int(s.settlement_id),
                "name": s.name,
                "arable_ha": _f2hex(s.arable_ha),
                "cultivated_ha": _f2hex(s.cultivated_ha),
                "soil_fertility": _f2hex(s.soil_fertility),
                "forest_m3": _f2hex(s.forest_m3),
                "timber_m3": _f2hex(s.timber_m3),
                "stone_deposit_kg": _f2hex(s.stone_deposit_kg),
                "stone_kg": _f2hex(s.stone_kg),
                "tools_units": _f2hex(s.tools_units),
                "knowledge_stock": _f2hex(s.knowledge_stock),
                "crop_biomass_g": int(s.crop_biomass_g),
                "granary_cap_g": int(s.granary_cap_g),
                "grain_stock_g": int(s.grain_stock_g),
                "climate_w": _f2hex(s.climate_w),
                "inst": {k: _f2hex(v) for k, v in asdict(s.inst).items()},
                "labor_alloc": {k: _f2hex(v) for k, v in asdict(s.labor_alloc).items()},
                "age_quarters": [int(x) for x in s.age_quarters.tolist()],
            }
            for s in ordered
        ],
    }


def _encode_ui_telemetry_dict(state: WorldState) -> Dict[str, Any]:
    """UI 与历史遥测状态 (修复 QA-V25-10: 与核心状态分离保存, 读档零丢失)."""
    ordered = sorted(state.settlements, key=lambda s: s.settlement_id)
    return {
        str(s.settlement_id): {
            "kcal_intake_per_cap_day": _f2hex(s.kcal_intake_per_cap_day),
            "last_births": int(s.last_births),
            "last_deaths": int(s.last_deaths),
            "last_build_split": [_f2hex(x) for x in s.last_build_split],
        }
        for s in ordered
    }


def _decode_state_dict(d: Dict[str, Any], ui_tel: Optional[Dict[str, Any]] = None) -> WorldState:
    settlements = []
    for sd in d["settlements"]:
        sid = int(sd["settlement_id"])
        t = (ui_tel or {}).get(str(sid), {})
        lbs = t.get("last_build_split")
        settlements.append(
            SettlementState(
                settlement_id=sid,
                name=sd["name"],
                arable_ha=_hex2f(sd["arable_ha"]),
                cultivated_ha=_hex2f(sd["cultivated_ha"]),
                soil_fertility=_hex2f(sd["soil_fertility"]),
                forest_m3=_hex2f(sd["forest_m3"]),
                timber_m3=_hex2f(sd["timber_m3"]),
                stone_deposit_kg=_hex2f(sd["stone_deposit_kg"]),
                stone_kg=_hex2f(sd["stone_kg"]),
                tools_units=_hex2f(sd["tools_units"]),
                knowledge_stock=_hex2f(sd["knowledge_stock"]),
                crop_biomass_g=int(sd["crop_biomass_g"]),
                granary_cap_g=int(sd["granary_cap_g"]),
                grain_stock_g=int(sd["grain_stock_g"]),
                climate_w=_hex2f(sd["climate_w"]),
                inst=InstitutionalVector(**{k: _hex2f(v) for k, v in sd["inst"].items()}),
                labor_alloc=LaborAllocation(**{k: _hex2f(v) for k, v in sd["labor_alloc"].items()}),
                age_quarters=np.array(sd["age_quarters"], dtype=np.int64),
                kcal_intake_per_cap_day=_hex2f(t["kcal_intake_per_cap_day"]) if "kcal_intake_per_cap_day" in t else 2050.0,
                last_births=int(t.get("last_births", 0)),
                last_deaths=int(t.get("last_deaths", 0)),
                last_build_split=tuple(_hex2f(x) for x in lbs) if lbs else (0.0, 0.0, 0.0),
            )
        )
    return WorldState(int(d["quarter_index"]), _hex2f(d["grain_scarcity_index"]), settlements)


def hash_world_state(state: WorldState) -> str:
    raw = json.dumps(_encode_core_state_dict(state), sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def hash_model_config(cfg: V01Config) -> str:
    raw = json.dumps(_encode_cfg_dict(cfg), sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def hash_full_snapshot(state: WorldState, cfg: V01Config) -> Dict[str, str]:
    hx = hash_world_state(state)
    hm = hash_model_config(cfg)
    hs = hashlib.sha256(f"{hx}|{hm}|{state.quarter_index}".encode("utf-8")).hexdigest()
    return {"H_X": hx, "H_M": hm, "H_snapshot": hs}


def serialize_snapshot(state: WorldState, cfg: V01Config) -> str:
    """三类数据独立持久化: 核心演化状态 state + 全量模型配置 config + UI 历史遥测 ui_telemetry."""
    payload = {
        "hashes": hash_full_snapshot(state, cfg),
        "config": _encode_cfg_dict(cfg),
        "state": _encode_core_state_dict(state),
        "ui_telemetry": _encode_ui_telemetry_dict(state),
    }
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def deserialize_snapshot(raw_json: str) -> Tuple[WorldState, V01Config]:
    payload = json.loads(raw_json)
    state = _decode_state_dict(payload["state"], payload.get("ui_telemetry"))
    cfg = _decode_cfg_dict(payload["config"])
    if hash_full_snapshot(state, cfg) != payload["hashes"]:
        raise ValueError("Snapshot integrity hash mismatch!")
    return state, cfg


def build_initial_age_pyramid(total_pop: int) -> np.ndarray:
    if total_pop <= 0:
        return np.zeros(400, dtype=np.int64)
    ages_yr = np.arange(400) * 0.25
    weights = np.exp(-0.040 * ages_yr)
    weights[0:4] *= 1.10
    probs = weights / weights.sum()
    raw = probs * total_pop
    floors = np.floor(raw).astype(np.int64)
    rem = int(total_pop - floors.sum())
    if rem > 0:
        floors[np.argsort(-(raw - floors))[:rem]] += 1
    assert int(floors.sum()) == total_pop
    return floors


def create_world_from_registry(cfg: Optional[V01Config] = None) -> WorldState:
    reg = load_canonical_registry()
    la = reg["default_labor_allocation"]
    default_alloc = LaborAllocation(la["agr"], la["forage"], la["craft"], la["build"], la["public"], la["knowledge"])
    settlements = []
    for sd in reg["initial_settlements"]:
        settlements.append(
            SettlementState(
                settlement_id=int(sd["settlement_id"]),
                name=sd["name"],
                arable_ha=float(sd["arable_ha"]),
                cultivated_ha=float(sd["cultivated_ha"]),
                soil_fertility=float(sd["soil_fertility"]),
                forest_m3=float(sd["forest_m3"]),
                timber_m3=float(sd["timber_m3"]),
                stone_deposit_kg=float(sd["stone_deposit_kg"]),
                stone_kg=float(sd["stone_kg"]),
                tools_units=float(sd["tools_units"]),
                granary_cap_g=int(sd["granary_cap_g"]),
                grain_stock_g=int(sd["grain_stock_g"]),
                age_quarters=build_initial_age_pyramid(int(sd["init_pop"])),
                inst=InstitutionalVector(**sd["init_inst"]),
                labor_alloc=copy.deepcopy(default_alloc),
            )
        )
    return WorldState(quarter_index=0, grain_scarcity_index=1.0, settlements=settlements)


def apply_two_tier_granary_spoilage(stock_g: int, cap_g: int, r_in: float, r_over: float) -> Tuple[int, int]:
    if stock_g <= 0:
        return 0, 0
    in_g = min(stock_g, cap_g)
    over_g = max(0, stock_g - cap_g)
    spoiled_total = min(stock_g, int(round(in_g * r_in)) + int(round(over_g * r_over)))
    return stock_g - spoiled_total, spoiled_total


def hamilton_integer_apportion(orders: Dict[int, int], total_allocated: int, world_seed: int, quarter_index: int) -> Dict[int, int]:
    total_req = sum(orders.values())
    if total_req <= 0 or total_allocated <= 0:
        return {eid: 0 for eid in orders}
    target = min(total_allocated, total_req)
    if target == total_req:
        return dict(orders)
    floors: Dict[int, int] = {}
    remainders: List[Tuple[int, bytes, int]] = []
    for eid, req in orders.items():
        q_val, r_val = divmod(req * target, total_req)
        floors[eid] = q_val
        remainders.append((-r_val, deterministic_tiebreak_key(world_seed, quarter_index, eid), eid))
    rem_units = target - sum(floors.values())
    remainders.sort(key=lambda x: (x[0], x[1]))
    for i in range(rem_units):
        floors[remainders[i][2]] += 1
    assert sum(floors.values()) == target
    return floors


def clear_market_integer(
    buy_order_list: List[Tuple[int, int]],
    sell_order_list: List[Tuple[int, int]],
    world_seed: int,
    quarter_index: int,
) -> Tuple[Dict[int, int], Dict[int, int], int, int]:
    buys: Dict[int, int] = {}
    for eid, qty in buy_order_list:
        if qty > 0:
            buys[eid] = buys.get(eid, 0) + int(qty)
    sells: Dict[int, int] = {}
    for eid, qty in sell_order_list:
        if qty > 0:
            sells[eid] = sells.get(eid, 0) + int(qty)
    total_D = sum(buys.values())
    total_S = sum(sells.values())
    traded = min(total_D, total_S)
    bought = hamilton_integer_apportion(buys, traded, world_seed, quarter_index)
    sold = hamilton_integer_apportion(sells, traded, world_seed, quarter_index)
    assert sum(bought.values()) == sum(sold.values()) == traded
    return bought, sold, total_D, total_S


def advance_age_quarters_exact(
    age_quarters: np.ndarray,
    kcal_ratio: float,
    crowding_ratio: float,
    rng: np.random.Generator,
    cfg: V01Config,
) -> Tuple[np.ndarray, int, int]:
    assert age_quarters.shape == (400,) and age_quarters.dtype == np.int64
    prev_pop = int(age_quarters.sum())
    if prev_pop == 0:
        return np.zeros(400, dtype=np.int64), 0, 0

    h = max(0.0, min(1.0, 1.0 - kcal_ratio))
    famine_mult = 1.0 + cfg.famine_alpha * (h ** cfg.famine_gamma)
    crowd_mult = 1.0 + cfg.crowding_k_mu * max(0.0, crowding_ratio - 1.0)

    if kcal_ratio < cfg.starvation_threshold_ratio:
        sev = (cfg.starvation_threshold_ratio - max(0.0, kcal_ratio)) / cfg.starvation_threshold_ratio
        mu_starve_yr = cfg.starvation_max_mu_yr * (sev ** 2)
    else:
        mu_starve_yr = 0.0

    mu_yr = np.empty(400, dtype=np.float64)
    mu_yr[0:4] = cfg.infant_mu_yr
    mu_yr[4:60] = cfg.child_mu_yr
    mu_yr[60:200] = cfg.adult_mu_yr
    senior_ages = np.arange(200, 399) * 0.25 - 50.0
    mu_yr[200:399] = cfg.senior_mu_yr * np.exp(0.048 * senior_ages)
    mu_yr[399] = cfg.open_399_mu_yr

    total_hazard_yr = mu_yr * famine_mult * crowd_mult + mu_starve_yr
    q_death = np.clip(1.0 - np.exp(-cfg.dt_years * total_hazard_yr), 0.0, 1.0)
    deaths_arr = np.zeros(400, dtype=np.int64)
    nz = age_quarters > 0
    if np.any(nz):
        deaths_arr[nz] = rng.binomial(age_quarters[nz], q_death[nz])
    surv = age_quarters - deaths_arr
    total_deaths = int(deaths_arr.sum())

    repro_women = int(surv[cfg.repro_slot_lo:cfg.repro_slot_hi].sum()) * 0.5
    nutr_fert_mod = 0.0 if kcal_ratio < 0.35 else max(0.10, min(1.08, kcal_ratio ** 1.2))
    lam_births = repro_women * cfg.fert_nat_yr * cfg.dt_years * nutr_fert_mod
    births = int(rng.poisson(lam_births)) if lam_births > 0 else 0

    nxt = np.zeros(400, dtype=np.int64)
    nxt[0] = births
    nxt[1:399] = surv[0:398]
    nxt[399] = surv[398] + surv[399]
    assert int(nxt.sum()) == prev_pop + births - total_deaths
    return nxt, births, total_deaths


def step_quarter(
    state: WorldState,
    cfg: V01Config,
    forced_climate_w: Optional[float] = None,
) -> Dict[str, Any]:
    q = state.quarter_index
    season = q % 4
    prev_pop = state.total_pop
    prev_grain_g = state.total_grain_g
    snap_settlements = copy.deepcopy(state.settlements)

    next_w: Dict[int, float] = {}
    for s in snap_settlements:
        if forced_climate_w is not None:
            w = float(forced_climate_w)
        else:
            rng_c = derive_pcg64(cfg.world_seed, StreamId.CLIMATE, q, s.settlement_id)
            w = max(0.15, min(1.35, 1.0 + cfg.clim_ar1_rho * (s.climate_w - 1.0) + float(rng_c.normal(0.0, cfg.clim_sigma_q))))
        next_w[s.settlement_id] = w

    prod_grain_g: Dict[int, int] = {}
    next_biomass_g: Dict[int, int] = {}
    prod_fresh_g: Dict[int, int] = {}
    labor_used: Dict[int, Dict[str, float]] = {}

    for s in snap_settlements:
        sid = s.settlement_id
        w = next_w[sid]
        L_avail = float(s.age_quarters[cfg.work_slot_lo:cfg.work_slot_hi].sum())
        alloc = s.labor_alloc.normalized()

        admin_share = max(0.02, min(0.22, 0.02 + 0.10 * s.inst.A + 0.08 * s.inst.C - 0.05 * s.inst.U))
        eff_public = max(alloc.public, admin_share)
        rem_share = max(0.0, 1.0 - eff_public)
        non_pub_sum = max(1e-9, alloc.agr + alloc.forage + alloc.craft + alloc.build + alloc.knowledge)
        L_agr = L_avail * rem_share * (alloc.agr / non_pub_sum)
        L_for = L_avail * rem_share * (alloc.forage / non_pub_sum)
        L_craft = L_avail * rem_share * (alloc.craft / non_pub_sum)
        L_build = L_avail * rem_share * (alloc.build / non_pub_sum)
        L_pub = L_avail * eff_public
        L_know = L_avail * rem_share * (alloc.knowledge / non_pub_sum)
        assert (L_agr + L_for + L_craft + L_build + L_pub + L_know) <= L_avail + 1e-6
        labor_used[sid] = {"agr": L_agr, "forage": L_for, "craft": L_craft, "build": L_build, "public": L_pub, "knowledge": L_know}

        coord_bonus = (0.14 * s.inst.C + 0.12 * s.inst.P * s.inst.U) if cfg.factor_org_coord_bonus else 0.0
        tool_mult = 0.65 + 0.50 * min(1.5, s.tools_units / max(L_agr, 1.0)) if L_agr > 0 else 0.0
        know_mult = 1.0 + 0.18 * math.log1p(max(0.0, s.knowledge_stock - 1.0))

        cur_B = s.crop_biomass_g
        harvest_g = 0
        if season == 0:
            if L_agr > 0.0 and s.cultivated_ha > 0.0 and s.soil_fertility > 0.0:
                pot_land_g = s.cultivated_ha * cfg.grain_yield_base_kg_ha_yr * s.soil_fertility * 1000.0
                pot_labor_g = L_agr * cfg.grain_labor_cap_kg_worker_yr * 1000.0
                cur_B = int(round(min(pot_land_g, pot_labor_g) * tool_mult * know_mult * (1.0 + coord_bonus) * 0.55 * (w ** 0.5)))
            else:
                cur_B = 0
        elif season == 1:
            if cur_B > 0 and L_agr > 0.0:
                tend_factor = min(1.15, (L_agr / max(s.cultivated_ha * 0.45, 1.0)) ** 0.35)
                cur_B = cur_B + int(round(cur_B * 0.85 * tend_factor * (w ** 0.75)))
            else:
                cur_B = int(round(cur_B * 0.60))
        elif season == 2:
            if cur_B > 0 and L_agr > 0.0:
                reap_cap_g = int(round(L_agr * cfg.grain_labor_cap_kg_worker_yr * 1.40 * tool_mult * 1000.0))
                harvest_g = min(cur_B, reap_cap_g)
            cur_B = 0
        else:
            cur_B = 0

        prod_grain_g[sid] = harvest_g
        next_biomass_g[sid] = cur_B

        if L_for <= 0.0 or s.forest_m3 <= 0.0:
            f_q_g = 0
        else:
            forest_ratio = min(1.2, s.forest_m3 / max(cfg.forest_max_m3 * 0.65, 1.0))
            f_q_g = int(round((cfg.forage_max_kg_yr * cfg.dt_years) * (forest_ratio ** 0.5) * ((L_for / 22.0) ** 0.6) * (w ** 0.5) * 1000.0))
        prod_fresh_g[sid] = f_q_g

    buy_orders: List[Tuple[int, int]] = []
    sell_orders: List[Tuple[int, int]] = []
    q_to_harvest = (2 - season) % 4 or 4

    for s in snap_settlements:
        sid = s.settlement_id
        pop = s.total_pop
        if pop <= 0:
            continue
        kcal_need_q = pop * cfg.kcal_demand_per_cap_q
        fresh_kcal = (prod_fresh_g[sid] / 1000.0) * cfg.kcal_per_kg_fresh
        grain_need_q_g = int(math.ceil(max(0.0, (kcal_need_q - fresh_kcal) / cfg.kcal_per_kg_grain) * 1000.0))
        avail_g = s.grain_stock_g + prod_grain_g[sid]
        reserve_q = (1.2 + 3.5 * s.inst.R) if cfg.factor_granary_reserve else 1.0
        target_buffer_g = int(round(grain_need_q_g * max(q_to_harvest, reserve_q)))

        if avail_g < grain_need_q_g * 1.15:
            buy_orders.append((sid, int(grain_need_q_g * 1.25) - avail_g))
        elif avail_g > target_buffer_g:
            sell_orders.append((sid, int((avail_g - target_buffer_g) * 0.45)))

    bought_g, sold_g, total_D_g, total_S_g = clear_market_integer(buy_orders, sell_orders, cfg.world_seed, q)

    eps_g = 250_000.0
    excess_ratio = (total_D_g - total_S_g) / max(float(total_D_g + total_S_g), eps_g)
    reversion = -cfg.scarcity_reversion_lambda * math.log(max(state.grain_scarcity_index, 0.05))
    clamped_exp = max(-cfg.scarcity_clip_a, min(cfg.scarcity_clip_a, cfg.scarcity_adjust_k * excess_ratio + reversion))
    state.grain_scarcity_index = max(cfg.scarcity_min, min(cfg.scarcity_max, state.grain_scarcity_index * math.exp(clamped_exp)))

    total_births = total_deaths = total_produced_g = total_consumed_g = total_spoiled_g = 0
    pop_weighted_kcal_num = 0.0
    pop_weighted_kcal_den = 0

    for s in state.settlements:
        sid = s.settlement_id
        s.climate_w = next_w[sid]
        s.crop_biomass_g = next_biomass_g[sid]
        L = labor_used[sid]
        g_prod = prod_grain_g[sid]
        f_prod = prod_fresh_g[sid]
        g_buy = bought_g.get(sid, 0)
        g_sell = sold_g.get(sid, 0)
        total_produced_g += g_prod

        pop = s.total_pop
        kcal_need = pop * cfg.kcal_demand_per_cap_q
        fresh_kcal_used = min(kcal_need, (f_prod / 1000.0) * cfg.kcal_per_kg_fresh)
        rem_kcal_need = max(0.0, kcal_need - fresh_kcal_used)

        avail_g = s.grain_stock_g + g_prod + g_buy - g_sell
        assert avail_g >= 0
        req_grain_g = int(round((rem_kcal_need / cfg.kcal_per_kg_grain) * 1000.0))
        consumed_g = min(avail_g, req_grain_g)
        pre_spoil_g = avail_g - consumed_g

        spoil_red = (0.38 * s.inst.A) if cfg.factor_granary_reserve else 0.0
        eff_r_in = cfg.spoilage_in_q * (1.0 - spoil_red)
        retained_g, spoiled_g = apply_two_tier_granary_spoilage(pre_spoil_g, s.granary_cap_g, eff_r_in, cfg.spoilage_over_q)
        s.grain_stock_g = retained_g
        total_consumed_g += consumed_g
        total_spoiled_g += spoiled_g

        total_kcal_used = fresh_kcal_used + (consumed_g / 1000.0) * cfg.kcal_per_kg_grain
        kcal_ratio = (total_kcal_used / kcal_need) if kcal_need > 0 else 1.0
        s.kcal_intake_per_cap_day = (total_kcal_used / (pop * 91.25)) if pop > 0 else 0.0
        pop_weighted_kcal_num += s.kcal_intake_per_cap_day * pop
        pop_weighted_kcal_den += pop

        crowding_ratio = pop / max(s.arable_ha * 3.0, 1.0)
        rng_d = derive_pcg64(cfg.world_seed, StreamId.DEMOGRAPHY, q, sid)
        nxt_ages, births, deaths = advance_age_quarters_exact(s.age_quarters, kcal_ratio, crowding_ratio, rng_d, cfg)
        s.age_quarters = nxt_ages
        s.last_births = births
        s.last_deaths = deaths
        total_births += births
        total_deaths += deaths

        L_build_avail = L["build"]
        L_const = 0.0
        if cfg.factor_granary_reserve and s.granary_cap_g < cfg.granary_max_cap_g and retained_g > s.granary_cap_g * 0.72 and L_build_avail >= 2.0:
            room_tons = (cfg.granary_max_cap_g - s.granary_cap_g) / 1_000_000.0
            max_const_labor = L_build_avail * 0.50
            can_tons = min(
                4.0,
                room_tons,
                s.timber_m3 / cfg.granary_timber_m3_per_ton,
                s.stone_kg / cfg.granary_stone_kg_per_ton,
                max_const_labor / cfg.granary_labor_per_ton,
            )
            if can_tons >= 0.5:
                L_const = can_tons * cfg.granary_labor_per_ton
                s.timber_m3 -= can_tons * cfg.granary_timber_m3_per_ton
                s.stone_kg -= can_tons * cfg.granary_stone_kg_per_ton
                s.granary_cap_g = min(cfg.granary_max_cap_g, s.granary_cap_g + int(round(can_tons * 1_000_000)))

        L_rem_build = max(0.0, L_build_avail - L_const)
        if s.forest_m3 <= 0.0 and s.stone_deposit_kg <= 0.0:
            L_log, L_quarry = 0.0, 0.0
        elif s.stone_deposit_kg <= 0.0:
            L_log, L_quarry = L_rem_build, 0.0
        elif s.forest_m3 <= 0.0:
            L_log, L_quarry = 0.0, L_rem_build
        else:
            log_share = 0.55 if s.timber_m3 < 60.0 else 0.45
            L_log = L_rem_build * log_share
            L_quarry = L_rem_build - L_log

        assert (L_const + L_log + L_quarry) <= L_build_avail + 1e-6
        s.last_build_split = (L_const, L_log, L_quarry)

        fuel_cut_m3 = pop * cfg.fuel_m3_per_cap_yr * cfg.dt_years
        log_req_m3 = L_log * cfg.logging_timber_m3_per_worker_q
        actual_cut_m3 = min(s.forest_m3, fuel_cut_m3 + log_req_m3)
        forest_regen = cfg.dt_years * cfg.forest_regen_r_yr * (1.0 + 0.15 * s.inst.U) * s.forest_m3 * (1.0 - s.forest_m3 / cfg.forest_max_m3)
        s.forest_m3 = max(0.0, min(cfg.forest_max_m3, s.forest_m3 + forest_regen - actual_cut_m3))
        s.timber_m3 = max(0.0, s.timber_m3 + max(0.0, actual_cut_m3 - fuel_cut_m3))

        quarry_kg = min(s.stone_deposit_kg, L_quarry * cfg.quarry_stone_kg_per_worker_q)
        s.stone_deposit_kg = max(0.0, s.stone_deposit_kg - quarry_kg)
        s.stone_kg = max(0.0, s.stone_kg + quarry_kg)

        max_by_labor = L["craft"] * cfg.tool_max_per_worker_q * (1.0 + 0.10 * math.log1p(max(0.0, s.knowledge_stock - 1.0)))
        max_by_timber = s.timber_m3 / cfg.tool_timber_m3 if cfg.tool_timber_m3 > 0 else 0.0
        max_by_stone = s.stone_kg / cfg.tool_stone_kg if cfg.tool_stone_kg > 0 else 0.0
        new_tools = max(0.0, min(max_by_labor, max_by_timber, max_by_stone))
        s.timber_m3 = max(0.0, s.timber_m3 - new_tools * cfg.tool_timber_m3)
        s.stone_kg = max(0.0, s.stone_kg - new_tools * cfg.tool_stone_kg)
        s.tools_units = max(0.0, s.tools_units * (1.0 - cfg.tool_depreciation_q) + new_tools)

        if L["knowledge"] > 0.0:
            s.knowledge_stock = min(5.0, s.knowledge_stock + 0.0007 * math.sqrt(L["knowledge"]) * (0.85 + 0.30 * s.inst.P))
        else:
            s.knowledge_stock = max(1.0, s.knowledge_stock * 0.999)

        u_ratio = s.cultivated_ha / max(s.arable_ha, 1.0)
        dF = cfg.dt_years * (cfg.soil_rec_yr * (1.15 - 0.55 * u_ratio) * (1.10 - s.soil_fertility) - cfg.soil_dep_yr * (u_ratio ** 1.3) * 0.25)
        s.soil_fertility = max(0.25, min(1.25, s.soil_fertility + dF))
        if pop > 0:
            target_cult = min(s.arable_ha * 0.92, max(20.0, pop * 0.44))
            s.cultivated_ha += 0.04 * (target_cult - s.cultivated_ha)

        stock_cov_q = retained_g / max(req_grain_g, 1)
        if pop > 0:
            dC = 0.0025 * (s.inst.C - 0.35) * (min(3.0, stock_cov_q) - 1.0) - 0.0020 * (s.inst.U - 0.55)
            dP = 0.0020 * (s.inst.U - s.inst.C) + 0.0010 * (s.knowledge_stock - 1.0) * (1.0 - s.inst.C)
            dA = 0.0018 * (pop / 300.0 - 0.5) * (0.5 * s.inst.C + 0.5 * s.inst.P) - 0.0010 * max(0.0, 1.0 - kcal_ratio)
            dR = 0.0020 * (min(3.5, stock_cov_q) - 1.5) * (0.6 * s.inst.C + 0.4 * s.inst.P) if cfg.factor_granary_reserve else -0.001
            dU = 0.0022 * (s.inst.P - s.inst.C) - 0.0015 * max(0.0, s.inst.C - 0.45)
            s.inst.C = max(0.05, min(0.95, s.inst.C + dC))
            s.inst.P = max(0.05, min(0.95, s.inst.P + dP))
            s.inst.A = max(0.05, min(0.95, s.inst.A + dA))
            s.inst.R = max(0.05, min(0.95, s.inst.R + dR))
            s.inst.U = max(0.05, min(0.95, s.inst.U + dU))

        if stock_cov_q < 2.0:
            s.labor_alloc = LaborAllocation(0.50, 0.18, 0.10, 0.10, 0.07, 0.05)
        elif stock_cov_q > 4.0:
            s.labor_alloc = LaborAllocation(0.38, 0.12, 0.16, 0.14, 0.10, 0.10)
        else:
            s.labor_alloc = LaborAllocation(0.44, 0.15, 0.13, 0.13, 0.08, 0.07)

    if len(state.settlements) >= 2:
        starving = [s for s in state.settlements if s.total_pop > 20 and s.kcal_intake_per_cap_day < 1650.0]
        surplus = [s for s in state.settlements if s.grain_stock_g > 15_000_000 and s.kcal_intake_per_cap_day >= 1950.0]
        if starving and surplus:
            target_s = sorted(surplus, key=lambda x: (-x.grain_stock_g, x.settlement_id))[0]
            for src_s in sorted(starving, key=lambda x: x.settlement_id):
                if src_s.settlement_id == target_s.settlement_id:
                    continue
                for slot in range(80, 160):
                    if src_s.age_quarters[slot] > 0:
                        src_s.age_quarters[slot] -= 1
                        target_s.age_quarters[slot] += 1
                        break

    next_pop = state.total_pop
    next_grain_g = state.total_grain_g
    pop_err = next_pop - (prev_pop + total_births - total_deaths)
    grain_err_g = next_grain_g - (prev_grain_g + total_produced_g - total_consumed_g - total_spoiled_g)

    if cfg.strict_assertions:
        assert pop_err == 0, f"Population conservation failed: err={pop_err}"
        assert grain_err_g == 0, f"Grain conservation failed: err_g={grain_err_g}"

    state.quarter_index += 1
    pop_weighted_kcal = (pop_weighted_kcal_num / pop_weighted_kcal_den) if pop_weighted_kcal_den > 0 else 0.0
    return {
        "quarter": q,
        "year_offset": round(q * cfg.dt_years, 2),
        "season": season,
        "total_pop": next_pop,
        "births": total_births,
        "deaths": total_deaths,
        "pop_err": pop_err,
        "total_grain_kg": round(next_grain_g / 1000.0, 3),
        "grain_err_g": grain_err_g,
        "grain_scarcity_index": round(state.grain_scarcity_index, 6),
        "pop_weighted_kcal_day": round(pop_weighted_kcal, 2),
        "distinct_archetypes_count": len(set(s.inst.archetype_label() for s in state.settlements)),
    }
