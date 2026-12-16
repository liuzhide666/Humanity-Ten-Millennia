extends RefCounted
## Presentation only. No gameplay fallback values are supplied for missing measurements.
const TERMS := {
	"reserve":"储备目标", "link":"联系意向", "unlink":"撤回联系", "auto":"自动代理",
	"automation":"授权变更", "guardrail":"覆盖护栏", "respond":"情境应对",
	"institution":"自治提案", "administration":"行政提案", "resume":"人工继续",
	"Manual":"手动", "Assisted":"辅助", "Delegated":"委托",
	"ShadowApplied":"影子执行成功", "Queued":"已排队，尚未执行", "Approved":"通过仲裁，待执行",
	"ExecutionFailed":"执行失败", "Rejected":"已拒绝", "SupersededByHuman":"人工覆盖",
	"Resumed":"已继续", "None":"", "ManualTakeover":"已撤销委托",
	"InvalidCorridorEndpoints":"不能连接自身，或目标不属于当前地区",
	"ConflictingSameSlotCommand":"本季同一目标已有更高优先级命令",
	"DuplicateIdPayloadMismatch":"同一编号出现不同内容", "WrongQuarter":"已错过可执行季度",
	"CumulativeProposalLimit":"累计提案不能超过 ±25 个百分点", "GovernanceCapacity":"治理点不足",
	"LegitimacyTooLow":"合法性不足且没有合格运动支持", "SituationUnavailable":"情境不属于本邦或已不可回应",
	"OutsideDelegatedScope":"超出委托范围", "AwaitingEffectiveQuarter":"未到生效季度",
	"ValueOutOfBounds":"超出允许范围", "InvalidApproach":"该阶段不可选此方案",
	"Maintain":"维持现状", "InstitutionalConsolidation":"行政整合", "PromoteCorridor":"发展联系",
	"EmergencyRationing":"应急保粮", "ExpandReserve":"扩充储备",
	"FoodSecurity":"粮食保障", "KnowledgeExpansion":"知识扩展", "CooperativeNetwork":"区域协作",
	"StableGovernance":"稳定治理", "NO_POSITIVE_CANDIDATE_EXPLICIT_NO_OP":"无正效用方案，本季不行动",
	"UNAUTHORIZED_OR_NO_VALID_TARGET":"权限不足或无有效目标", "NON_POSITIVE_UTILITY_NO_OP":"净效用非正",
	"ProlongedDroughtGranaryCrisis":"粮食危机", "PopulationOutflowCrisis":"人口外流",
	"ConfederationToEarlyKingship":"政治组织变化", "TradeCorridorContestation":"区域交换争议",
	"Dormant":"潜伏", "Escalating":"升级", "Climax":"高潮", "Resolved":"已解决",
	"MISSING_APPROVED_MARKET_SPREAD_PROXY":"未知：无获准市场价差信号", "UNKNOWN_CORRIDOR_CONGESTION":"未知：无线路拥挤数据",
	"MISSING_MIGRATION_OBSERVATION":"未知：迁移观测不完整", "UNKNOWN_NEIGHBOR_WELFARE_OR_CONTROL":"未知：邻邦福祉或控制度资料不足",
	"MISSING_CONSUMPTION_FOR_COVERAGE":"未知：缺消费量", "OBSERVED_DEFICIT_AND_LOW_COVERAGE":"检查粮食收支及口粮覆盖",
	"OUTFLOW_WITH_WELFARE_GAP_AND_DECLINING_CONTROL":"检查外流、邻邦热量差及控制度变化",
	"OBSERVED_INSTITUTIONAL_CENTRALIZATION":"检查聚落数量、集中度与控制度", "IN_COOLDOWN":"冷却中",
	"INIT_DORMANT":"等待首季观测", "production":"生产", "market_net":"市场净流入", "consumption":"消费", "spoilage":"仓储损耗"
}
const LABOR := ["农业","采集","工艺","建设","公共","知识"]
const DIMENSIONS := ["集中","参与","行政","再分配","地方自治"]

static func term(key: Variant) -> String:
	if key == null: return "未知"
	return str(TERMS.get(str(key),str(key)))

static func sites(ids: Array) -> String:
	var names := PackedStringArray()
	for n in ids: names.append("S%d"%n)
	return "、".join(names) if not names.is_empty() else "无"

static func tons(grams: Variant) -> String:
	return "未观测" if grams==null else "%.3f 吨" % (float(grams)/1e6)

static func cashflow(rows: PackedStringArray, h: Dictionary) -> void:
	var l: Dictionary = h.ledger
	rows.append("第 %d 季   期初 %s   + 生产 %s   + 净流入 %s   − 消费 %s   − 损耗 %s   = 期末 %s" % [h.q,tons(l.opening_g),tons(l.production_g),tons(l.inflow_g-l.outflow_g),tons(l.consumption_g),tons(l.spoilage_g),tons(l.closing_g)])
	rows.append("流入 %s / 流出 %s   ·   仓容 %s   ·   期初 %d 人 + 出生 %d − 死亡 %d + 净迁移 %d = %d 人   ·   %s" % [tons(l.inflow_g),tons(l.outflow_g),tons(l.capacity_g),l.opening_population,l.births,l.deaths,l.net_migration,l.closing_population,"已对账" if l.reconciled else "未对平"])
	var values := PackedStringArray()
	for item in l.top_factors:
		values.append("%s %+.3f 吨" % [term(item.label),item.delta/1e6])
	rows.append("直接粮食分项 · "+ "，".join(values)+"。迁移为人口账项，不推断粮食变化因果。\n")

static func report(state: Dictionary, focus_id: int, section: int) -> String:
	var rows := PackedStringArray()
	var p: Dictionary = state.polities[focus_id-1]
	var home: Dictionary = state.polities[int(state.player)-1]
	match section:
		0:
			for r in state.receipts:
				rows.append("第 %d 季   #%d    %s    %s    %s" % [r.q,r.id,term(r.action),term(r.status),term(r.reason)])
			rows.reverse()
			if rows.is_empty():
				rows.append("从左侧点选邻邦，或做出第一项决定。每项选择都会占用一季，结果只计入影子议程。")
				rows.append("农业剧本可先把储备率设为 40% 。自治剧本可先提出连接，再提高自治提案。")
		1:
			for h in state.history:
				rows.append("第 %d 季   %d 人   %s   治理点 %d   目标 %.1f%%   控制度 %.1f%%   议程 %.1f%%   %s" % [h.q,h.population,tons(h.grain_g),h.effort,h.reserve_bps/100.0,h.control_bps/100.0,h.progress/100.0,h.event])
			rows.reverse()
		2:
			rows.append("研究假设 · 人口不变，按纯粮热量估算下一季理论上限 %s。不是上季实耗。" % tons(p.forecast.theoretical_demand_g))
			rows.append("延续最近生产 → 净市场流 → 消费 → 仓内 %.1f%%、溢出 %.1f%% 损耗。影子储备不改预测。" % [state.parameters.forecast.in_store_loss_bps/100.0,state.parameters.forecast.overflow_loss_bps/100.0])
			for n in [4,8,12]:
				var f: Dictionary = p.forecast["h"+str(n)]
				var stock := "数据不足" if f.projected_grain_g==null else "%s · 出现缺口 %d 季" % [tons(f.projected_grain_g),f.projected_deficit_quarters]
				rows.append("第 %d 邦    /    未来 %d 季    %s" % [focus_id,n,stock])
			rows.append("最近一期市场净流入 %s；不等于双边成交。" % tons(p.market_net_g))
		3:
			rows.append("原始观测 · SettlementQuarterView   /   按克对账，显示为吨。下方保留全部季度。")
			for i in range(state.history.size()-1,-1,-1):
				cashflow(rows,state.history[i])
		4:
			rows.append("长期方向：%s。短期策略：%s。下列分值是原型效用，不是实际资源。" % [term(p.profile),term(p.strategy)])
			if p.ai_detail==null:
				rows.append("当前为玩家执政，选择邻邦比较决策。" if focus_id==int(state.player) else "推进一季后可读候选。")
			else:
				var a: Dictionary = p.ai_detail
				rows.append("第 %d 季 · %s → %s   /   %s" % [a.quarter,term(a.previous_stance),term(a.chosen_stance),term(a.rationale)])
				for c in a.candidates:
					rows.append("%s   效用 %d   收益 %d   风险 %d   代价 %d   切换 %d   /   %s" % [term(c.stance),c.perturbed_utility_bps,c.benefit_bps,c.risk_bps,c.cost_bps,c.switch_penalty_bps,term(c.reason)])
				for d in p.decisions:
					rows.append("实际回执  #%d  %s   %s" % [d.command_id,term(d.status),term(d.reason)])
		5:
			var dims := PackedStringArray()
			for i in 5: dims.append("%s %.2f%%" % [DIMENSIONS[i],p.institutions_bps[i]/100.0])
			rows.append("科学制度（只读）   " + "   /   ".join(dims))
			rows.append("影子合法性 %.1f%%   ·   行政与自治提案只影响影子控制度。"%[p.legitimacy_bps/100.0])
			var costs := PackedStringArray()
			for n in range(1,7):
				if n!=focus_id and p.distances.has(str(n)): costs.append("S%d · %d" % [n,p.distances[str(n)]])
			rows.append("本季最短通行代价（拓扑单位）  " + "   /   ".join(costs))
			if not state.history.is_empty():
				var l: Dictionary = state.history[-1].ledger
				rows.append("执政邦 S%d · 本季实际劳作 / 目标份额（非所选邻邦）" % state.player)
				for i in 6: rows.append("%s   %.2f 人当量  /  %.1f%%" % [LABOR[i],l.workers[i],100.0*l.labor_target[i]])
		6:
			rows.append("连续触发才累积；未知不等于安全。回应只改变影子情境，不制造成交、饥荒或政权转移。")
			for item in p.situations:
				rows.append("%s   %s   %.1f%%   /   连续 %d 季、冷却余 %d 季   /   %s" % [term(item.kind),term(item.phase),item.progress_bps/100.0,item.consecutive_trigger_quarters,maxi(0,int(item.cooldown_until_quarter-state.quarter)),term(item.last_status_note)])
		7:
			rows.append("当前执政邦：%s   ·   最低口粮覆盖 %.1f%%。100%% 指一季覆盖。" % [term(home.automation),home.guardrail_bps/100.0])
			rows.append("手动只用你的命令。辅助提供警报。委托仅限执政邦储备意向，人工优先，可随时接管。")
			rows.append("治理点是研究预算，不是科学资源：提案 3、联系 2、储备与回应 1、授权 0。")
			rows.append("回放协议 " + state.protocol + "\n参数 " + state.parameter_sha256 + "\n冻结快照 " + state.science_hash + "\n执行摘要 " + state.hash)
	return "\n".join(rows) if not rows.is_empty() else "尚无季度记录。"
