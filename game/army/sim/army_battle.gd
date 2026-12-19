extends RefCounted
const M = preload("res://army/data/field_map.gd")
const Field = preload("res://army/sim/army_field.gd")
const Combat = preload("res://army/sim/army_field_combat.gd")
## 外部在步边界下令，step() 恰推进一拍。d 为内部可存档数据，表现层只读 ui_state()。
const C = preload("res://army/data/config.gd")
const Tactics = preload("res://army/sim/army_tactics.gd")
const Flags = preload("res://army/sim/army_flags.gd")
const Supply = preload("res://army/sim/army_supply.gd")
const U = preload("res://army/data/units.gd")
const O = preload("res://army/data/organs.gd")
const Waves = preload("res://army/data/waves.gd")
const Forge = preload("res://army/sim/army_forge.gd")
const City = preload("res://army/sim/army_city.gd")
const Relics = preload("res://army/data/relics.gd")
const Rogue = preload("res://army/sim/army_roguelike.gd")
const ATTACK := "ATTACK"
const HOLD := "HOLD"
const RETREAT := "RETREAT"
const DEFEAT := "DEFEAT"
const VICTORY_BREACH := "VICTORY_BREACH"
const VICTORY_DEFEND := "VICTORY_DEFEND"
const COMBAT_DEATH := "COMBAT_DEATH"
const DESPAWN := "DESPAWN"
const WAVE_RECYCLE := "WAVE_RECYCLE"
const RATIOS := {"third": 3, "half": 2, "all": 1}
const VERSION := 2
const DEFEAT_TIMEOUT := "DEFEAT_TIMEOUT"
const VICTORY_HOLD := "VICTORY_HOLD"
const VICTORY_BOSS := "VICTORY_BOSS"
const VICTORY_SIEGE := "VICTORY_SIEGE"

var d: Dictionary
var paused := false
var events: Array = []


static func effective_speed(user_speed: int, in_city: bool, is_paused: bool, precise := false) -> float:
	if is_paused:
		return 0.0
	return C.CITY_TIME_SCALE if in_city else (C.PRECISE_SPEED if precise else float(clampi(user_speed, 1, 2)))


func _init(prep: Dictionary = Forge.initial_state(), wave: Dictionary = Waves.fog()) -> void:
	start(prep, wave)


func start(prep: Dictionary = Forge.initial_state(), wave: Dictionary = Waves.fog()) -> void:
	var city := prep.duplicate(true)
	City.normalize_slots(city)
	city.phase = "battle"
	for b in city.barracks:
		b.next_tick = 0
		b.pending_card_id = ""
		b.erase("cycle_ticks")
	d = {"version": VERSION, "tick": 0, "city": city, "reserved": 0, "camp_hp": wave.camp_hp, "regen": 0,
		"wave": wave.duplicate(true), "lanes": [], "units": [], "batches": [], "orders": [],
		"files": [0, 0, 0, 0], "uid": 0, "sequence": 0, "inputs": [], "pending_events": [],
		"result": "", "report": {"kills": 0, "kill_mana": 0, "mana_spent": 0,
			"first_gate_hit_tick": -1, "gate_damage_by_lane": [0,0], "gate_damage_by_kind": {},
			"organ_triggers": {}, "organ_amounts": {}, "defeated": [], "boss_dead": false,
			"auto_batches": 0, "cancelled_enemies": 0, "withdrawn": 0, "recycle": {}}}
	if wave.get("rules_version", 0) >= 10 or city.has("furnace_mana"):
		d.furnace_mana_gained = 0
	Rogue.bind(d, city.get("roguelike", Rogue.initial(false)))
	Rogue.begin_battle(d)
	for lane in 2:
		d.lanes.append({"command": ATTACK, "hold_x": C.NEAR_END, "front_x": C.GATE_X,
			"control_x": C.NEAR_END, "post_hp": C.POST_HP, "delay_ticks": 0, "count": 0})
	paused = false
	events = []
	if wave.get("rules_version",0) >= C.SUPPLY_RULES:
		if wave.rules_version in C.FIELD_VERSIONS:
			if not city.has("field") or (wave.rules_version==C.COMMAND_RULES and not M.command(city.field)):
				M.migrate(city,wave.rules_version)
			M.forecast(city,wave)
			d.report.gate_hits = []
			d.report.post_owner = city.field.posts[0].owner
			if wave.rules_version==C.COMMAND_RULES:
				d.report.altar_heals = 0
		elif wave.rules_version >= C.FLAG_RULES:
			if not city.has("flags"):
				Flags.init(city)
			d.rotation = {}
			d.links = {}
		if wave.rules_version >= C.TACTICS_RULES:
			Tactics.init(d)
		Supply.begin(self)


func snapshot() -> Dictionary:
	return {"battle": d.duplicate(true), "events": events.duplicate(true), "paused": paused}


func restore(data: Dictionary) -> bool:
	var state = data.get("battle")
	if not state is Dictionary or state.get("version") != VERSION:
		return false
	state = state.duplicate(true)
	state.get_or_add("roguelike", Rogue.initial(false))
	if not state.has_all(d.keys()):
		return false
	if not data.get("events") is Array or not data.get("paused") is bool:
		return false
	if not state.wave is Dictionary or not state.wave.has_all(d.wave.keys()) or not state.wave.plan is Array:
		return false
	if not state.report is Dictionary or not state.report.has_all(d.report.keys()):
		return false
	if not state.city is Dictionary or not City.valid(state.city):
		return false
	if state.city.phase != ("battle" if state.result == "" else "end"):
		return false
	if not state.lanes is Array or state.lanes.size() != 2 or not state.units is Array:
		return false
	if state.wave.get("rules_version", 0) >= 10:
		if not state.get("furnace_mana_gained") is int or state.furnace_mana_gained < 0 \
				or state.furnace_mana_gained > state.city.get("furnace_cap", 0):
			return false
	if state.wave.get("rules_version",0) >= C.SUPPLY_RULES:
		if not Supply.valid(state):
			return false
	elif state.has("supply") or state.city.has("mana_floor"):
		return false
	if (state.wave.get("rules_version") in C.FIELD_VERSIONS)!=state.city.has("field"):
		return false
	if state.city.has("field") and not Field.valid(state):
		return false
	if (state.wave.get("rules_version",0) in [C.FLAG_RULES,C.TACTICS_RULES])!=state.city.has("flags"):
		return false
	if state.city.has("flags") and not Flags.valid_battle(state):
		return false
	if not Tactics.valid(state):
		return false
	if not Rogue.valid(state):
		return false
	d = state
	Rogue.bind(d, d.roguelike)
	City.normalize_slots(d.city)
	for u in d.units:
		u.get_or_add("frost_until", 0)
		u.get_or_add("siphon_hits", 0)
	events = data.events.duplicate(true)
	paused = true
	return true


func state_hash() -> String:
	# 暂停是外部播放状态，读档强制暂停不改变战局哈希。
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes([d, events]))
	return ctx.finish().hex_encode()


func battle_summary(report_copy := {}) -> Dictionary:
	var r: Dictionary = report_copy.duplicate() if report_copy else d.report.duplicate(true)
	if d.has("furnace_mana_gained"):
		r.furnace_mana_gained = d.furnace_mana_gained
	if d.wave.has("boss_kind"):
		r.boss_kind = d.wave.boss_kind
		r.boss_name = d.wave.boss_name
	if d.wave.has("template_id"):
		r.template_id = d.wave.template_id
		r.template_name = d.wave.template_name
	r.merge({"wave_index":d.wave.wave_index, "name":d.wave.name, "wave_type":d.wave.wave_type,
		"tick": d.tick, "result": d.result, "gate_hp": d.city.gate_hp,
		"camp_hp": d.camp_hp, "mana": d.city.mana, "reserved": d.reserved,
		"pending": pending_count(), "plan_total": d.wave.enemy_count})
	return r


func ui_state() -> Dictionary:
	# 界面不读取回放指令和待发事件。先筛掉再做独立深拷贝。
	var public_state := d.duplicate()
	public_state.erase("pending_events")
	public_state.erase("inputs")
	var view := public_state.duplicate(true)
	Rogue.redact(view)
	view.paused = paused
	view.available_mana = d.city.mana - d.reserved
	view.window_open = _open()
	view.summary = battle_summary(view.report)
	if view.city.has("field"):
		view.field = view.city.field
		if view.field.has("wall_x"):
			view.field.dangers = Combat.dangers(d)
			view.field.danger = view.field.dangers.front() if view.field.dangers else {"level":0,"count":0,"pos":M.GATE,"distance":INF}
		else:
			view.field.danger = Combat.danger(d)
	view.idle_cards = idle_cards()
	for lane in view.lanes.size():
		view.lanes[lane].danger = _danger(lane)
	for b in view.city.barracks:
		# 旧 HUD 自行折算营级，卡片保留基础间隔，营位提供实际间隔。
		b.card = {} if b.card_id == "" else City.resolve_card(view.city, view.city.cards[b.card_id])
		b.pending_card = {} if b.pending_card_id == "" else City.resolve_card(view.city, view.city.cards[b.pending_card_id])
		var pct: int = view.city.buildings[b.instance_id].interval_pct
		b.interval_ticks = U.scaled_interval_ticks(b.card.get("interval_ticks", 0), pct)
		b.interval_sec = b.interval_ticks * C.STEP
		b.remaining_ticks = maxi(0, b.next_tick - d.tick)
		var cycle: int = b.get("cycle_ticks", b.interval_ticks)
		b.progress = clampf(1.0 - float(b.remaining_ticks) / cycle, 0.0, 1.0) if cycle > 0 else 0.0
	if view.has("supply"):
		Supply.decorate(view)
		if view.city.has("field"):
			Field.Squads.decorate(view.city,d)
		for f in view.city.get("flags",[]):
			f.strength = Flags.tally(d,f.id)
	return view


func field_preview(order: Dictionary) -> Dictionary:
	return Field.preview(self,order)


func field_issue(order: Dictionary) -> Dictionary:
	return Field.issue(self,order)


func issue_skill(target: Dictionary) -> bool:
	if paused or d.result or not Tactics.preview(d,target).ok:
		return false
	d.skill.pending = target.duplicate(true)
	_record("skill_order",{"target":target.duplicate(true)})
	return true


func _danger(lane: int) -> Dictionary:
	var line: Dictionary = d.lanes[lane]
	var closest := C.MAP_WIDTH
	var count := 0
	for u in d.units:
		if u.enemy and u.lane == lane and u.to_lane < 0:
			closest = minf(closest, u.x)
			count += 1
	var level := 0
	var recent_hit: bool = line.has("last_gate_hit_tick") and d.tick - line.last_gate_hit_tick <= C.DANGER_HIT_TICKS
	if closest <= C.DANGER_CRIT_X or recent_hit:
		level = 2
	elif closest <= C.DANGER_WARN_X or (closest <= C.DANGER_APPROACH_X and count > line.count):
		level = 1
	return {"level":level, "closest_enemy_x":closest, "enemy_count":count}


func _emit(type: String, info: Dictionary) -> void:
	info.type = type
	info.tick = d.tick
	events.append(info)


func _record(type: String, info: Dictionary) -> int:
	d.sequence += 1
	info.seq = d.sequence
	info.tick = d.tick
	info.type = type
	d.inputs.append(info)
	if type in ["transfer_start", "summon_start"]:
		d.pending_events.append(info.duplicate(true))
	return d.sequence


func _open() -> bool:
	return d.result == "" and d.tick < d.wave.time_limit_ticks


func _controlled(lane: int, x: float) -> bool:
	return lane in [0, 1] and x >= C.DROP_MIN and x <= d.lanes[lane].control_x


func set_lane_command(lane: int, command: String) -> bool:
	if d.city.has("field"):
		return false
	if d.result != "" or lane not in [0, 1] or command not in [ATTACK, HOLD, RETREAT]:
		return false
	if d.city.has("flags"):
		Flags.recall(d,lane)
	d.lanes[lane].command = command
	_record("command", {"lane": lane, "command": command})
	return true


func set_lane_hold_x(lane: int, x: float) -> bool:
	if d.city.has("field"):
		return false
	if d.result != "" or not _controlled(lane, x):
		return false
	d.lanes[lane].hold_x = x
	_record("flag", {"lane": lane, "x": x})
	return true


func _reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


# 按步边界立即生效，确认事件也随下一次 step() 交给表现层。
func _city_action(type: String, info: Dictionary) -> void:
	_record(type, info.duplicate())
	_emit(type, info)
	d.pending_events.append(info.duplicate())


func preview_build(plot: int, kind: String) -> Dictionary:
	return City.preview_build(d.city, plot, kind) if d.result == "" else _reject("波次结束")


func confirm_build(plot: int, kind: String) -> Dictionary:
	if d.result != "":
		return _reject("波次结束")
	var p := City.confirm_build(d.city, plot, kind)
	if p.ok:
		_city_action("city_build", {"plot":plot, "kind":kind, "instance_id":p.after.instance_id, "cost":p.cost})
	return p


func preview_upgrade(instance_id: String) -> Dictionary:
	return City.preview_upgrade(d.city, instance_id) if d.result == "" else _reject("波次结束")


func confirm_upgrade(instance_id: String) -> Dictionary:
	if d.result != "":
		return _reject("波次结束")
	var p := City.confirm_upgrade(d.city, instance_id)
	if p.ok:
		if p.after.kind == "barrack":
			# 连升时保留开工时的周期，避免已有进度倒退。
			for b in d.city.barracks:
				if b.instance_id == instance_id and b.card_id != "" and b.next_tick > d.tick and not b.has("cycle_ticks"):
					b.cycle_ticks = City.resolve_card(d.city, d.city.cards[b.card_id], p.before.interval_pct).interval_ticks
		_city_action("city_upgrade", {"instance_id":instance_id, "kind":p.after.kind, "level":p.after.level, "cost":p.cost})
	return p


func preview_repair() -> Dictionary:
	return City.preview_repair(d.city) if d.result == "" else _reject("波次结束")


func confirm_repair() -> Dictionary:
	if d.result != "":
		return _reject("波次结束")
	var p := City.confirm_repair(d.city)
	if p.ok:
		_city_action("city_repair", {"repair":p.repair, "cost":p.cost, "gate_hp":d.city.gate_hp})
	return p


func idle_cards() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(d.city.cards.keys())
	for b in d.city.barracks:
		ids.erase(b.card_id)
		ids.erase(b.pending_card_id)
	ids.sort()
	return ids


func barrack_interval_ticks(slot: int, card_id: String = "") -> int:
	if slot < 0 or slot >= d.city.barracks.size():
		return 0
	var b: Dictionary = d.city.barracks[slot]
	var id: String = card_id if card_id != "" else b.card_id
	if not d.city.cards.has(id):
		return 0
	var pct: int = d.city.buildings[b.instance_id].interval_pct
	return City.resolve_card(d.city, d.city.cards[id], pct).interval_ticks


func set_barrack_lane(slot: int, lane: int) -> bool:
	if d.city.has("field"):
		return false
	if d.result != "" or slot < 0 or slot >= d.city.barracks.size() or lane not in [0, 1]:
		return false
	d.city.barracks[slot].lane = lane
	_city_action("barrack_lane", {"slot":slot, "lane":lane})
	return true


func preview_assign_barrack(slot: int, card_id: String, lane: int = -1) -> Dictionary:
	if d.result != "":
		return _reject("波次结束")
	if slot < 0 or slot >= d.city.barracks.size() or lane not in [-1, 0, 1]:
		return _reject("营位或路线无效")
	var b: Dictionary = d.city.barracks[slot]
	var p := {"ok":true, "reason":"", "slot":slot, "card_id":card_id, "lane":b.lane if lane == -1 else lane}
	if card_id == "":
		if b.pending_card_id == "":
			return _reject("暂无换产预约")
		p.mode = "cancel"
		p.lane = b.lane
		return p
	if card_id not in idle_cards():
		return _reject("需要闲置兵种")
	var interval := barrack_interval_ticks(slot, card_id)
	if b.card_id == "" or d.has("supply"):
		p.mode = "immediate"
		p.eta_ticks = interval
		p.eta_sec = interval * C.STEP
		p.due_tick = d.tick + interval
	else:
		p.mode = "queued"
		p.switch_tick = b.next_tick
		p.next_interval_ticks = interval
	return p


func confirm_assign_barrack(slot: int, card_id: String, lane: int = -1) -> Dictionary:
	var p := preview_assign_barrack(slot, card_id, lane)
	if not p.ok:
		return p
	var b: Dictionary = d.city.barracks[slot]
	b.lane = p.lane
	if p.mode == "immediate":
		b.card_id = card_id
		b.next_tick = p.due_tick
		b.erase("cycle_ticks")
		b.erase("free_pending")
		_city_action("barrack_assign", p.duplicate())
	else:
		b.pending_card_id = card_id
		_city_action("barrack_cancel" if p.mode == "cancel" else "barrack_queue", p.duplicate())
	return p


func configure_supply(slot: int, policy: String, priority: int) -> bool:
	if d.wave.get("rules_version")==C.COMMAND_RULES:
		if priority!=1 or policy not in ["advance","stop"]:
			return false
		return field_issue({"op":"barrack_pause","slot":slot,"paused":policy=="stop"}).ok
	if not d.has("supply") or d.result or slot < 0 or slot >= d.city.barracks.size() \
			or priority not in [0,1,2] or policy not in ["advance","stock","stop"]:
		return false
	var b: Dictionary = d.city.barracks[slot]
	if d.supply.waiting[b.priority] == slot and (b.priority != priority or policy == "stop"):
		d.supply.waiting[b.priority] = -1
	b.policy = policy
	b.priority = priority
	_city_action("supply",{"slot":slot,"priority":priority,"policy":policy})
	return true


func set_floor_mana(value: int) -> bool:
	if d.wave.get("rules_version")==C.COMMAND_RULES and value!=0:
		return false
	if not d.has("supply") or d.result or value < 0 or value > d.city.mana_cap:
		return false
	d.city.mana_floor = value
	_city_action("mana_floor",{"value":value})
	return true


func preview_dispatch(slot: int, card_id: String, count: int, lane: int, x := C.GATE_X, teleport := false, flag := 0) -> Dictionary:
	if d.city.has("field"):
		return _reject("请在地图选择落点")
	if not d.has("supply") or d.result or lane not in [0,1] or slot < 0 or slot >= d.city.barracks.size():
		return _reject("无效派遣")
	if flag and (not d.city.has("flags") or Flags.get_flag(d.city,flag).get("lane",-1)!=lane):
		return _reject("请选军旗所在路")
	var b: Dictionary = d.city.barracks[slot]
	if count < 1 or b.stock.get(card_id,0) - Supply.locked(d,slot,card_id) < count:
		return _reject("储兵不足")
	var cost := count * C.TELEPORT_PER_UNIT if teleport else 0
	if teleport and not _open():
		return _reject("生产窗已关闭")
	if teleport and not _controlled(lane,x):
		return _reject("落点不在本路控制区")
	if d.city.mana - d.reserved < cost:
		return _reject("可用灵力不足")
	var card := City.resolve_card(d.city,d.city.cards[card_id])
	var p := _landing(slot,card,lane,x if teleport else C.GATE_X,cost)
	p.merge({"ticket":d.supply.ticket,"slot":slot,"instance_id":b.instance_id,"count":count,"teleport":teleport})
	if flag:
		p.flag = flag
	if not teleport:
		p.due_tick = d.tick+C.COURTYARD_TICKS
		p.eta_sec += C.COURTYARD_TICKS*C.STEP
	return p


func issue_dispatch(ticket: int, slot: int, card_id: String, count: int, lane: int, x := C.GATE_X, teleport := false, flag := 0) -> Dictionary:
	var p := preview_dispatch(slot,card_id,count,lane,x,teleport,flag)
	if not p.ok:
		return p
	if ticket != d.supply.ticket:
		return _reject("订单已变更")
	d.supply.ticket += 1
	if teleport:
		_reserve(p)
	else:
		Supply.take(d.city.barracks[slot],card_id,count)
		Supply.march(d,slot,card_id,lane,count,flag)
		p.seq = _record("march",p.duplicate())
	return p


func cancel_dispatch(seq: int) -> bool:
	if not d.has("supply") or (d.city.has("field") and paused):
		return false
	for order in d.orders:
		if order.seq == seq and order.status == "pending":
			order.status = "cancelled"
			order.reason = "撤销传送"
			d.reserved -= order.cost
			_record("cancel_dispatch",{"order":seq})
			d.pending_events.append({"type":"summon_cancel","tick":d.tick,"seq":seq,"cost":order.cost,"reason":order.reason,"lane":order.lane,"x":order.x})
			if d.city.has("field"):
				d.pending_events.back().merge({"pos":order.pos,"y":order.y})
			return true
	return false


func preview_summon(card_id: String, lane: int, x: float) -> Dictionary:
	if d.has("supply"):
		return _reject("请派遣储兵")
	if not _open():
		return _reject("生产窗已关闭")
	var slot := Forge.slot_of(d.city, card_id)
	if slot < 0:
		return _reject("需要在营兵种")
	if not _controlled(lane, x):
		return _reject("落点不在本路控制区")
	var card := City.resolve_card(d.city, d.city.cards[card_id])
	if card.over_mana_cap:
		return _reject("超过灵力上限")
	if card.cost > d.city.mana - d.reserved:
		return _reject("可用灵力不足")
	return _landing(slot,card,lane,x,card.cost)


func _landing(slot: int, card: Dictionary, lane: int, x: float, cost: int) -> Dictionary:
	var card_id: String = card.id
	var channel := 0 if x <= C.NEAR_END else (C.MID_CHANNEL if x <= C.MID_END else C.FAR_CHANNEL)
	var base_channel := channel
	var lamp: bool = channel > 0 and lane != d.city.barracks[slot].lane \
		and Relics.has_relic(d.city, "lantern_path") and not d.roguelike.battle_used.has("lantern_path")
	if lamp:
		channel = ceili(channel * Relics.DEFS.lantern_path.channel)
	var walk: float = maxf(0.0, d.lanes[lane].front_x - x) / card.speed
	return {"ok": true, "reason": "", "lane": lane, "x": x, "card_id": card_id,
		"cost": cost, "channel_ticks": channel, "due_tick": d.tick + channel,
		"eta_sec": channel * C.STEP + walk, "base_channel_ticks":base_channel, "lantern_path":lamp}


func issue_summon(card_id: String, lane: int, x: float) -> Dictionary:
	var p := preview_summon(card_id, lane, x)
	if p.ok:
		_reserve(p)
	return p


func _reserve(p: Dictionary) -> void:
	p.seq = _record("summon_start", p.duplicate())
	p.status = "pending"
	d.reserved += p.cost
	if p.lantern_path:
		d.roguelike.battle_used.lantern_path = p.seq
	d.orders.append(p.duplicate())


func _orders(closing := false) -> void:
	for order in d.orders:
		if order.status != "pending":
			continue
		var reason := ""
		if closing or not _open():
			reason = "波次结束" if closing else "生产窗关闭"
		elif d.city.has("field") and not Field.controlled(d,order.pos):
			reason = "失去控制"
		elif not d.city.has("field") and not _controlled(order.lane, order.x):
			reason = "失去控制"
		elif d.tick < order.due_tick:
			continue
		elif d.city.has("field"):
			order.landings = Combat.landings(d,order.pos,order.count)
			if not order.landings:
				reason = "落点已被占满"
		d.reserved -= order.cost
		if reason != "":
			order.status = "cancelled"
			order.reason = reason
			_emit("summon_cancel", order.duplicate())
		else:
			order.status = "landed"
			d.city.mana -= order.cost
			d.report.mana_spent += order.cost
			_emit("summon_land", order.duplicate())
			if d.has("supply"):
				d.report.teleport_mana += order.cost
				Supply.take(d.city.barracks[order.slot],order.card_id,order.count)
				_depart_batch(order.card_id,order.lane,order.x,"active",order.count,order.instance_id,order.get("flag",0),order)
			else:
				_produce(order.card_id, order.lane, order.x, "active")


func _bridge_x(u: Dictionary) -> float:
	return clampf(u.x, C.BRIDGE_LEFT, C.BRIDGE_RIGHT)


func preview_transfer(from_lane: int, ratio_key: String) -> Dictionary:
	if d.city.has("field") or d.result != "" or from_lane not in [0, 1] or not RATIOS.has(ratio_key):
		return _reject("调兵指令无效")
	var candidates := []
	var bell: bool = Relics.has_relic(d.city, "soul_bell") and not d.roguelike.battle_used.has("soul_bell")
	var bridge_rate: float = Relics.DEFS.soul_bell.speed if bell else 1.0
	var total := 0
	for u in d.units:
		if u.enemy or u.lane != from_lane:
			continue
		total += 1
		if u.to_lane >= 0 or u.root_until > d.tick or u.speed <= 0 or u.engaged:
			continue
		var distance := absf(u.x - _bridge_x(u))
		var vertical := absf(u.y - C.LANE_Y[1 - from_lane])
		candidates.append({"uid": u.uid, "distance": distance,
			"eta": (ceili(distance * C.TICK_HZ / u.speed) + ceili(vertical * C.TICK_HZ / (u.speed * bridge_rate))) * C.STEP})
	if candidates.is_empty():
		return {"ok":false, "reason":"暂无可调部队", "lane_total":total, "eligible_count":0, "blocked_count":total, "count":0}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.uid < b.uid if a.distance == b.distance else a.distance < b.distance)
	var count := maxi(1, floori(float(candidates.size()) / RATIOS[ratio_key]))
	var ids := []
	var eta := 0.0
	for i in count:
		ids.append(candidates[i].uid)
		eta = maxf(eta, candidates[i].eta)
	return {"ok": true, "reason": "", "from_lane": from_lane, "to_lane": 1 - from_lane,
		"lane_total":total, "eligible_count":candidates.size(), "blocked_count":total - candidates.size(),
		"ratio_key":ratio_key, "uids":ids, "count":count, "left":total-count, "eta_sec":eta, "soul_bell":bell}


func issue_transfer(from_lane: int, ratio_key: String) -> Dictionary:
	var p := preview_transfer(from_lane, ratio_key)
	if p.ok:
		p.seq = _record("transfer_start", p.duplicate(true))
		if p.soul_bell:
			d.roguelike.battle_used.soul_bell = {"seq":p.seq, "uids":p.uids.duplicate()}
		for u in d.units:
			if u.uid in p.uids:
				if d.city.has("flags"):
					u.temporary = {"lane":p.to_lane,"command":"LANE","hold_x":C.NEAR_END}
				u.to_lane = p.to_lane
				u.bridge_x = _bridge_x(u)
				u.transfer_seq = p.seq
				_end_fog(u)
		_update_lines()
	return p


func pending_count() -> int:
	var n := 0
	for row in d.wave.plan:
		if row.actual_tick < 0 and not row.cancelled:
			n += 1
	return n


func _produce(id: String, lane: int, x: float, source: String, camp_id := "") -> int:
	return _depart_batch(id,lane,x,source,0,camp_id)


func _depart_batch(id: String, lane: int, x: float, source: String, count: int, camp_id: String, flag := 0, row := {}) -> int:
	var card := City.resolve_card(d.city, d.city.cards[id])
	var r: Dictionary = d.roguelike
	if d.city.has("field"):
		var barrack: Dictionary = d.city.barracks[row.slot]
		var dest: Vector2 = row.get("pos",barrack.pos)
		lane = int(dest.y>M.GATE.y)
		card.depart = {"pos":dest,"behavior":"defend" if row.has("pos") else barrack.behavior,
			"origin":dest if source=="active" else M.GATE}
		if M.command(d.city.field):
			card.depart.rally_target = barrack.rally_target
		if d.city.field.has("wall_x") and source!="active":
			card.depart.origin = d.city.field.origins[row.slot]
		if row.has("landings"):
			card.depart.landings = row.landings
			card.depart.start = d.units.size()
	if source == "auto" and r.pending.get("event_id") == "fog_lantern" and r.pending.due_wave == d.wave.wave_index:
		var camps: Array = r.battle_used.get_or_add("fog_lantern", [])
		if camp_id not in camps:
			camps.append(camp_id)
			var fog: Dictionary = Relics.EVENTS.fog_lantern
			card.fog_speed = fog.light if lane == r.pending.lane else fog.dark
			card.fog_until = d.tick + fog.ticks
	_batch(card, lane, x, source, count if count else card.batch)
	if d.has("supply"):
		var batch: Dictionary = d.batches.back()
		batch.instance_id = camp_id
		if flag:
			batch.flag = flag
			for i in count:
				var u: Dictionary = d.units[-1-i]
				u.flag = flag
				u.joining = true
		batch.cost = float(card.cost) * count / card.batch
	return card.interval_ticks


func _batch(card: Dictionary, lane: int, x: float, source: String, count: int, plan_id := -1) -> void:
	var id: int = d.batches.size()
	d.batches.append({"id": id, "card_id": card.id, "kind": card.kind, "lane": lane, "x": x,
		"source": source, "tick": d.tick, "count": count, "cost": card.cost, "plan_id": plan_id})
	if d.city.get("field",{}).has("wall_x") and source!="enemy":
		d.batches.back().lost = 0
	if source == "auto":
		d.report.auto_batches += 1
	for i in count:
		_spawn(card, lane, x, source == "enemy", id)


func _spawn(card: Dictionary, lane: int, x: float, enemy: bool, batch_id: int, parent := -1) -> Dictionary:
	d.uid += 1
	var u := card.duplicate(true)
	var index := lane * 2 + int(enemy)
	var file: int = d.files[index] % C.FRONT_WIDTH
	d.files[index] += 1
	u.merge({"uid": d.uid, "enemy": enemy, "batch_id": batch_id, "parent_uid": parent,
		"lane": lane, "x": x, "y": C.LANE_Y[lane] + (file - (C.FRONT_WIDTH - 1) * 0.5) * C.FILE_GAP,
		"to_lane": -1, "bridge_x": 0.0, "transfer_seq": -1, "target": -1,
		"initial_max_hp": u.hp, "current_max_hp": u.hp, "stable_ticks_left": u.stable_ticks,
		"age": 0, "ready_tick": d.tick, "root_until": 0, "slow_until": 0, "web_used": false,
		"poison_until": -1, "poison_next": -1, "poison_source": -1, "slam_tick": d.tick + C.SLAM_PERIOD,
		"engaged": false, "queue": 0, "siphon_hits":0, "frost_until":0})
	if C.BOSS_SUMMON.has(u.kind):
		u.calls = 0
		u.call_tick = d.tick + C.BOSS_SUMMON[u.kind].period
	if u.kind == "boss_monarch" and d.wave.get("rules_version", 10 if d.wave.wave_index == 10 else 0) >= 10:
		u.enraged = false
	if d.city.has("field"):
		Combat.spawn(d,u)
	d.units.append(u)
	_emit("spawn", {"uid": u.uid, "lane": lane, "x": u.x, "y": u.y, "kind": u.kind,
		"enemy": enemy, "batch_id": batch_id, "parent_uid": parent, "is_boss":u.is_boss})
	if not enemy:
		for organ in ["bat_wing","keen_eye","giant_heart"]:
			if organ in u.organs:
				_trigger(organ)
	return u


func _dispatch() -> void:
	if d.has("supply"):
		Supply.advance(self)
	elif _open():
		for slot in d.city.barracks.size():
			var b: Dictionary = d.city.barracks[slot]
			if b.card_id != "" and b.next_tick <= d.tick:
				var base_ticks := _produce(b.card_id, b.lane, C.GATE_X, "auto", b.instance_id)
				if b.pending_card_id != "":
					_emit("barrack_switch", {"slot":slot, "old_card_id":b.card_id, "card_id":b.pending_card_id})
					b.card_id = b.pending_card_id
					b.pending_card_id = ""
					b.next_tick = d.tick + barrack_interval_ticks(slot)
				else:
					var pct: int = d.city.buildings[b.instance_id].interval_pct
					b.next_tick = d.tick + U.scaled_interval_ticks(base_ticks, pct)
				b.erase("cycle_ticks")
				_drum_schedule(b)
	for row in d.wave.plan:
		if row.actual_tick < 0 and not row.cancelled and row.due_tick <= d.tick:
			var places := []
			if d.city.get("field",{}).has("wall_x"):
				places = Combat.entry_places(d,row.pos,row.count)
				if places.size()!=row.count:
					continue
			row.actual_tick = d.tick
			var enemy := U.stats(row.kind)
			if enemy.is_boss and d.wave.has("difficulty"):
				enemy.hp = ceili(enemy.hp * C.DIFFICULTIES[d.wave.difficulty].boss_hp / 100.0)
			if row.kind == "enemy_spider" and d.wave.get("theme") == "spider_nest":
				enemy.organs = ["web_silk","venom_sac"]
			if d.city.has("field"):
				enemy.depart = {"origin":row.pos,"post":row.post}
				if places:
					enemy.depart.merge({"landings":places,"start":d.units.size(),"task":row.task,"goal":row.route.back(),"route":row.route})
			_batch(enemy, row.lane, row.pos.x if d.city.has("field") else C.BARRACKS_X, "enemy", row.count, row.id)


func _drum_schedule(b: Dictionary, opening_batch := false) -> void:
	var r: Dictionary = d.roguelike
	if r.opening.get("drum_id") != b.instance_id:
		return
	if d.tick == 0 or opening_batch:
		var advance := Rogue.drum_advance(b.next_tick-d.tick, d.wave.time_limit_ticks-d.tick)
		if advance > 0:
			r.battle_used.empty_coffin_drum = {"advance":advance, "second_tick":b.next_tick - advance}
			b.next_tick -= advance
			b.cycle_ticks = b.next_tick-d.tick
	elif r.battle_used.has("empty_coffin_drum") and d.tick == r.battle_used.empty_coffin_drum.second_tick:
		# 第三批从原第二批时刻计算。即使中途升级或换产也不额外赚一个周期。
		b.next_tick += r.battle_used.empty_coffin_drum.advance
		b.cycle_ticks = b.next_tick - d.tick


func _suppress(lane: int, exposed := {}) -> void:
	var line: Dictionary = d.lanes[lane]
	if line.delay_ticks >= C.SUPPRESS_LIMIT:
		return
	var delayed := false
	for row in d.wave.plan:
		if row.kind not in U.BOSSES and row.lane == lane and row.actual_tick < 0 and not row.cancelled and (not exposed or exposed.has(row.id)):
			row.due_tick += 1
			delayed = true
	if delayed:
		line.delay_ticks += 1
		_emit("suppress", {"lane": lane, "delay_ticks": line.delay_ticks})


func _update_lines() -> void:
	if d.city.has("field"):
		return
	for lane in 2:
		var line: Dictionary = d.lanes[lane]
		line.front_x = C.GATE_X
		line.count = 0
		var enemy_x := C.BARRACKS_X
		for u in d.units:
			if u.lane != lane or u.to_lane >= 0:
				continue
			if u.enemy:
				enemy_x = minf(enemy_x, u.x)
			else:
				line.count += 1
				line.front_x = maxf(line.front_x, u.x)
		# 本波只有沿路步行的地面兵。敌方最靠左的单位切断其后整段土地。
		line.control_x = clampf(minf(line.front_x, enemy_x - C.MELEE), C.NEAR_END, C.DROP_MAX)

func _nearest(u: Dictionary, opponents: Array) -> Dictionary:
	var best := {}
	var dist := INF
	for v in opponents:
		if u.to_lane < 0 and v.to_lane < 0 and v.lane != u.lane:
			continue
		var dx: float = v.x - u.x
		var dy: float = v.y - u.y
		var r2 := dx * dx + dy * dy
		if (v.to_lane >= 0 or u.to_lane >= 0) and r2 > u.reach * u.reach:
			continue
		if r2 < dist:
			dist = r2
			best = v
	return best


func _travel(u: Dictionary, stride: float) -> void:
	if u.x != u.bridge_x:
		u.x = move_toward(u.x, u.bridge_x, stride)
		return
	var y: float = C.LANE_Y[u.to_lane]
	if u.transfer_seq > 0 and u.transfer_seq == d.roguelike.battle_used.get("soul_bell", {}).get("seq"):
		stride *= Relics.DEFS.soul_bell.speed
	u.y = move_toward(u.y, y, stride)
	if u.y == y:
		u.lane = u.to_lane
		u.to_lane = -1
		if u.transfer_seq > 0:
			_emit("transfer_arrive", {"uid": u.uid, "lane": u.lane, "seq": u.transfer_seq,
				"command": d.lanes[u.lane].command})


func _trigger(organ: String, amount := 0) -> void:
	var r: Dictionary = d.report
	r.organ_triggers[organ] = r.organ_triggers.get(organ, 0) + 1
	if amount > 0:
		r.organ_amounts[organ] = r.organ_amounts.get(organ, 0) + amount


func _retaliate(target: Dictionary, attacker_uid: int) -> void:
	if d.wave.get("rules_version")!=C.COMMAND_RULES or target.enemy or target.x<M.GATE.x or attacker_uid<=0:
		return
	if target.retaliate_uid!=attacker_uid:
		if target.retaliate_uid>0 and d.tick<target.retaliate_switch and d.tick<target.retaliate_until:
			return
		target.retaliate_uid = attacker_uid
		target.retaliate_switch = d.tick+C.RETALIATE_CD
	target.retaliate_until = d.tick+C.RETALIATE_TICKS


func _hit(target: Dictionary, amount: int, damage: Dictionary, attacker_uid := -1) -> int:
	if "iron_plate" in target.organs:
		var saved := floori(amount * C.PLATE_REDUCTION)
		amount -= saved
		_trigger("iron_plate", saved)
		_emit("plate_block", {"uid":target.uid, "amount":saved})
	if d.has("skill") and Tactics.protected(d,target):
		amount = roundi(amount*(1.0-C.LORD_SKILLS.warden.reduction))
	damage[target.uid] = damage.get(target.uid, 0) + amount
	if amount>0 and not target.enemy:
		_retaliate(target,attacker_uid)
	return amount


func _effects(u: Dictionary, damage: Dictionary) -> void:
	if u.poison_next == d.tick and d.tick <= u.poison_until:
		u.poison_next += C.TICK_HZ
		var poison := C.POISON_DAMAGE
		if d.has("skill") and Tactics.protected(d,u):
			poison = roundi(poison*(1.0-C.LORD_SKILLS.warden.reduction))
		damage[u.uid] = damage.get(u.uid, 0) + poison
		if poison>0 and not u.enemy:
			_retaliate(u,u.poison_source)
		if u.enemy: # 造物战报只统计我方施毒
			_trigger("venom_sac", C.POISON_DAMAGE)
		_emit("poison_tick", {"uid":u.poison_source, "target":u.uid, "amount":poison})
	if not u.is_boss or u.kind not in C.SLAM_BOSSES:
		return
	var radius: float = u.get("warned_radius", C.ENRAGE_RADIUS if u.get("enraged", false) else C.SLAM_RADIUS)
	var area := {"uid":u.uid, "lane":u.lane, "x":u.x, "y":u.y, "radius":radius, "due_tick":u.slam_tick}
	if d.tick == u.slam_tick - _warning(u):
		if u.has("enraged"):
			u.warned_radius = radius # 预警后才狂怒也不能扩大本次打击范围。
		_emit("boss_warning", area)
	if d.tick == u.slam_tick:
		u.erase("warned_radius")
		u.slam_tick += _slam_period(u)
		area.targets = []
		area.amount = C.SLAM_DAMAGE
		for v in d.units:
			if not v.enemy and (not v.has("deployed") or v.x>=M.GATE.x) and Vector2(u.x,u.y).distance_to(Vector2(v.x,v.y)) <= radius:
				_hit(v, C.SLAM_DAMAGE, damage,u.uid)
				area.targets.append(v.uid)
		_emit("boss_slam", area)


func _warning(u: Dictionary) -> int:
	return C.COLOSSUS_WARNING if u.kind == "boss_iron_colossus" else C.SLAM_WARNING


func _slam_period(u: Dictionary) -> int:
	return roundi(C.SLAM_PERIOD * C.ENRAGE_PERIOD) if u.get("enraged", false) else C.SLAM_PERIOD


func _guards(u: Dictionary, kind: String, lane: int) -> void:
	var guard := U.stats(kind)
	guard.is_summoned_minion = true
	if d.city.has("field"):
		guard.depart = {"origin":M.point(u),"post":0}
	var ids := []
	for i in C.GUARDS_PER_CALL:
		var unit := _spawn(guard, lane, u.x, true, u.batch_id, u.uid)
		ids.append(unit.uid)
	_emit("boss_summon", {"uid":u.uid, "lane":lane, "x":u.x, "y":u.y if d.city.has("field") else C.LANE_Y[lane], "kind":kind, "uids":ids})


func _mass_heal(u: Dictionary) -> void:
	var origin := Vector2(u.x, u.y)
	for v in d.units:
		if v.enemy and v.uid != u.uid and v.hp < v.current_max_hp \
				and origin.distance_to(Vector2(v.x,v.y)) <= C.LICH_HEAL_RADIUS:
			var gain := heal(v.uid, C.LICH_HEAL)
			_emit("siphon_heal", {"uid":u.uid, "target":v.uid, "amount":gain})


func _boss_call(u: Dictionary) -> void:
	var spec: Dictionary = C.BOSS_SUMMON[u.kind]
	u.calls += 1
	u.call_tick += spec.period
	if u.kind == "boss_crypt_lich":
		_mass_heal(u)
	_guards(u, spec.guard, u.lane)


func _enrage(u: Dictionary) -> void:
	u.enraged = true
	u.cooldown = roundi(u.cooldown * C.ENRAGE_PERIOD)
	u.ready_tick = mini(u.ready_tick, d.tick + u.cooldown)
	# 已出现的预警保留完整时长；往后的重击使用缩短后的周期。
	u.slam_tick = mini(u.slam_tick, d.tick + _slam_period(u))
	_emit("boss_enrage", {"uid":u.uid, "lane":u.lane, "x":u.x, "y":u.y})
	for lane in 2:
		_guards(u, "bone_guard", lane)


func _cooldown(u: Dictionary) -> int:
	var ticks: float = u.cooldown
	if d.tick < u.frost_until:
		ticks *= O.DEFS.frost_touch.interval
	if d.tick < u.get("horn_until",0):
		ticks /= C.LORD_SKILLS.harbinger.frequency
	return ceili(ticks)


func _siphon(u: Dictionary) -> void:
	var spec: Dictionary = O.DEFS.soul_siphon
	u.siphon_hits += 1
	if u.siphon_hits < spec.hits:
		return
	u.siphon_hits = 0
	var best := {}
	var origin := Vector2(u.x, u.y)
	for ally in d.units:
		if ally.has("deployed") and ally.x<M.GATE.x:
			continue
		if ally.enemy != u.enemy or ally.uid == u.uid or (not d.city.has("field") and ally.lane != u.lane) or ally.hp >= ally.current_max_hp:
			continue
		if origin.distance_squared_to(Vector2(ally.x, ally.y)) > spec.radius * spec.radius:
			continue
		if best.is_empty() or ally.hp * best.current_max_hp < best.hp * ally.current_max_hp:
			best = ally
	if best.is_empty():
		return
	var gain := heal(best.uid, spec.enemy_heal if u.enemy else spec.heal)
	if not u.enemy:
		_trigger("soul_siphon", gain)
	_emit("siphon_heal", {"uid":u.uid, "target":best.uid, "amount":gain})


func _strike(u: Dictionary, target: Dictionary, damage: Dictionary) -> void:
	u.ready_tick = d.tick + _cooldown(u)
	var amount: int = u.damage
	var fang: Dictionary = O.DEFS.wolf_fang
	if "wolf_fang" in u.organs and target.hp <= target.initial_max_hp * fang.threshold:
		amount = ceili(amount * fang.damage)
		_trigger("wolf_fang", amount - u.damage)
	if "web_silk" in u.organs and not u.web_used:
		var web: Dictionary = O.DEFS.web_silk
		u.web_used = true
		if not u.enemy:
			_trigger("web_silk")
		target.root_until = maxi(target.root_until, d.tick + web.root)
		target.slow_until = target.root_until + web.slow
		_emit("web_root", {"uid": u.uid, "target": target.uid, "until": target.root_until})
	var remaining := maxi(0, target.hp - damage.get(target.uid, 0))
	amount = _hit(target, amount, damage,u.uid)
	if "soul_siphon" in u.organs:
		_siphon(u)
	if "frost_touch" in u.organs:
		target.frost_until = d.tick + O.DEFS.frost_touch.ticks
		if not u.enemy:
			_trigger("frost_touch")
		_emit("frost_apply", {"uid":u.uid, "target":target.uid, "until":target.frost_until})
	if "venom_sac" in u.organs:
		if target.poison_until < d.tick:
			target.poison_next = d.tick + C.TICK_HZ
		target.poison_source = u.uid
		target.poison_until = d.tick + C.POISON_TICKS
		_emit("poison_apply", {"uid":u.uid, "target":target.uid, "until":target.poison_until})
	if "leech_fang" in u.organs:
		var gain := heal(u.uid, roundi(mini(remaining, amount) * C.LEECH))
		if gain > 0:
			_trigger("leech_fang", gain)
			_emit("leech_heal", {"uid":u.uid, "amount":gain})
	if "thorn_shell" in target.organs and u.reach <= C.MELEE:
		var reflected := ceili(amount * C.REFLECT)
		damage[u.uid] = damage.get(u.uid, 0) + reflected
		if reflected>0 and not u.enemy:
			_retaliate(u,target.uid)
		_trigger("thorn_shell", reflected)
		_emit("thorn_reflect", {"uid":target.uid, "target":u.uid, "amount":reflected})
	_emit("hit", {"uid": u.uid, "target": target.uid, "amount": amount})


func _building_hit(u: Dictionary, building: String) -> void:
	u.ready_tick = d.tick + _cooldown(u)
	var amount: int = u.damage
	match building:
		"gate":
			amount = mini(d.city.gate_hp, amount)
			d.city.gate_hp -= amount
			d.lanes[u.lane].last_gate_hit_tick = d.tick
			var r: Dictionary = d.report
			if amount > 0 and r.first_gate_hit_tick < 0:
				r.first_gate_hit_tick = d.tick
				if d.roguelike.enabled:
					d.roguelike.gate_damaged = true
			if d.city.has("field"):
				var strike := {"pos":M.point(u),"tick":d.tick,"amount":amount,"kind":u.kind}
				if d.city.field.has("wall_x"):
					strike.from = M.point(u)
					strike.pos = Vector2(M.GATE.x,u.y)
				r.gate_hits.append(strike)
			r.gate_damage_by_lane[u.lane] += amount
			r.gate_damage_by_kind[u.kind] = r.gate_damage_by_kind.get(u.kind, 0) + amount
		"post":
			var line: Dictionary = d.lanes[u.lane]
			line.post_hp = maxi(0, line.post_hp - u.damage)
		"camp":
			d.camp_hp = maxi(0, d.camp_hp - u.damage)
	var hit := {"uid": u.uid, "kind": u.kind, "amount": amount, "lane": u.lane}
	if d.city.has("field"):
		var pos := M.GATE if building=="gate" else M.CAMP
		if building=="gate" and d.city.field.has("wall_x"):
			pos.y = u.y
		hit.merge({"x":pos.x,"y":pos.y,"pos":pos,"from":M.point(u)})
	_emit(building + "_hit", hit)


func _end_fog(u: Dictionary) -> void:
	u.erase("fog_until")
	u.erase("fog_speed")


func _combat() -> Dictionary:
	if d.city.has("field"):
		return Combat.advance(self)
	# 同一拍先索敌和分配前排，再执行行军/攻击。伤害统一入账，互杀与遍历顺序无关。
	var teams := [[], []]
	for u in d.units:
		teams[int(u.enemy)].append(u)
	var by_id := {}
	if d.has("links"):
		for u in d.units:
			by_id[u.uid] = u
	var places := [0, 0, 0, 0]
	var presses := [false, false]
	var actions := []
	for u in d.units:
		var line: Dictionary = d.lanes[u.lane]
		var order: Dictionary = Flags.resolve(self,u,by_id) if not u.enemy and by_id else line
		var target: Dictionary = by_id[order.target] if order.command=="FOCUS" else _nearest(u, teams[int(not u.enemy)])
		if u.enemy and d.has("skill"):
			target = Tactics.aim(self,u,target,teams[0],by_id)
		if d.tick<u.get("horn_until",0) and order.command=="FOCUS":
			target = Tactics.intercept(u,target,teams[1],target.x)
		u.target = target.get("uid", -1)
		var in_range := false
		if not target.is_empty():
			in_range = Vector2(u.x, u.y).distance_squared_to(Vector2(target.x, target.y)) <= u.reach * u.reach
			if in_range and target.has("fog_until"):
				_end_fog(target)
		if u.has("fog_until") and (in_range or d.tick >= u.fog_until):
			_end_fog(u)
		var building := "gate" if u.enemy else ("post" if line.post_hp > 0 else "camp")
		var goal := C.GATE_X if u.enemy else (C.BARRACKS_X if building == "post" else C.CAMP_X)
		var attack: bool = u.enemy or order.command == ATTACK
		var intact: bool = building != "camp" or (d.camp_hp > 0 and not d.wave.get("camp_invulnerable", false))
		var on_building: bool = intact and attack and not in_range and absf(goal - u.x) <= u.reach and u.to_lane < 0
		if not attack:
			goal = C.GATE_X if order.command==RETREAT else order.hold_x
			if order.command=="FOCUS" and in_range:
				goal = u.x
			if order.command == HOLD and not target.is_empty() and target.x <= goal + C.GUARD_RADIUS:
				goal = u.x if in_range else target.x
		elif not target.is_empty() and not on_building:
			if u.enemy or not intact:
				goal = target.x
			else:
				goal = minf(goal, target.x)
		u.engaged = false
		var index: int = u.lane * 2 + int(u.enemy)
		var waiting: bool = u.queue > 0 and places[index] >= C.FRONT_WIDTH
		u.queue = 0
		if (in_range or on_building or waiting) and u.reach <= C.MELEE:
			places[index] += 1
			u.queue = maxi(0, places[index] - C.FRONT_WIDTH)
			if u.queue > 0:
				if attack or order.command in [HOLD,"FOCUS"]:
					var row := ceili(float(u.queue) / C.FRONT_WIDTH)
					var anchor: float = target.x if not target.is_empty() and not on_building else goal
					goal = anchor + (1 if u.enemy else -1) * (C.MELEE + C.ROW_GAP * row)
					if not attack:
						goal = minf(goal, order.hold_x + C.GUARD_RADIUS)
				in_range = false
				on_building = false
			else:
				u.engaged = in_range and u.to_lane < 0
		if u.enemy and d.has("skill") and not in_range and not on_building:
			goal = Tactics.formation(d,u,goal,by_id)
		actions.append([u, target, in_range, on_building, building, goal, attack])
	var damage := {}
	for unit in d.units:
		_effects(unit, damage)
	for action in actions:
		var u: Dictionary = action[0]
		var stride: float = u.speed * C.STEP
		if d.tick < u.get("horn_until",0):
			stride = Tactics.limit_stride(u,teams[1],action[5],stride*C.LORD_SKILLS.harbinger.speed)
		if d.tick < u.root_until or (u.is_boss and u.kind in C.SLAM_BOSSES and d.tick >= u.slam_tick - _warning(u)):
			stride = 0
		elif d.tick < u.slow_until:
			stride *= O.DEFS.web_silk.speed
		if d.tick < u.frost_until:
			stride *= O.DEFS.frost_touch.speed
		if d.tick < u.get("fog_until", 0):
			stride *= u.fog_speed
		if action[2] and d.tick >= u.ready_tick:
			_strike(u, action[1], damage)
		if u.to_lane >= 0:
			_travel(u, stride)
		elif action[3]:
			if action[4] == "post":
				presses[u.lane] = true
			if d.tick >= u.ready_tick:
				_building_hit(u, action[4])
		elif not action[2] or not action[6]:
			u.x = move_toward(u.x, clampf(action[5], C.GATE_X, C.CAMP_X), stride)
	for lane in 2:
		if presses[lane]:
			_suppress(lane)
	return damage


func heal(uid: int, amount: int) -> int:
	for u in d.units:
		if u.uid == uid and amount > 0:
			var gain := mini(amount, u.current_max_hp - u.hp)
			u.hp += gain
			return gain
	return 0


func _altar(u: Dictionary, post: Dictionary) -> void:
	if d.tick%C.TICK_HZ!=0 or u.hp>=u.current_max_hp:
		return
	var pct := C.ALTAR_HEAL_PCT
	if Relics.has_relic(d.city,"lantern_path"):
		pct *= 1.0+Relics.LANTERN_HEAL_BONUS/100.0
	var amount := mini(u.current_max_hp-u.hp,maxi(1,roundi(u.current_max_hp*pct)))
	u.hp += amount
	d.report.altar_heals += amount
	_emit("altar_pulse",{"uid":u.uid,"pos":post.pos,"amount":amount})


func _decay(u: Dictionary) -> void:
	if not u.get("deployed",true):
		return
	if not u.enemy and d.wave.get("rules_version")==C.COMMAND_RULES:
		var post: Dictionary = d.city.field.posts[0]
		if post.active and M.point(u).distance_squared_to(post.pos)<=post.radius*post.radius:
			_altar(u,post)
			return
	if d.tick < u.get("stitch_until",0):
		return
	u.age += 1
	if u.stable_ticks_left > 0:
		u.stable_ticks_left -= 1
	elif u.decay_rate_per_sec > 0:
		var elapsed: int = u.age - u.stable_ticks
		if elapsed % C.TICK_HZ == 0:
			var seconds := elapsed * C.STEP
			u.current_max_hp = maxi(0, ceili(u.initial_max_hp * (1.0 - seconds * u.decay_rate_per_sec)))
			u.hp = mini(u.hp, u.current_max_hp)


func _credit_kill() -> void:
	d.report.kills += 1
	if d.report.kill_mana < C.KILL_BUDGET and d.city.mana < d.city.mana_cap:
		d.city.mana += 1
		d.report.kill_mana += 1


func _blast(u: Dictionary, damage: Dictionary) -> void:
	if u.has("deployed") and u.x<M.GATE.x:
		return
	var core: Dictionary = O.DEFS.volatile_core
	var targets := []
	var origin := Vector2(u.x, u.y)
	for v in d.units:
		if v.enemy and origin.distance_squared_to(Vector2(v.x, v.y)) <= core.radius * core.radius:
			_hit(v, core.damage, damage)
			targets.append(v.uid)
	_trigger("volatile_core", core.damage * targets.size())
	_emit("volatile_blast", {"uid":u.uid, "lane":u.lane, "x":u.x, "y":u.y,
		"radius":core.radius, "amount":core.damage, "targets":targets})


func _distill(u: Dictionary) -> void:
	var amount: int = d.city.get("furnace_mana", 0)
	if amount == 0:
		return
	var gained := mini(amount, mini(d.city.furnace_cap - d.get("furnace_mana_gained", 0), d.city.mana_cap - d.city.mana))
	if gained <= 0:
		return
	d.city.mana += gained
	d.furnace_mana_gained = d.get("furnace_mana_gained", 0) + gained
	_emit("furnace_distill", {"lane":u.lane, "x":u.x, "y":u.y, "amount":gained})


func _casualties(damage: Dictionary) -> void:
	# 先判定本拍战斗致死，爆炸并入同一份伤害表。敌人排在爆炸者之前也只退场一次。
	for u in d.units:
		if not u.enemy and "volatile_core" in u.organs and damage.get(u.uid, 0) >= u.hp:
			_blast(u, damage)
	# Exclude lethal hits and freeze a contested aura before this tick's decay.
	if d.wave.get("rules_version")==C.COMMAND_RULES:
		Field.capture(self,false,damage)
	var alive := []
	var split := []
	var bosses := []
	for u in d.units:
		u.hp -= damage.get(u.uid, 0)
		if u.hp <= 0:
			if not u.enemy and u.has("deployed") and u.parent_uid<0:
				d.batches[u.batch_id].lost += 1
			_emit("kill", {"uid": u.uid, "kind": u.kind, "enemy": u.enemy, "lane": u.lane,
				"reason": COMBAT_DEATH, "x": u.x, "y": u.y})
			if u.enemy and not u.is_summoned_minion:
				_credit_kill()
				if u.is_boss and u.kind == d.wave.get("boss_kind","boss_monarch"):
					d.report.boss_dead = true
				if U.REMAINS.has(u.kind):
					d.report.defeated.append({"uid":u.uid, "kind":u.kind})
			elif not u.enemy and not u.is_summoned_minion:
				_distill(u)
				if "bone_marrow" in u.organs:
					split.append(u)
			continue
		_decay(u)
		if u.current_max_hp <= 0:
			if not u.enemy and u.has("deployed") and u.parent_uid<0:
				d.batches[u.batch_id].lost += 1
			var retired := {"uid": u.uid, "reason": DESPAWN, "lane": u.lane, "kind": u.kind}
			if d.city.has("field"):
				retired.merge({"x":u.x,"y":u.y})
			_emit("despawn", retired)
		else:
			alive.append(u)
			if u.is_boss:
				bosses.append(u)
	d.units = alive
	# 伤害和退场先结清。护卫不进入原生批次账，下拍才参战。
	for boss in bosses:
		if boss.has("calls") and boss.calls < C.GUARD_CALL_LIMIT and d.tick >= boss.call_tick:
			_boss_call(boss)
		if boss.has("enraged") and not boss.enraged and boss.hp <= boss.initial_max_hp * C.ENRAGE_THRESHOLD:
			_enrage(boss)
	var marrow: Dictionary = O.DEFS.bone_marrow
	for parent in split:
		for i in marrow.count:
			_trigger("bone_marrow")
			var stats := U.stats(marrow.child)
			if d.city.has("field"):
				stats.depart = {"origin":M.point(parent),"behavior":"defend","pos":M.point(parent)}
			var child := _spawn(stats, parent.lane, parent.x, false, parent.batch_id, parent.uid)
			if parent.to_lane >= 0:
				child.y = parent.y
				# 在桥上裂生的骨卒脱离派遣，就近返回主路。
				child.to_lane = 0 if child.y < (C.LANE_Y[0] + C.LANE_Y[1]) * 0.5 else 1
				child.bridge_x = child.x
				events.back().y = child.y
			_emit("split_spawn", {"uid": child.uid, "parent_uid": parent.uid})


func _recycle() -> void:
	var theoretical := 0.0
	var eligible := 0
	for u in d.units:
		if u.enemy or u.is_summoned_minion or not u.get("deployed",true):
			continue
		var batch: Dictionary = d.batches[u.batch_id]
		theoretical += float(batch.cost) / batch.count * u.hp / u.initial_max_hp * C.RECYCLE_RATE
		eligible += 1
	var cap: float = d.city.mana_cap * C.RECYCLE_CAP
	var capped := minf(theoretical, cap)
	var space: int = d.city.mana_cap - d.city.mana
	var amount := floori(minf(capped, space))
	d.report.recycle = {"eligible": eligible, "theoretical": theoretical, "cap": cap,
		"cap_loss": theoretical - capped, "space": space, "received": amount,
		"overflow": maxf(0.0, capped - space), "rounding": minf(capped, space) - amount}
	d.city.mana += amount


func _finish(result: String) -> void:
	d.result = result
	d.city.phase = "end"
	_orders(true)
	if d.has("supply"):
		d.supply.marches.clear()
		d.supply.erase("assembly")
		if d.has("links"):
			d.links.clear()
			d.rotation.clear()
		for b in d.city.barracks:
			b.stock.clear()
			b.erase("free_pending")
	for row in d.wave.plan:
		if row.actual_tick < 0:
			row.cancelled = true
			d.report.cancelled_enemies += row.count
	if result not in [DEFEAT, DEFEAT_TIMEOUT]:
		_recycle()
	for u in d.units:
		if u.enemy:
			d.report.withdrawn += int(not u.is_summoned_minion)
		elif result not in [DEFEAT, DEFEAT_TIMEOUT]:
			_emit("recycle", {"uid": u.uid, "reason": WAVE_RECYCLE, "eligible": not u.is_summoned_minion and u.get("deployed",true)})
	d.units.clear()
	if d.city.has("field"):
		Field.capture(self,true)
	_update_lines()
	_emit("wave_end", {"result": result, "report": d.report.duplicate(true)})


func _judge() -> void:
	if d.city.gate_hp <= 0:
		_finish(DEFEAT)
	elif d.wave.wave_type == "timed_hold":
		if d.tick + 1 >= d.wave.time_limit_ticks:
			_finish(VICTORY_HOLD)
	elif d.wave.wave_type == "timed_siege":
		if d.camp_hp <= 0:
			_finish(VICTORY_SIEGE)
		elif d.tick + 1 >= d.wave.time_limit_ticks:
			_finish(DEFEAT_TIMEOUT)
	elif d.wave.wave_type == "boss_hunt":
		if d.report.boss_dead:
			_finish(VICTORY_BOSS)
	elif d.wave.wave_type == "normal":
		if pending_count() > 0:
			if d.camp_hp <= 0:
				_finish(VICTORY_BREACH)
		else:
			for u in d.units:
				if u.enemy:
					return
			_finish(VICTORY_DEFEND)


func step() -> Array:
	if paused or d.result != "":
		return []
	events = d.pending_events
	d.pending_events = []
	if _open() and d.tick > 0:
		if d.city.mana >= d.city.mana_cap:
			d.regen = 0
		else:
			var period := C.SUPPLY_PERIOD if d.has("supply") else C.MANA_PERIOD
			if d.wave.get("rules_version")==C.COMMAND_RULES:
				# Keep both percentage factors integral, including lord and building bonuses.
				period *= 100
				d.regen += d.city.regen_pct*(100 + (C.ALTAR_REGEN_BONUS if d.city.field.posts[0].active else 0))
			else:
				d.regen += d.city.regen_pct
			if d.regen >= period * 100:
				d.regen -= period * 100
				d.city.mana += 1
	if not d.city.has("field"):
		_orders()
	if d.has("skill"):
		Tactics.advance(self)
	_dispatch()
	_casualties(_combat())
	if d.city.has("field") and d.wave.get("rules_version")!=C.COMMAND_RULES:
		Field.capture(self)
	_update_lines()
	# 失控当拍即取消，防止两次边界之间重新夺回后误落地。
	_orders()
	_judge()
	d.tick += 1
	return events.duplicate(true)
