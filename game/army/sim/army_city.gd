extends RefCounted
const Squads = preload("res://army/sim/army_squads.gd")
const Field = preload("res://army/data/field_map.gd")
const C = preload("res://army/data/config.gd")
const Buildings = preload("res://army/data/buildings.gd")
const Units = preload("res://army/data/units.gd")
const Organs = preload("res://army/data/organs.gd")
const Starters = preload("res://army/data/starters.gd")
const Lords = preload("res://army/data/lords.gd")
const Relics = preload("res://army/data/relics.gd")


static func initial_state(starter_id := "default", lord_id := Lords.DEFAULT, chapter := false, difficulty := "normal") -> Dictionary:
	var kinds: Array = Starters.DEF.get(starter_id, Starters.DEF.default).units
	var traits := Lords.traits(lord_id)
	var plots := []
	plots.resize(C.PLOTS)
	plots.fill("")
	var s := {"phase":"prep", "next_id":3, "mana":C.START_MANA, "mana_cap":C.MANA_CAP,
		"lord_id":lord_id, "gold":C.START_GOLD + traits.get("start_gold", 0),
		"gate_hp":C.GATE_HP, "materials":{}, "morgue":[], "plots":plots,
		"unlocked_pool":{"units":(Units.PLAYABLE if chapter else Units.CLASSIC).duplicate(),
			"organs":Organs.DEFS.keys() if chapter else Organs.CLASSIC.duplicate(),
			"buildings":Buildings.FREE.duplicate()}, "blueprints":[],
		"cards":{},
		"buildings":{}, "barracks":[]}
	if difficulty != "normal":
		s.difficulty = difficulty
	for kind in ["hall","workshop"]:
		s.buildings[kind] = _building(s, kind, kind)
	for i in 2:
		var id := "barrack_%d" % i
		var card_id := "%s%d" % ["p" if kinds[i] == "spider" else kinds[i][0], i + 1]
		s.cards[card_id] = Units.card(card_id, kinds[i])
		s.buildings[id] = Buildings.building(id, "barrack")
		s.barracks.append(_slot(id, card_id, i))
	_refresh(s)
	return s


static func _slot(id: String, card_id := "", lane := 0) -> Dictionary:
	return {"instance_id":id, "card_id":card_id, "lane":lane, "next_tick":0, "pending_card_id":""}


# 在已校验的副本上补齐旧 schema 2 的营位字段，保留调用方原档。
static func normalize_slots(s: Dictionary) -> void:
	s.get_or_add("lord_id", Lords.LEGACY)
	for b in s.barracks:
		b.get_or_add("pending_card_id", "")
	for item in s.morgue:
		item.get_or_add("stored_wave", item.wave_index)


static func _building(s: Dictionary, id: String, kind: String, plot := -1, level := 1) -> Dictionary:
	var result := Buildings.building(id, kind, plot, level)
	if kind == "hall":
		result.income += Lords.traits(s.lord_id).get("hall_income", 0)
	if result.has("income"):
		result.income = ceili(result.income * C.DIFFICULTIES[s.get("difficulty","normal")].income / 100.0)
	return result


static func resolve_card(s: Dictionary, card: Dictionary, interval_pct := 100) -> Dictionary:
	var result := Units.resolve_card(card, s.mana_cap, interval_pct, s.lord_id)
	if s.has("mana_floor"):
		var pct: int = Lords.traits(s.lord_id).get("load_cost", C.LOAD_COST)
		result.cost = ceili(C.SUPPLY_COST[result.kind] * (100 + pct * result.overload) / 100.0)
		result.over_mana_cap = result.cost > s.mana_cap
	return result


static func prepare_supply(s: Dictionary) -> void:
	if s.has("field"):
		Field.defaults(s)
	s.get_or_add("mana_floor", C.SUPPLY_FLOOR)
	for b in s.barracks:
		b.get_or_add("priority", 1)
		b.get_or_add("policy", "advance")
		b.get_or_add("stock", {})


static func valid_supply(s: Dictionary) -> bool:
	if not s.get("mana_floor") is int or s.mana_floor < 0 or s.mana_floor > s.mana_cap:
		return false
	var command := Field.command(s.get("field",{}))
	if command and s.mana_floor!=0:
		return false
	for b in s.barracks:
		if b.get("priority") not in [0,1,2] or b.get("policy") not in ["advance","stock","stop"] or not b.get("stock") is Dictionary:
			return false
		if s.phase != "battle" and not b.stock.is_empty():
			return false
		if command and (b.priority!=1 or b.policy=="stock" or b.stock):
			return false
		if command and b.has("free_pending") and (s.phase!="battle" or b.free_pending!=true or not b.card_id):
			return false
		for id in b.stock:
			if id not in s.cards or not b.stock[id] is int or b.stock[id] <= 0:
				return false
		if stock_used(s,b) > stock_cap(s,b):
			return false
	return true


static func stock_cap(s: Dictionary, b: Dictionary) -> int:
	return C.STOCK_BATCHES[s.buildings[b.instance_id].level - 1]


static func stock_used(s: Dictionary, b: Dictionary) -> float:
	var used := 0.0
	for id in b.stock:
		used += float(b.stock[id]) / Units.DEFS[s.cards[id].kind].batch
	return used


static func _refresh(s: Dictionary) -> void:
	s.income = 0
	var traits := Lords.traits(s.lord_id)
	s.mana_cap = C.MANA_CAP + traits.get("cap", 0)
	s.regen_pct = 100 + traits.get("regen_pct", 0)
	s.morgue_capacity = 0
	s.erase("furnace_mana")
	s.erase("furnace_cap")
	for b in s.buildings.values():
		if b.kind == "furnace":
			# 旧战局无此字段，保持原城市快照。
			s.furnace_mana = s.get("furnace_mana", 0) + b.furnace_mana
			s.furnace_cap = s.get("furnace_cap", 0) + b.furnace_cap
		s.income += b.get("income", 0)
		s.mana_cap += b.get("cap", 0)
		s.regen_pct += b.get("regen_pct", 0)
		s.morgue_capacity += b.get("capacity", 0)


static func _reject(reason: String) -> Dictionary:
	return {"ok":false, "reason":reason}


static func _quote(s: Dictionary, cost: int, info: Dictionary) -> Dictionary:
	if s.phase not in ["prep", "battle"]:
		return _reject("当前阶段不可建设")
	info.ok = s.gold >= cost
	info.reason = "" if info.ok else "金币不足"
	info.cost = cost
	info.gold_after = s.gold - cost if info.ok else s.gold
	return info


static func preview_build(s: Dictionary, plot: int, kind: String) -> Dictionary:
	if plot < 0 or plot >= s.plots.size() or s.plots[plot] != "":
		return _reject("地块不可用")
	if kind in Buildings.SPECIAL:
		if kind not in s.blueprints:
			return _reject("需先取得蓝图")
	elif kind not in Buildings.FREE or kind not in s.unlocked_pool.buildings:
		return _reject("无法建造")
	var id := "barrack_%d" % s.barracks.size() if kind == "barrack" else "plot_%d" % plot
	var b := _building(s, id, kind, plot)
	return _quote(s, b.cost, {"after":b})


static func confirm_build(s: Dictionary, plot: int, kind: String) -> Dictionary:
	var p := preview_build(s, plot, kind)
	if p.ok:
		var id: String = p.after.instance_id
		s.gold = p.gold_after
		s.plots[plot] = id
		s.buildings[id] = p.after.duplicate(true)
		if kind == "barrack":
			s.barracks.append(_slot(id))
			if s.has("mana_floor"):
				prepare_supply(s)
		_refresh(s)
	return p


static func preview_upgrade(s: Dictionary, id: String) -> Dictionary:
	if not s.buildings.has(id):
		return _reject("建筑不存在")
	var b: Dictionary = s.buildings[id]
	if b.next_grades.is_empty():
		return _reject("已满级")
	var after := _building(s, id, b.kind, b.plot_index, b.next_grades[0])
	var discount := 0
	if b.plot_index >= 0 and b.kind in Buildings.FREE and s.get("roguelike", {}).get("previous_vacant", false):
		discount = Relics.discount(s, "blank_deed", after.cost)
	return _quote(s, after.cost - discount, {"before":b.duplicate(true), "after":after, "discount":discount})


static func confirm_upgrade(s: Dictionary, id: String) -> Dictionary:
	var p := preview_upgrade(s, id)
	if p.ok:
		s.gold = p.gold_after
		s.buildings[id] = p.after.duplicate(true)
		Relics.spend_discount(s, "blank_deed", p.discount)
		_refresh(s)
	return p


static func preview_repair(s: Dictionary) -> Dictionary:
	var full: int = C.REPAIR_HP + Lords.traits(s.lord_id).get("repair_bonus", 0)
	var hp := mini(full, C.GATE_HP - s.gate_hp)
	if hp <= 0:
		return _reject("城门完好")
	return _quote(s, ceili(float(hp * C.REPAIR_PRICE) / full),
		{"repair":hp, "gate_after":s.gate_hp + hp})


static func confirm_repair(s: Dictionary) -> Dictionary:
	var p := preview_repair(s)
	if p.ok:
		s.gold = p.gold_after
		s.gate_hp = p.gate_after
	return p


static func valid_remains(item: Variant) -> bool:
	return item is Dictionary and item.has_all(["id","uid","kind","revive_kind","pool","roll","wave_index"]) \
		and item.wave_index is int and item.wave_index >= 1 and item.get("stored_wave", item.wave_index) == item.wave_index \
		and Units.REMAINS.has(item.kind) and item.revive_kind in Units.PLAYABLE and item.pool is Array \
		and item.roll is int and item.roll >= 0 and item.roll < item.pool.size() and Organs.DEFS.has(item.pool[item.roll])


static func valid(s: Dictionary) -> bool:
	if not s.has("lord_id"):
		s = s.duplicate(true)
		s.lord_id = Lords.LEGACY
	if s.lord_id != Lords.LEGACY and not Lords.DEFS.has(s.lord_id):
		return false
	if not C.DIFFICULTIES.has(s.get("difficulty","normal")):
		return false
	var initial := initial_state()
	if not s.has_all(initial.keys()):
		return false
	for key in initial:
		if typeof(s[key]) != typeof(initial[key]):
			return false
	if s.gold < 0 or s.mana < 0 or s.mana > s.mana_cap or s.gate_hp < 0 or s.gate_hp > C.GATE_HP:
		return false
	if s.plots.size() != C.PLOTS or not s.buildings.has_all(initial.buildings.keys()):
		return false
	for id in s.buildings:
		var b = s.buildings[id]
		if not b is Dictionary or not b.has_all(["instance_id","level","kind","plot_index","branch_id","next_grades"]):
			return false
		if id != b.instance_id or not b.level is int or not b.plot_index is int or not Buildings.NAMES.has(b.kind):
			return false
		if b.kind in Buildings.SPECIAL and (b.kind not in s.blueprints or b.plot_index < 0 \
				or b.plot_index >= s.plots.size() or s.plots[b.plot_index] != id):
			return false
		if Buildings.grade(b.kind,b.level).is_empty() or b != _building(s,id,b.kind,b.plot_index,b.level):
			return false
	for i in s.plots.size():
		var id = s.plots[i]
		if id != "" and (not s.buildings.has(id) or s.buildings[id].plot_index != i):
			return false
	for id in s.cards:
		var card = s.cards[id]
		if not card is Dictionary or card.get("id") != id or card.get("kind") not in Units.PLAYABLE:
			return false
		if not card.get("grafts") is Dictionary or Units.DEFS[card.kind].native in card.grafts:
			return false
		if not Organs.DEFS.has_all(card.grafts.keys()):
			return false
	var assigned := []
	for b in s.barracks:
		if not b is Dictionary or not b.has_all(["instance_id","lane","next_tick","card_id"]):
			return false
		if b.lane not in [0,1] or s.buildings.get(b.instance_id,{}).get("kind") != "barrack":
			return false
		if not b.next_tick is int or b.next_tick < 0:
			return false
		if b.has("cycle_ticks") and (not b.cycle_ticks is int or b.cycle_ticks <= 0):
			return false
		var pending = b.get("pending_card_id", "")
		if not b.card_id is String or not pending is String:
			return false
		if pending != "" and (b.card_id == "" or s.phase not in ["battle", "end"]):
			return false
		for id in [b.card_id, pending]:
			if id == "":
				continue
			if not s.cards.has(id) or id in assigned:
				return false
			assigned.append(id)
	for item in s.morgue:
		if not valid_remains(item):
			return false
	var expected := s.duplicate(true)
	_refresh(expected)
	return expected == s and s.morgue.size() <= s.morgue_capacity


static func _factory_preview(s: Dictionary, order: Dictionary, camp_open: bool) -> Dictionary:
	var slot = order.get("slot")
	if s.phase not in ["prep","battle"] or order.get("op") not in ["rally_point","barrack_pause"]:
		return _reject("当前不能部署")
	if not slot is int or slot<0 or slot>=s.barracks.size():
		return _reject("请选择兵营")
	var p := {"ok":true,"reason":"","ids":[],"cost":0,"ticks":0,"slot":slot,"path":[]}
	if order.op=="barrack_pause":
		if not order.get("paused") is bool:
			return _reject("请选择兵营和行动")
		p.paused = order.paused
		return p
	var target = order.get("target",-1)
	if not target is int or target not in [-1,0]:
		return _reject("请重新选择目标")
	if target==0 and not camp_open:
		return _reject("无法攻击敌营")
	var pos = Field.CAMP if target==0 else order.get("pos")
	if not Field.walkable(s.field,pos):
		return _reject("请选空地")
	p.pos = Field.floor_point(s.field,pos)
	p.target = target
	p.path = Field.route(s.field,s.field.origins[slot],p.pos)
	if not p.path:
		return _reject("此处无法到达")
	return p


static func field_preview(s: Dictionary, order: Dictionary, camp_open := false) -> Dictionary:
	if Field.command(s.get("field",{})):
		return _factory_preview(s,order,camp_open)
	if s.has("field") and s.phase == "prep" and str(order.get("op")).begins_with("team_"):
		return Squads.preview(s,order)
	if not s.has("field") or s.phase not in ["prep","battle"] or order.get("op")!="stance":
		return _reject("当前不能部署")
	var slot = order.get("slot")
	var behavior = order.get("behavior")
	if not slot is int or slot<0 or slot>=s.barracks.size() or behavior not in Field.BEHAVIORS:
		return _reject("请选择兵营和行动")
	var pos = Field.CAMP if behavior=="attack" else order.get("pos",Field.WATCH)
	if pos is Vector2:
		pos = Field.floor_point(s.field,pos)
	if not Field.walkable(s.field,pos):
		return _reject("请选空地")
	return {"ok":true,"reason":"","ids":[],"cost":0,"ticks":0,"slot":slot,"behavior":behavior,
		"pos":pos,"path":Field.route(s.field,s.field.origins[slot] if s.field.has("wall_x") else Field.GATE,pos)}


static func field_issue(s: Dictionary, order: Dictionary, camp_open := false) -> Dictionary:
	var p := field_preview(s,order,camp_open)
	if p.ok and p.has("team"):
		Squads.apply(s,order,p)
	elif p.ok and Field.command(s.field):
		apply_factory(s,p)
	elif p.ok:
		var b: Dictionary = s.barracks[p.slot]
		b.behavior = p.behavior
		b.pos = p.pos
	return p


static func apply_factory(s: Dictionary, p: Dictionary) -> void:
	var b: Dictionary = s.barracks[p.slot]
	if p.has("paused"):
		b.policy = "stop" if p.paused else "advance"
	else:
		b.pos = p.pos
		b.rally_target = p.target
