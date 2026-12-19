extends RefCounted
const Squads = preload("res://army/sim/army_squads.gd")
## 库存含已锁定的人。规则 16 队列只保留尚未找到营口空位的成员，离营后逐人步行。
const C = preload("res://army/data/config.gd")
const Flags = preload("res://army/sim/army_flags.gd")
const City = preload("res://army/sim/army_city.gd")


static func begin(battle) -> void:
	var d: Dictionary = battle.d
	City.prepare_supply(d.city)
	d.supply = {"cursor":[-1,-1,-1], "waiting":[-1,-1,-1], "marches":[], "ticket":0}
	if d.city.has("field"):
		d.supply.made = {}
		d.supply.assembly = []
	d.report.production_mana = 0
	d.report.teleport_mana = 0
	d.report.free_batches = 0
	d.report.paid_batches = 0
	for i in d.city.barracks.size():
		var b: Dictionary = d.city.barracks[i]
		b.stock.clear()
		if b.card_id:
			if d.wave.get("rules_version")==C.COMMAND_RULES and b.policy=="stop":
				b.free_pending = true
			else:
				_make(battle,i,true)


static func blocked(s: Dictionary, b: Dictionary, d := {}) -> String:
	if not b.card_id:
		return "空营"
	if b.policy == "stop":
		return "停产"
	var fraction := 1.0 if b.policy=="stock" else 0.0
	if b.policy=="advance" and s.has("flags") and d and b.stock:
		var card := City.resolve_card(s,s.cards[b.card_id])
		fraction = float(Flags.allocation(d,b,card).left)/card.batch
	if City.stock_used(s,b) + fraction > City.stock_cap(s,b):
		return "满营"
	return ""


static func head(d: Dictionary) -> int:
	var camps: Array = d.city.barracks
	for priority in [2,1,0]:
		var first: int = d.supply.waiting[priority]
		if first >= 0:
			var waiting: Dictionary = camps[first]
			if waiting.priority == priority and waiting.next_tick <= d.tick and not blocked(d.city,waiting,d):
				return first
		for offset in range(1,camps.size()+1):
			var i: int = (d.supply.cursor[priority]+offset) % camps.size()
			var b: Dictionary = camps[i]
			if b.priority == priority and b.next_tick <= d.tick and not blocked(d.city,b,d):
				return i
	return -1


static func advance(battle) -> void:
	var d: Dictionary = battle.d
	var marches: Array = d.supply.marches
	var continuous: bool = d.city.get("field",{}).has("wall_x")
	var command: bool = d.wave.get("rules_version")==C.COMMAND_RULES
	if command and battle._open():
		for slot in d.city.barracks.size():
			var camp: Dictionary = d.city.barracks[slot]
			if camp.has("free_pending") and camp.policy=="advance":
				camp.erase("free_pending")
				_make(battle,slot,true)
	if continuous:
		_launch(battle)
	while not continuous and marches and marches[0].next_tick <= d.tick:
		var row: Dictionary = marches.pop_front()
		if d.city.has("field") and row.has("team"):
			d.supply.get_or_add("assembly",[]).append(row)
			continue
		battle._depart_batch(row.card_id,row.lane,C.GATE_X,"auto",row.count,row.instance_id,row.get("flag",0),row)
	if d.city.has("field") and not command:
		Squads.muster(battle)
		Squads.allocate(battle)
	if not battle._open():
		return
	for b in d.city.barracks:
		if b.card_id and blocked(d.city,b,d):
			if command and d.roguelike.opening.get("drum_id")==b.instance_id:
				var drum: Dictionary = d.roguelike.battle_used.get("empty_coffin_drum",{})
				if drum and drum.second_tick==b.next_tick and d.tick<=b.next_tick:
					drum.second_tick += 1
			b.next_tick = maxi(d.tick,b.next_tick) + 1
	var i := head(d)
	while i >= 0:
		var b: Dictionary = d.city.barracks[i]
		var cost: int = City.resolve_card(d.city,d.city.cards[b.card_id]).cost
		if d.city.mana - d.reserved - d.city.mana_floor < cost:
			d.supply.waiting[b.priority] = i
			break
		d.supply.waiting[b.priority] = -1
		d.city.mana -= cost
		d.report.production_mana += cost
		d.report.mana_spent += cost
		d.supply.cursor[b.priority] = i
		_make(battle,i,false)
		i = head(d)


# 同一营口满了只阻塞该营。按可用脚点分批离营，余数仍占原队名额。
static func _launch(battle) -> void:
	var d: Dictionary = battle.d
	var blocked_slots := {}
	for row in d.supply.marches.duplicate():
		if row.next_tick>d.tick:
			continue
		var origin: Vector2 = d.city.field.origins[row.slot]
		var places := []
		if not blocked_slots.has(row.slot):
			places = battle.Combat.street_places(d,origin,row.count)
		var n := places.size()
		if n:
			var departure: Dictionary = row.duplicate()
			departure.landings = places
			row.count -= n
			if not row.count:
				d.supply.marches.erase(row)
			battle._depart_batch(row.card_id,row.lane,origin.x,"auto",n,row.instance_id,0,departure)
			if row.has("team"):
				Squads.enlist(battle,d.units.slice(-n),row.team)
		if row.count:
			blocked_slots[row.slot] = true
			row.next_tick = d.tick+1


static func _make(battle, slot: int, free: bool) -> void:
	var d: Dictionary = battle.d
	var b: Dictionary = d.city.barracks[slot]
	var card := City.resolve_card(d.city,d.city.cards[b.card_id])
	if free:
		d.report.free_batches += 1
	else:
		d.report.paid_batches += 1
	if d.city.has("field"):
		if d.supply.has("made"):
			var made: Dictionary = d.supply.made
			made[card.id] = made.get(card.id,0) + card.batch
		if d.wave.get("rules_version")==C.COMMAND_RULES:
			march(d,slot,card.id,b.lane,card.batch)
		else:
			var prior: int = b.stock.get(card.id,0)
			b.stock[card.id] = prior + card.batch
			Squads.allocate(battle)
			var extra: int = b.stock.get(card.id,0) - prior
			if b.policy == "advance" and extra > 0:
				take(b,card.id,extra)
				march(d,slot,card.id,b.lane,extra)
	elif b.policy != "advance":
		b.stock[card.id] = b.stock.get(card.id,0) + card.batch
	elif d.city.has("flags"):
		var plan := Flags.allocation(d,b,card)
		d.rotation[plan.key] = plan.cursor
		if plan.left:
			b.stock[card.id] = b.stock.get(card.id,0)+plan.left
		for id in plan.picked:
			march(d,slot,card.id,Flags.get_flag(d.city,id).lane,plan.picked[id],id)
			if free:
				d.supply.marches.back().next_tick = 0
	elif free:
		march(d,slot,card.id,b.lane,card.batch)
		d.supply.marches.back().next_tick = 0
	else:
		march(d,slot,card.id,b.lane,card.batch)
	b.next_tick = d.tick + battle.barrack_interval_ticks(slot)
	b.erase("cycle_ticks")
	battle._drum_schedule(b,free and d.wave.get("rules_version")==C.COMMAND_RULES)


static func march(d: Dictionary, slot: int, id: String, lane: int, count: int, flag := 0) -> void:
	d.supply.marches.append({"instance_id":d.city.barracks[slot].instance_id, "slot":slot,
		"card_id":id, "count":count, "lane":lane, "next_tick":d.tick if d.city.get("field",{}).has("wall_x") else d.tick+C.COURTYARD_TICKS})
	if flag:
		d.supply.marches.back().flag = flag


static func locked(d: Dictionary, slot: int, id: String) -> int:
	var n := 0
	for order in d.orders:
		if order.status == "pending" and order.slot == slot and order.card_id == id:
			n += order.count
	return n


static func take(b: Dictionary, id: String, count: int) -> void:
	b.stock[id] -= count
	if b.stock[id] == 0:
		b.stock.erase(id)


static func decorate(v: Dictionary) -> void:
	var first := head(v)
	var budget: int = maxi(0,v.available_mana-v.city.mana_floor)
	for row in v.supply.marches:
		row.card = City.resolve_card(v.city,v.city.cards[row.card_id])
		row.card.batch = row.count
		row.remaining_ticks = maxi(0,row.next_tick-v.tick)
		row.interval_ticks = C.COURTYARD_TICKS
		row.march_ticks = C.COURTYARD_TICKS
	for i in v.city.barracks.size():
		var b: Dictionary = v.city.barracks[i]
		b.used = City.stock_used(v.city,b)
		b.capacity = City.stock_cap(v.city,b)
		b.ready = {}
		b.total = 0
		for id in b.stock:
			b.ready[id] = b.stock[id]-locked(v,i,id)
			b.total += b.ready[id]
		b.status = blocked(v.city,b,v)
		if not v.window_open:
			b.status = "已停产"
		elif not b.status and b.card.cost + v.city.mana_floor > v.city.mana_cap:
			b.status = "降低保留" if not b.card.over_mana_cap else "超上限"
		elif not b.status and b.remaining_ticks == 0:
			b.status = "排队" if first != i else ("差%d灵"%(b.card.cost-budget) if budget < b.card.cost else "就绪")


static func valid(d: Dictionary) -> bool:
	if not City.valid_supply(d.city) or not d.get("supply") is Dictionary:
		return false
	var s: Dictionary = d.supply
	if not s.get("cursor") is Array or s.cursor.size() != 3 or not s.get("marches") is Array or not s.get("ticket") is int or s.ticket < 0:
		return false
	if not s.get("waiting") is Array or s.waiting.size() != 3:
		return false
	for i in s.cursor + s.waiting:
		if not i is int or i < -1 or i >= d.city.barracks.size():
			return false
	if not d.orders is Array or not d.tick is int or not d.reserved is int:
		return false
	for field in ["free_batches","paid_batches","production_mana","teleport_mana"]:
		if not d.report.get(field) is int or d.report[field] < 0:
			return false
	var reserved := 0
	var seen := {}
	var continuous: bool = d.city.get("field",{}).has("wall_x")
	var due: int = d.tick
	for order in d.orders:
		if not order is Dictionary or not order.has_all(["status","slot","card_id","count"]) or not order.count is int:
			return false
	for march_row in s.marches:
		if not march_row is Dictionary or march_row.has("status"):
			return false
	for row in s.marches + d.orders:
		if not row is Dictionary or not row.get("slot") is int or row.slot < 0 or row.slot >= d.city.barracks.size() \
				or row.get("card_id") not in d.city.cards or row.get("lane") not in [0,1] or not row.get("count") is int or row.count < 1:
			return false
		var b: Dictionary = d.city.barracks[row.slot]
		if row.get("instance_id") != b.instance_id:
			return false
		if row.has("status"):
			if not row.get("seq") is int or seen.has(row.seq) or row.status not in ["pending","landed","cancelled"] \
					or row.get("cost") != row.count*C.TELEPORT_PER_UNIT or not row.get("due_tick") is int or not row.get("x") is float:
				return false
			seen[row.seq] = true
			if row.status == "pending":
				reserved += row.cost
				if locked(d,row.slot,row.card_id) > b.stock.get(row.card_id,0):
					return false
		else:
			if continuous:
				# 同一拍可能有堵在营口的旧批与其他营刚生产的新批，按营保序。
				if not row.get("next_tick") is int or row.next_tick<maxi(0,d.tick-1) or row.next_tick>d.tick:
					return false
				continue
			if not row.get("next_tick") is int or row.next_tick < due or row.next_tick > d.tick+C.COURTYARD_TICKS:
				return false
			due = row.next_tick
	return reserved == d.reserved and reserved <= d.city.mana
