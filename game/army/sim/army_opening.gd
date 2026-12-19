extends RefCounted
## 正式远征的材料与开战加成 roguelike.opening 分开。保留独立实例名，不占用下一张卡的编号。
const Forge = preload("res://army/sim/army_forge.gd")
const C = preload("res://army/data/config.gd")
const Organs = preload("res://army/data/organs.gd")
const Starters = preload("res://army/data/starters.gd")
const Units = preload("res://army/data/units.gd")
const MATERIAL := "opening_organ"
# 固定规则 15 的池与顺序，后续新增内容不改变同种子重试。
const POOL := Organs.CLASSIC + ["soul_siphon", "frost_touch", "volatile_core"]


static func options(d: Dictionary) -> Array:
	var pool := []
	for organ in POOL:
		if organ not in d.city.unlocked_pool.organs or organ not in Organs.DEFS or organ in pool:
			continue
		for kind in Starters.DEF[d.starter_id].units:
			if Units.DEFS[kind].native != organ:
				pool.append(organ)
				break
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["opening_organ_v15", d.run_seed, d.starter_id, d.lord_id, d.difficulty])
	var result := []
	while result.size() < 3 and pool:
		result.append(pool.pop_at(rng.randi_range(0, pool.size()-1)))
	return result


static func part(organ: String) -> Dictionary:
	return {"organ":organ, "source":MATERIAL}


static func previews(city: Dictionary, organ: String) -> Dictionary:
	# 只在预览副本中放入材料，宿主、成品和能力均由普通工坊计算。
	var trial := city.duplicate(true)
	trial.materials[MATERIAL] = part(organ)
	var hosts := {}
	for id in trial.cards:
		var p := Forge.preview_fusion(trial, id, MATERIAL)
		if p.ok:
			hosts[id] = p.after
	return hosts


static func valid(d: Dictionary) -> bool:
	if d.rules_version not in [C.OPENING_RULES] + C.WALL_VERSIONS:
		return not d.has("opening_offer")
	var offer = d.get("opening_offer")
	if not offer is Dictionary or not offer.get("options") is Array or offer.options.size() != 3 \
			or not offer.get("picked") is String or not Starters.DEF.has(d.starter_id) \
			or not d.city.get("materials") is Dictionary or not d.city.get("unlocked_pool") is Dictionary \
			or not d.city.unlocked_pool.get("organs") is Array or offer.options != options(d):
		return false
	if offer.picked == "":
		if d.phase != "PREP" or d.wave_index != 1 or not d.city.materials.is_empty():
			return false
		var kinds := []
		for card in d.city.cards.values():
			if card.grafts:
				return false
			kinds.append(card.kind)
		return kinds == Starters.DEF[d.starter_id].units
	# 已消耗或交换的材料不补发。
	if offer.picked not in offer.options:
		return false
	var copies := 0
	for id in d.city.materials:
		var item = d.city.materials[id]
		if not item is Dictionary:
			return false
		if id == MATERIAL or item.get("source") == MATERIAL:
			if item != part(offer.picked):
				return false
			copies += 1
	for card in d.city.cards.values():
		for organ in card.grafts:
			if card.grafts[organ] == MATERIAL:
				if organ != offer.picked:
					return false
				copies += 1
	if copies == 0:
		# 事件交换或确认舍弃重复移植后，原件可以不再存在。
		return d.wave_index > 1 or d.meta_log.created.any(func(card): return offer.picked in card.organs)
	return copies == 1
