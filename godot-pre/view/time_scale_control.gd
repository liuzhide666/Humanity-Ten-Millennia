class_name TimeScaleControl
extends RefCounted
## Manual four-tier time granularity helper synchronized with `civ_protocol::v2::StepGranularity`.

const START_YEAR := -8000
const MAX_QUARTER := 40000
const SEASONS := ["春", "夏", "秋", "冬"]

const MODES := [
	{"id": 0, "key": "QUARTER", "quarters": 1, "label": "逐季 (0.25年)", "short": "逐季"},
	{"id": 1, "key": "YEAR", "quarters": 4, "label": "按年 (1年)", "short": "按年"},
	{"id": 2, "key": "FIVE_YEARS", "quarters": 20, "label": "五年巡航", "short": "5年"},
	{"id": 3, "key": "DECADE", "quarters": 40, "label": "十年巡航", "short": "10年"},
]

static func mode_by_id(granularity_id: int) -> Dictionary:
	for entry in MODES:
		if entry["id"] == granularity_id:
			return entry
	return MODES[0]

static func step_quarters(granularity_id: int) -> int:
	return int(mode_by_id(granularity_id)["quarters"])

static func align_quarter(current_quarter: int, granularity_id: int) -> int:
	if granularity_id == 0:
		return current_quarter
	var rem := posmod(current_quarter, 4)
	return current_quarter if rem == 0 else current_quarter + (4 - rem)

static func next_quarter(current_quarter: int, granularity_id: int) -> int:
	var aligned := align_quarter(current_quarter, granularity_id)
	return mini(MAX_QUARTER, aligned + step_quarters(granularity_id))

static func format_calendar_zh(quarter_index: int, granularity_id: int) -> String:
	var raw_year := START_YEAR + int(quarter_index / 4)
	var year := raw_year + 1 if raw_year >= 0 else raw_year
	var era_year := "公元前 %d 年" % absi(year) if year < 0 else "公元 %d 年" % year
	if granularity_id == 0:
		var season_idx := posmod(quarter_index, 4)
		return "%s · %s" % [era_year, SEASONS[season_idx]]
	return "%s · 岁次" % era_year

static func is_cruise_mode(granularity_id: int) -> bool:
	return granularity_id >= 1
