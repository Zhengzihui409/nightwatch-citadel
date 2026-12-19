extends RefCounted
const Field = preload("res://army/data/field_map.gd")
## Campaign 管阶段与随机流。这里只在进入整备时抽取，预览和读档都不抽签。
const Waves = preload("res://army/data/waves.gd")
const R = preload("res://army/data/relics.gd")
const C = preload("res://army/data/config.gd")
const Units = preload("res://army/data/units.gd")
const Buildings = preload("res://army/data/buildings.gd")
const City = preload("res://army/sim/army_city.gd")
const Forge = preload("res://army/sim/army_forge.gd")


static func empty_choice() -> Dictionary:
	return {"kind":"", "resolved":true}


static func initial(enabled: bool) -> Dictionary:
	return {"enabled":enabled, "relics":[], "seen_events":[], "choice":empty_choice(),
		"prep_used":{}, "battle_used":{}, "previous_vacant":false, "pending":{},
		"opening":{}, "gate_damaged":false}


# 运行时 City 的报价与 Campaign/Battle 共享同一份次数。Variant 回读后重新绑定。
static func bind(state: Dictionary, r: Dictionary) -> void:
	state.roguelike = r
	if r.enabled:
		state.city.roguelike = r
	else:
		state.city.erase("roguelike")


static func valid(state: Dictionary) -> bool:
	var r = state.roguelike
	if not r is Dictionary:
		return false
	var model := initial(false)
	for key in model:
		if typeof(r.get(key)) != typeof(model[key]):
			return false
	var modern: bool = state.wave.get("rules_version", 0) >= 10
	if not r.enabled:
		return state.wave.get("enemy_option") != "elite" and r == model and not state.city.has("roguelike")
	if r != state.city.get("roguelike") or r.relics.size() > R.LIMIT:
		return false
	for id in r.relics:
		if not R.DEFS.has(id) or r.relics.count(id) != 1:
			return false
	for id in r.seen_events:
		if not R.EVENTS.has(id) or r.seen_events.count(id) != 1:
			return false
	for id in r.prep_used:
		if id not in r.relics or not R.DEFS[id].has("discount") or not r.prep_used[id] is int \
				or r.prep_used[id] < 1 or r.prep_used[id] > R.DEFS[id].discount:
			return false
	var wave: int = state.wave.wave_index
	if state.city.phase in ["battle","end"] and state.has("units") and not r.opening.get("vacant") is bool:
		return false
	if state.has("units") and r.gate_damaged != (state.report.first_gate_hit_tick >= 0):
		return false
	var choice: Dictionary = r.choice
	if modern and wave - 1 in R.ENEMY_CHOICE_WAVES_V10 and state.city.phase in ["prep","battle"] \
			and choice.get("kind") != "enemy_choice":
		return false
	if choice == empty_choice():
		return r.pending.is_empty()
	if not choice.get("resolved") is bool or choice.get("wave_index") != wave or not choice.get("options") is Array:
		return false
	if choice.get("kind") == "enemy_choice":
		if not modern or wave - 1 not in R.ENEMY_CHOICE_WAVES_V10 or not r.pending.is_empty():
			return false
		if state.has("run_seed") and choice.options != Waves.enemy_options(state.current_node, state.run_seed, state.difficulty, state.rules_version):
			return false
		var selected = state.wave.get("enemy_option")
		if selected not in ["standard","elite"]:
			return false
		if not choice.resolved:
			return state.city.phase == "prep" and selected == "standard" and not choice.has("result")
		var result = choice.get("result")
		return result is Dictionary and result.get("option_id") == selected and result.get("ok") == true \
			and result.get("skipped") is bool and (not result.skipped or selected == "standard")
	if choice.get("kind") == "relic":
		for id in choice.options:
			if not R.DEFS.has(id) or choice.options.count(id) != 1:
				return false
		return r.pending.is_empty() and choice.options.size() in [1,2,3] and wave - 1 in (R.RELIC_WAVES_V10 if modern else R.RELIC_WAVES)
	var event = choice.get("event_id")
	if choice.get("kind") != "event" or event not in r.seen_events or choice.options != R.EVENTS[event].options \
			or wave - 1 not in (R.EVENT_WAVES_V10 if modern else R.EVENT_WAVES):
		return false
	var spec: Dictionary = R.EVENTS[event]
	if spec.has("organ"):
		return modern and choice.get("organ") == spec.organ and r.pending.is_empty()
	if not r.pending.is_empty():
		if not choice.resolved or r.pending.get("event_id") != event or r.pending.get("due_wave") != wave:
			return false
		match event:
			"gatekeeper_bet":
				if r.pending.get("stake") != spec.stake or r.pending.get("return_gold") != spec.return_gold:
					return false
			"mine_iou":
				if r.pending.get("advance") != spec.advance or r.pending.get("debt") != spec.debt:
					return false
			"fog_lantern":
				if r.pending.get("lane") not in [0,1]:
					return false
			_: return false
	match event:
		"gatekeeper_bet":
			return choice.get("stake") == spec.stake and choice.get("return_gold") == spec.return_gold
		"mine_iou":
			return choice.get("advance") == spec.advance and choice.get("debt") == spec.debt and choice.get("projects") is Array
		"blind_bonesmith":
			if not choice.get("hidden") is Dictionary or not choice.get("targets") is Dictionary or choice.get("mana_cost") != spec.mana:
				return false
			if choice.hidden.size() != choice.targets.size() or choice.targets.is_empty():
				return false
			var pool := _ordinary_pool(state.city)
			for id in choice.targets:
				var part = choice.targets[id]
				if not part is Dictionary or part.get("organ") not in pool:
					return false
				var others := pool.duplicate()
				others.erase(part.organ)
				if part.get("candidates") != others or choice.hidden.get(id) not in others:
					return false
	return true


static func public_choice(choice: Dictionary) -> Dictionary:
	var result := choice.duplicate(true)
	result.erase("hidden")
	return result


static func redact(view: Dictionary) -> void:
	view.roguelike.choice.erase("hidden")
	if view.city.has("roguelike"):
		view.city.roguelike.choice.erase("hidden")


static func _reject(reason: String) -> Dictionary:
	return {"ok":false, "reason":reason}


static func _lineup(city: Dictionary) -> Array:
	var result := []
	for b in city.barracks:
		if b.card_id != "":
			result.append({"instance_id":b.instance_id, "card_id":b.card_id, "lane":int(b.pos.y>Field.GATE.y) if city.has("field") else b.lane})
	return result


static func drum_advance(period: int, limit: int) -> int:
	var drum: Dictionary = R.DEFS.empty_coffin_drum
	if period >= limit:
		return 0
	return clampi(period - drum.earliest, 0, drum.advance)


static func preview_opening(city: Dictionary, wave: Dictionary) -> Dictionary:
	var lineup := _lineup(city)
	var result := {"lineup":lineup, "drum_id":"", "advance_ticks":0, "reason":"",
		"vacant":"" in city.plots}
	var event: Dictionary = city.get("roguelike", {}).get("pending", {})
	if event.get("event_id") == "fog_lantern" and event.due_wave == wave.wave_index:
		var fog: Dictionary = R.EVENTS.fog_lantern
		for b in lineup:
			b.speed = fog.light if b.lane == event.lane else fog.dark
	if not R.has_relic(city, "empty_coffin_drum"):
		return result
	if lineup.size() != 1:
		result.reason = "需只编一营"
		return result
	var slot: Dictionary = lineup[0]
	var card: Dictionary = city.cards[slot.card_id]
	if card.grafts.is_empty():
		result.reason = "需有移植器官"
		return result
	var resolved := City.resolve_card(city, card, city.buildings[slot.instance_id].interval_pct)
	result.advance_ticks = drum_advance(resolved.interval_ticks, wave.time_limit_ticks)
	if result.advance_ticks > 0:
		result.drum_id = slot.instance_id
	else:
		result.reason = "第二批无法提前"
	return result


static func _can_drum(city: Dictionary, limit: int) -> bool:
	# 整备允许腾空其他营，库存中的成品也能编入任一营。
	for id in city.cards:
		var card: Dictionary = city.cards[id]
		var products := []
		if not card.grafts.is_empty():
			products.append(card)
		else:
			for mat in city.cards.keys() + city.materials.keys():
				var fusion := Forge.preview_fusion(city, id, mat)
				if fusion.ok:
					products.append(fusion.product)
		for product in products:
			for b in city.barracks:
				var ticks: int = City.resolve_card(city, product, city.buildings[b.instance_id].interval_pct).interval_ticks
				if drum_advance(ticks, limit) > 0:
					return true
	return false


static func can_offer(d: Dictionary, id: String) -> bool:
	var r: Dictionary = d.roguelike
	var s: Dictionary = d.city
	if not r.enabled or id in r.relics or r.relics.size() >= R.LIMIT:
		return false
	if d.rules_version >= 10 and r.choice.kind == "relic" and not r.choice.resolved and id in r.choice.options:
		return true # 已锁定的候选允许提前佩戴，实际效果仍检查触发条件。
	var more_prep: bool = d.wave_index < d.chapter_map.get("total_waves", 5)
	match id:
		"empty_coffin_drum":
			return _can_drum(s, d.wave.time_limit_ticks)
		"stitch_needle":
			for card in s.cards.values():
				if not card.grafts.is_empty():
					return true
		"soul_bell":
			return s.has("field") or C.LANE_Y.size() == 2 and C.BRIDGE_LEFT <= C.BRIDGE_RIGHT
		"lantern_path":
			if d.rules_version==C.COMMAND_RULES:
				return true
			for b in s.barracks:
				if b.card_id != "" and not City.resolve_card(s, s.cards[b.card_id]).over_mana_cap:
					return true
		"blank_deed":
			if r.previous_vacant or (more_prep and "" in s.plots):
				for b in s.buildings.values():
					if b.plot_index >= 0 and b.kind in Buildings.FREE and City.preview_upgrade(s, b.instance_id).get("cost", 0) > 1:
						return true
		"vigil_candle":
			for item in s.morgue:
				if (item.get("stored_wave", item.wave_index) < d.wave_index - 1 or more_prep) and C.REVIVE > C.EXTRACT + 1:
					return true
	return false


static func _draw(pool: Array, rng: RandomNumberGenerator) -> Variant:
	return pool.pop_at(rng.randi_range(0, pool.size() - 1))


static func _offer_relics(d: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var options := []
	var rest := []
	for category in R.CATEGORIES:
		var pool := []
		for id in R.DEFS:
			if R.DEFS[id].category == category and can_offer(d, id):
				pool.append(id)
		if not pool.is_empty():
			options.append(_draw(pool, rng))
			rest.append_array(pool)
	while options.size() < 3 and not rest.is_empty():
		options.append(_draw(rest, rng))
	# 长章可为后续整备预留遗物。先放能马上生效的，再从未持有项补齐三件。
	if d.rules_version >= 10 and options.size() < 3:
		for id in R.DEFS:
			if id not in options and id not in d.roguelike.relics:
				rest.append(id)
		while options.size() < 3 and not rest.is_empty():
			options.append(_draw(rest, rng))
	if options.is_empty():
		return empty_choice()
	return {"kind":"relic", "resolved":false, "wave_index":d.wave_index, "options":options}


static func _projects(s: Dictionary, advance: int) -> Array:
	var projects := []
	for plot in s.plots.size():
		for kind in Buildings.FREE + s.blueprints:
			var cost: int = City.preview_build(s, plot, kind).get("cost", 0)
			if s.gold < cost and cost <= s.gold + advance:
				projects.append({"action":"build", "plot":plot, "kind":kind, "cost":cost})
	for id in s.buildings:
		var cost: int = City.preview_upgrade(s, id).get("cost", 0)
		if s.gold < cost and cost <= s.gold + advance:
			projects.append({"action":"upgrade", "instance_id":id, "kind":s.buildings[id].kind, "cost":cost})
	return projects


static func _ordinary_pool(city: Dictionary) -> Array:
	var pool := []
	for kind in Units.FOG_COMMON:
		for organ in Units.REMAINS[kind][1]:
			if organ in city.unlocked_pool.organs and organ not in pool:
				pool.append(organ)
	return pool


static func _event_offer(d: Dictionary, id: String) -> Dictionary:
	var s: Dictionary = d.city
	var spec: Dictionary = R.EVENTS[id]
	var offer := {"kind":"event", "event_id":id, "resolved":false, "wave_index":d.wave_index,
		"options":spec.options.duplicate()}
	if spec.has("organ"):
		offer.organ = spec.organ
	match id:
		"fog_lantern":
			var lanes := []
			for b in _lineup(s):
				lanes.append(b.lane)
			if 0 not in lanes or 1 not in lanes:
				return {}
		"blind_bonesmith":
			if s.mana < spec.mana:
				return {}
			offer.mana_cost = spec.mana
			offer.targets = {}
			var pool := _ordinary_pool(s)
			for key in s.materials:
				var organ: String = s.materials[key].organ
				if organ in pool and pool.size() >= 3:
					var others := pool.duplicate()
					others.erase(organ)
					offer.targets[key] = {"organ":organ, "candidates":others}
			if offer.targets.is_empty():
				return {}
		"gatekeeper_bet":
			if d.wave.wave_type != "normal" or s.gold < spec.stake:
				return {}
			offer.stake = spec.stake
			offer.return_gold = spec.return_gold
		"mine_iou":
			offer.advance = spec.advance
			offer.debt = spec.debt
			offer.fixed_after = s.buildings.hall.income - spec.debt
			offer.projects = _projects(s, spec.advance)
			if offer.fixed_after < 0 or offer.projects.is_empty():
				return {}
	return offer


static func _offer_event(d: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var pool := []
	for id in R.EVENTS:
		if id not in d.roguelike.seen_events and not R.EVENTS[id].has("organ"):
			var offer := _event_offer(d, id)
			if not offer.is_empty():
				pool.append(offer)
	if pool.is_empty() and d.get("rules_version", 0) >= 10:
		for id in R.EVENTS:
			if id not in d.roguelike.seen_events and R.EVENTS[id].has("organ"):
				pool.append(_event_offer(d, id))
	if pool.is_empty():
		return empty_choice()
	var choice: Dictionary = _draw(pool, rng)
	if choice.event_id == "blind_bonesmith":
		choice.hidden = {}
		var roll := RandomNumberGenerator.new()
		for key in choice.targets:
			roll.seed = hash([rng.seed, choice.event_id, key])
			choice.hidden[key] = _draw(choice.targets[key].candidates.duplicate(), roll)
	d.roguelike.seen_events.append(choice.event_id)
	return choice


static func prepare(d: Dictionary, relic_rng: RandomNumberGenerator, event_rng: RandomNumberGenerator) -> void:
	var r: Dictionary = d.roguelike
	if not r.enabled:
		return
	r.prep_used.clear()
	r.choice = empty_choice()
	var won: int = d.wave_index - 1
	var modern: bool = d.rules_version >= 10
	if modern and won in R.ENEMY_CHOICE_WAVES_V10:
		r.choice = {"kind":"enemy_choice", "resolved":false, "wave_index":d.wave_index,
			"options":Waves.enemy_options(d.current_node, d.run_seed, d.difficulty, d.rules_version)}
	elif won in (R.RELIC_WAVES_V10 if modern else R.RELIC_WAVES):
		r.choice = _offer_relics(d, relic_rng)
	elif won in (R.EVENT_WAVES_V10 if modern else R.EVENT_WAVES) and (d.mode == "chapter" or won == 2):
		r.choice = _offer_event(d, event_rng)


static func choose_enemy(d: Dictionary, option_id: String) -> Dictionary:
	var choice: Dictionary = d.roguelike.choice
	if d.phase != "PREP" or choice.kind != "enemy_choice" or choice.resolved or choice.wave_index != d.wave_index:
		return _reject("当前不能选敌")
	if option_id not in ["","standard","elite"]:
		return _reject("敌情无效")
	var dossier: Dictionary = choice.options[int(option_id == "elite")]
	d.wave = dossier.wave.duplicate(true)
	choice.resolved = true
	choice.result = {"ok":true, "reason":"", "option_id":dossier.option_id, "skipped":option_id == ""}
	return choice.result.duplicate()


static func choose_relic(d: Dictionary, id: String) -> Dictionary:
	var choice: Dictionary = d.roguelike.choice
	if d.phase != "PREP" or choice.kind != "relic" or choice.resolved or choice.wave_index != d.wave_index:
		return _reject("当前不能选择遗物")
	if id != "":
		if id not in choice.options or not can_offer(d, id):
			return _reject("遗物不可用")
		d.roguelike.relics.append(id)
	choice.resolved = true
	choice.result = {"ok":true, "reason":"", "relic_id":id}
	return choice.result.duplicate()


static func preview_event(d: Dictionary, option: String, target: String) -> Dictionary:
	var choice: Dictionary = d.roguelike.choice
	if d.phase != "PREP" or choice.kind != "event" or choice.resolved or choice.wave_index != d.wave_index:
		return _reject("当前没有事件")
	if option not in choice.options or (target != "" and option != "trade"):
		return _reject("选项无效")
	var s: Dictionary = d.city
	var p := {"ok":true, "reason":"", "event_id":choice.event_id, "option_id":option, "target_id":target,
		"gold_delta":0, "mana_cost":0, "gold_after":s.gold, "mana_after":s.mana}
	if option == "skip":
		return p
	var current := _event_offer(d, choice.event_id)
	if current.is_empty():
		return _reject("条件已变化")
	if option == "take":
		p.organ = choice.organ
	match choice.event_id:
		"fog_lantern":
			p.lane = 0 if option == "upper" else 1
			p.lineup = _lineup(s)
		"blind_bonesmith":
			if not choice.targets.has(target) or choice.targets[target] != current.targets.get(target):
				return _reject("材料不可用")
			p.mana_cost = choice.mana_cost
			p.candidates = choice.targets[target].candidates.duplicate()
		"gatekeeper_bet":
			p.gold_delta = -choice.stake
			p.return_gold = choice.return_gold
		"mine_iou":
			p.gold_delta = choice.advance
			p.debt = choice.debt
			p.fixed_after = s.buildings.hall.income - p.debt
			p.projects = []
			for project in choice.projects:
				if project in current.projects:
					p.projects.append(project.duplicate())
			if p.projects.is_empty():
				return _reject("原城建报价已失效")
	p.gold_after += p.gold_delta
	p.mana_after -= p.mana_cost
	return p


static func resolve_event(d: Dictionary, option: String, target: String) -> Dictionary:
	var p := preview_event(d, option, target)
	if not p.ok:
		return p
	var r: Dictionary = d.roguelike
	var s: Dictionary = d.city
	if option != "skip":
		s.mana = p.mana_after
		s.gold = p.gold_after
		if option in ["take","trade"]:
			if option == "trade":
				s.materials.erase(target)
				p.organ = r.choice.hidden[target]
			p.material_id = "m%d" % s.next_id
			s.next_id += 1
			s.materials[p.material_id] = {"organ":p.organ, "source":p.event_id + ":" + target}
		else:
			r.pending = {"event_id":p.event_id, "due_wave":d.wave_index}
			match p.event_id:
				"fog_lantern": r.pending.lane = p.lane
				"gatekeeper_bet":
					r.pending.stake = -p.gold_delta
					r.pending.return_gold = p.return_gold
				"mine_iou":
					r.pending.advance = p.gold_delta
					r.pending.debt = p.debt
	r.choice.resolved = true
	r.choice.result = p.duplicate(true)
	return p


static func begin_battle(state: Dictionary) -> void:
	var r: Dictionary = state.roguelike
	if not r.enabled:
		return
	# 直接出战视为放弃。不能在下一次整备补选。
	if not r.choice.resolved:
		r.choice.resolved = true
		r.choice.result = {"skipped":true}
		if r.choice.kind == "enemy_choice":
			r.choice.result.merge({"option_id":"standard", "ok":true, "reason":""})
	r.opening = preview_opening(state.city, state.wave)
	r.gate_damaged = false
	r.battle_used.clear()


static func settle(d: Dictionary, report: Dictionary, won: bool, income: int) -> int:
	var r: Dictionary = d.roguelike
	if not r.enabled:
		return income
	var effect: Dictionary = r.pending
	var loan := 0
	var payout := 0
	if won and effect.get("due_wave") == d.wave_index:
		if effect.event_id == "mine_iou":
			loan = mini(effect.debt, d.city.buildings.hall.income)
		elif effect.event_id == "gatekeeper_bet" and not r.gate_damaged:
			payout = effect.return_gold
	report.roguelike = {"choice":r.choice.get("result", {}).duplicate(true), "effect":effect.duplicate(),
		"gate_damaged":r.gate_damaged, "prep_used":r.prep_used.duplicate(),
		"battle_used":r.battle_used.duplicate(true), "income_before":income,
		"mine_iou":-loan, "gatekeeper_bet":payout, "income_after":income - loan + payout}
	r.previous_vacant = r.opening.vacant
	r.pending = {}
	r.choice = empty_choice()
	return report.roguelike.income_after
