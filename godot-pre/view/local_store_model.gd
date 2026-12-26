extends RefCounted
## Local and immutable. No runner, game commands, file system or RNG.
## The new account starts empty. No attempt is made to infer public/private
## ownership, levy rights, or actual losses from the observed aggregate.
const Facts := preload("res://view/compact_summary_data.gd")
const Registry := preload("res://view/council_map_projection.gd")
const VERSION := "HTM-LOCAL-STORE-1"
const TARGETS := [[12,6,7],[10,10,5],[10,6,9],[8,8,9]]
const KINDS := ["deposit","east","west"]

static func open(raw: Dictionary) -> Dictionary:
	var stamp := Facts.identity(raw)
	var ledger := Facts.own_ledger(raw)
	if stamp.is_empty() or ledger.is_empty(): return {}
	var owner: Dictionary = Registry.single_site_polities(raw).get(str(int(ledger.settlement)),{})
	var stock: Variant = Facts._int(ledger.get("closing_g"))
	var capacity: Variant = Facts._int(ledger.get("capacity_g"))
	if stock==null or capacity==null or stock!=Facts._int(owner.get("grain_g")): return {}
	var base := {"version":VERSION,"actor":stamp[1],"quarter":stamp[0],"site":int(ledger.settlement),
		"hash":stamp[2],"stock":stock,"capacity":capacity}
	return {"base":base,"free":stock,"store":0,"used":0,"loss":0,"log":[],
		"basis":JSON.stringify(base).sha256_text()}

## Wire input is restricted to exact nonnegative integers <= 2^53-1.
## All stocks and payouts partition that endowment. At most 100 times
## that value enters intermediate products, within signed 64-bit range.
@warning_ignore("integer_division")
static func percent(value: int, rate: int) -> int:
	return value * rate / 100

static func valid(s: Dictionary) -> bool:
	for x in [s.free,s.store,s.loss,s.used,s.base.stock,s.base.capacity]:
		if not x is int or x<0 or x>Facts.MAX_EXACT: return false
	return s.store<=s.base.capacity and s.free+s.store+s.loss+s.used==s.base.stock

static func limit(s: Dictionary) -> int:
	return mini(s.free,s.base.capacity-s.store)

static func demand(s: Dictionary) -> Array:
	if s.log.size()>=TARGETS.size(): return []
	var out := []
	for rate in TARGETS[s.log.size()]: out.append(percent(s.base.stock,rate))
	return out

static func need(s: Dictionary) -> int:
	var asks := demand(s)
	return 0 if asks.is_empty() else clampi(asks[1]+asks[2]-s.store,0,limit(s))

static func draft(s: Dictionary, amount: int, priority: int) -> Array:
	if s.is_empty() or not valid(s) or priority not in [0,1]: return []
	var asks := demand(s)
	if asks.is_empty(): return []
	asks[0] = amount
	var commands := []
	for k in 3:
		commands.append({"id":s.log.size()*3+k+1,"actor":s.base.actor,"site":s.base.site,
			"basis":s.basis,"round":s.log.size()+1,"kind":KINDS[k],"amount":asks[k],
			"rank":0 if k==0 else (1 if k==priority+1 else 2)})
	return commands

## A round is atomic. Canonical slot IDs bind actions to a snapshot.
## Claims are settled in the player's chosen priority, never arrival order.
static func step(s: Dictionary, commands: Array) -> Dictionary:
	if s.is_empty() or commands.size()!=3 or not valid(s) or s.log.size()>=TARGETS.size(): return {}
	var items := commands.duplicate(true)
	for order in items:
		if not order is Dictionary: return {}
		for field in ["id","actor","site","round","amount","rank"]:
			if not order.get(field) is int: return {}
	items.sort_custom(func(a,b): return a.id<b.id)
	var amount: int = items[0].amount
	if amount<0 or amount>limit(s): return {}
	var priority := 0 if items[1].rank==1 else 1
	if items!=draft(s,amount,priority): return {}
	var out := s.duplicate(true)
	var paid := [0,0,0]
	var orders := []
	var asks := demand(s)
	# Each deposit is a single paired transfer. It never creates grain.
	out.free-=amount
	out.store+=amount
	orders.append({"id":items[0].id,"requested":amount,"moved":amount,"status":"full" if amount else "skip"})
	paid[0]=mini(out.free,asks[0])
	out.free-=paid[0]
	for k in [1+priority,2-priority]:
		paid[k]=mini(out.store,asks[k])
		out.store-=paid[k]
		orders.append({"id":items[k].id,"requested":asks[k],"moved":paid[k],
			"status":"skip" if asks[k]==0 else "full" if paid[k]==asks[k] else "partial" if paid[k]>0 else "empty"})
	out.used+=paid[0]+paid[1]+paid[2]
	# Mutually exclusive residual balances, each charged exactly once.
	var spoiled := [percent(out.free,4),percent(out.store,1)]
	out.free-=spoiled[0]
	out.store-=spoiled[1]
	out.loss+=spoiled[0]+spoiled[1]
	if not valid(out): return {}
	var residual: int = s.free+s.store-out.free-out.store-paid[0]-paid[1]-paid[2]-spoiled[0]-spoiled[1]
	if residual!=0: return {}
	var row := {"commands":items,"orders":orders,"asked":asks,"paid":paid,"spoiled":spoiled,
		"free":out.free,"store":out.store,"residual":residual}
	out.log.append(row)
	out.basis=JSON.stringify(row).sha256_text()
	return out

static func replay(initial: Dictionary, rows: Array) -> Dictionary:
	if initial.is_empty() or not initial.log.is_empty() or rows.size()>TARGETS.size(): return {}
	var state := initial.duplicate(true)
	for row in rows:
		if not row is Dictionary or not row.get("commands") is Array: return {}
		state=step(state,row.commands)
		if state.is_empty() or state.log[-1]!=row: return {}
	return state

static func after_self(state:Dictionary)->int:
	var asks:=demand(state)
	return 0 if asks.is_empty() else mini(need(state),maxi(0,state.free-asks[0]))

# Enumerate legal, whole-gram choices for this round only. Future rounds
# alternate priority and protect self-service first. The two objectives are exact
# over this menu, not over all possible four-round policies.
static func options(state:Dictionary)->Array:
	if state.is_empty() or not valid(state) or demand(state).is_empty():return []
	var amounts:Dictionary={0:true}
	var cap:=limit(state)
	amounts[need(state)]=true
	amounts[clampi(state.free-demand(state)[0],0,cap)]=true
	var future:=0
	for j in range(state.log.size(),TARGETS.size()):
		for k in [1,2]:future+=percent(state.base.stock,TARGETS[j][k])
	amounts[clampi(future-state.store,0,cap)]=true
	for tick in range(2,101,2):amounts[percent(cap,tick)]=true
	# Sample near the remaining target more finely to expose the loss tradeoff.
	for tick in range(-6,13):
		amounts[clampi(future-state.store+((cap*tick)>>8),0,cap)]=true
	var winners:=[{},{}]
	for amount in amounts:
		for first in 2:
			var commands:=draft(state,amount,first)
			var outcome:=step(state,commands)
			var turn:int=first
			while not outcome.is_empty() and outcome.log.size()<TARGETS.size():
				turn=1-turn
				var transfer:=after_self(outcome)
				outcome=step(outcome,draft(outcome,transfer,turn))
			if outcome.is_empty():return []
			var gaps:=[0,0,0]
			for row in outcome.log:
				for k in 3:gaps[k]+=row.asked[k]-row.paid[k]
			var total:int=gaps[0]+gaps[1]+gaps[2]
			var worst:int=gaps.max()
			for goal in 2:
				var rank:=[total,worst] if goal==0 else [worst,total]
				rank.append_array([outcome.loss,amount,first])
				if winners[goal].is_empty() or rank<winners[goal].rank:
					winners[goal]={"draft":commands,"rows":outcome.log,"gaps":gaps,"rank":rank,
						"total":total,"worst":worst,"samples":amounts.size()*2}
	return winners
