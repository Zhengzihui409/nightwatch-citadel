extends RefCounted
const Ink = preload("res://army/view/army_ink.gd")
## Foot-relative silhouettes shared between battle and cards. Stage bosses are
## baked facing left. Older rows still use the original right-facing artwork.
const WEB := preload("res://art/web.svg")
const HALO := preload("res://art/halo.svg")
const SHADOW := preload("res://art/shadow.svg")
const ICE := Color("a7ecff")
const INK := Color("080c18")
const BONE := Color("f0efda")
const SOUL := Color("39ffae")
const RED := Color("ff3d35")
const Units = preload("res://army/data/units.gd")
const Profile = preload("res://army/sim/army_profile.gd")
const ROWS := ["skeleton","bone_thrall","spider","wolf","bat","iron_guard","archer","brute",
	"bone_guard","enemy_archer","armored","enemy_wolf","enemy_spider","enemy_brute","boss_monarch",
	"necromancer","wraith","enemy_mage","enemy_wraith"] + Units.STAGE_BOSSES
const SPLIT := 15
const CELL := Vector2(192,144)
const PIVOT := Vector2(90,128)
const RES := 1.5
const ArmyTheme = preload("res://army/view/army_theme.gd")
const ArmyWcRig = preload("res://army/view/army_wc_rig.gd")
const TILE := 192
const PARTS := ["bat_wing","thorn_shell","bone_marrow","iron_plate","web_silk",
	"venom_sac","giant_heart","wolf_fang","leech_fang","keen_eye","soul_siphon","frost_touch","volatile_core"]
# First option is the fixed appearance, including on pre-variant saves.
const FUSION_VARIANTS := {
	"skeleton": {
		"web_silk": [{"id":"back","label":"身后丝囊"}, {"id":"wrist","label":"挥手放丝"}],
		"bat_wing": [{"id":"back","label":"身后蝠翼"}, {"id":"arm_membrane","label":"双手连翼"}],
		"keen_eye": [{"id":"brow","label":"额骨鹰瞳"}, {"id":"palm","label":"手心骨眼"}],
	},
}
const RELICS := ["empty_coffin_drum","stitch_needle","soul_bell","lantern_path","blank_deed","vigil_candle"]
const LORDS := ["warden","stitcher","harbinger"]
const ALIAS := {"enemy_bone":"bone_guard","enemy_armor":"armored"}
# Unzoomed foot-to-crown pixels at a 720 high viewport.
const HEIGHT := {"skeleton":88,"bone_thrall":49,"bone_guard":81,"wolf":53,"enemy_wolf":53,
	"archer":89,"enemy_archer":89,"armored":102,"iron_guard":104,"spider":54,"enemy_spider":55,
	"bat":56,"brute":106,"enemy_brute":106,"boss_monarch":166,
	"necromancer":94,"wraith":84,"enemy_mage":92,"enemy_wraith":86,
	"boss_alpha_wolf":132,"boss_broodmother":124,"boss_iron_colossus":158,"boss_crypt_lich":154}
const BOUNDS := {
	"skeleton":Rect2(-40,-103,91,108), "bone_thrall":Rect2(-30,-103,69,108),
	"bone_guard":Rect2(-30,-103,89,108), "archer":Rect2(-42,-110,108,116),
	"armored":Rect2(-49,-119,109,125), "wolf":Rect2(-73,-65,146,72),
	"spider":Rect2(-69,-66,138,71), "enemy_spider":Rect2(-70,-79,140,84),
	"bat":Rect2(-86,-101,172,87),"brute":Rect2(-67,-106,143,112),
	"enemy_brute":Rect2(-67,-113,155,119),"boss_monarch":Rect2(-79,-126,173,132),
	"necromancer":Rect2(-40,-121,124,125),"enemy_mage":Rect2(-55,-124,122,128),
	"wraith":Rect2(-66,-105,139,106),"enemy_wraith":Rect2(-74,-111,148,112),
	"boss_alpha_wolf":Rect2(-83,-119,173,125),"boss_broodmother":Rect2(-94,-115,188,122),
	"boss_iron_colossus":Rect2(-93,-125,186,132),"boss_crypt_lich":Rect2(-66,-134,126,132)}
# Static allies use coordinates measured on their body cuts, relative to
# the sole and in body heights. The brute wrist has a separate moving cut.
# Hip, ribs, scapula, brow, jaw, wrist.
const BODY_SOCKETS := {
	"brute":[Vector2(-.10,-.43),Vector2(-.01,-.66),Vector2(-.15,-.79),
		Vector2(.23,-.71),Vector2(.26,-.61),Vector2(-.24,-.23)],
	"bat":[Vector2(-.085,-.20),Vector2(.01,-.28),Vector2(-.06,-.37),
		Vector2(.18,-.43),Vector2(.25,-.31),Vector2(-.15,-.085)],
	"necromancer":[Vector2(-.11,-.35),Vector2(.025,-.48),Vector2(-.13,-.53),
		Vector2(.12,-.66),Vector2(.145,-.573),Vector2(-.067,-.31)],
	"wraith":[Vector2(-.115,-.40),Vector2(.055,-.51),Vector2(-.06,-.58),
		Vector2(.215,-.70),Vector2(.247,-.62),Vector2(.22,-.46)],
}
# Per-host lengths in body heights, fitted to the shoulder, jaw and distal
# limb on each painting. Columns: crest, muzzle, hooks, ice, core, spinneret.
const GRAFT_FIT := {
	"skeleton": [0., .153, .128, .202, .145, .292],
	"spider": [.33, .26, .22, .236, .249, 0.],
	"archer": [.21, .142, .124, .181, .138, .271],
	"wolf": [.38, 0., .207, .275, .216, .372],
	"bat": [.235, .177, .151, .173, .143, .245],
	"iron_guard": [.273, .177, .148, .239, .191, .342],
	"brute": [.284, .192, .165, .254, .222, .35],
	"necromancer": [.193, .106, .098, .144, .137, .258],
	"wraith": [.189, .121, .107, 0., .142, .241],
}
# Foreground sleeve / hand contours on the two unsplit caster paintings,
# in pixels relative to each tight cell. Reuse the original paint when a
# chest transplant reaches underneath the sleeve.
const SLEEVE := {
	"necromancer":[Vector2(134,314),Vector2(146,296),Vector2(181,271),Vector2(205,300),
		Vector2(218,324),Vector2(205,354),Vector2(170,363),Vector2(143,348)],
	"wraith":[Vector2(179,346),Vector2(213,293),Vector2(220,275),Vector2(257,252),
		Vector2(273,233),Vector2(308,230),Vector2(325,239),Vector2(358,231),Vector2(375,256),
		Vector2(356,292),Vector2(326,300),Vector2(317,264),Vector2(280,281),Vector2(273,277),
		Vector2(260,327),Vector2(228,376),Vector2(203,391)],
}
const NO_GRAFTS := []
const NO_VARIANTS := {}
# Single transplants with a near-side socket. Combined grafts still use
# the shared shell, hammock and compact positions below.
const NEAR_CUTS := {
	"iron_guard":["web_silk","venom_sac"],
	"wolf":["web_silk","giant_heart","volatile_core"],
	"wraith":["bone_marrow","web_silk","venom_sac","thorn_shell","soul_siphon"],
}
const LAYERS := {
	"bat_wing":"back", "thorn_shell":"back", "bone_marrow":"back", "web_silk":"back",
	"venom_sac":"back", "soul_siphon":"back", "iron_plate":"chest", "giant_heart":"chest",
	"volatile_core":"chest", "wolf_fang":"head", "leech_fang":"head", "keen_eye":"head",
	"frost_touch":"front",
}
const FLARES := {
	"thorn_shell":Color("dcb4ff"), "iron_plate":Color("b8e7ff"), "venom_sac":Color("83ff34"),
	"web_silk":ICE, "soul_siphon":SOUL, "leech_fang":Color("ff3955"), "frost_touch":ICE,
}
var c: CanvasItem
var inspected := -1
var hovered := -1
var paused := false
var bar_mode := "smart"
var motion := {}
var opacity := {}
var visual_variants := {}
var _variant_revision := 0


static func available_variants(kind: String, organs: Array) -> Array:
	var result := []
	for id in FUSION_VARIANTS.get(kind,{}):
		if id in organs and id != Units.DEFS[kind].native:
			result.append({"organ":id,"options":FUSION_VARIANTS[kind][id]})
	return result


static func resolved_variants(kind: String, organs: Array, chosen := {}) -> Dictionary:
	var result := {}
	for entry in available_variants(kind,organs):
		var id: String = entry.organ
		result[id] = entry.options[0].id
		for option in entry.options:
			if chosen.get(id) == option.id:
				result[id] = option.id
				break
	return result


func set_visual_variants(map: Dictionary) -> void:
	if visual_variants == map:
		return
	visual_variants = map.duplicate(true)
	_variant_revision += 1


static func _unit_variants(u: Dictionary, preferences: Dictionary) -> Dictionary:
	if preferences.is_empty() or u.enemy or not FUSION_VARIANTS.has(u.kind):
		return {}
	var chosen = preferences.get(Profile.creation_key(u.kind,u.organs))
	return resolved_variants(u.kind,u.organs,chosen) if chosen is Dictionary else {}


static func _row(kind: String, enemy: bool) -> String:
	kind = ALIAS.get(kind,kind)
	if enemy and kind in ["wolf","archer"]:
		return "enemy_"+kind
	if kind.begins_with("enemy_") and kind not in ROWS:
		return kind.trim_prefix("enemy_")
	return kind


static func _mounts(key: String, organs: Array) -> Array:
	if organs.is_empty() or key not in Units.PLAYABLE:
		return NO_GRAFTS
	var native: String = Units.DEFS[key].native
	if organs.size() == 1 and organs[0] == native:
		return NO_GRAFTS
	var result := []
	for id in PARTS:
		if id != native and id in organs:
			result.append(id)
	return result


# The sheet, source region and pivot never depend on an individual fighter.
static var _parts := [{},{},{},{}]


static func _region(kind: String, enemy: bool, enraged: bool) -> Dictionary:
	if kind in ["enemy_wolf","enemy_archer"]:
		enemy = true
		kind = kind.trim_prefix("enemy_")
	var cache: Dictionary = _parts[int(enemy)+2*int(enraged)]
	if not cache.has(kind):
		cache[kind] = ArmyTheme.unit_region(kind,enemy,enraged)
	return cache[kind]


# Envelope for the neutral pose, including bow tips, floating tails and
# wing roots. The drawing itself shares the battlefield's layered path.
static func _frame(kind: String, mounts: Array, part: Dictionary, variants := NO_VARIANTS) -> Rect2:
	var frame := Rect2(-part.foot/part.region.size.y,part.region.size/part.region.size.y)
	match kind:
		"skeleton": frame = Rect2(-.27,-1.02,.58,1.06)
		"archer": frame = Rect2(-.29,-1.02,.83,1.06)
		"iron_guard": frame = Rect2(-.48,-1.07,.94,1.15)
		"wolf": frame = Rect2(-1.03,-1.,2.,1.12)
		"spider": frame = Rect2(-.74,-1.03,1.5,1.16)
		"bat": frame = Rect2(-.79,-1.22,1.58,1.12)
		"brute": frame = Rect2(-.46,-1.02,.91,1.08)
		# Leave room for the staff light and the three trailing wisps.
		"necromancer": frame = Rect2(-.46,-1.04,1.05,1.02)
		"wraith": frame = Rect2(-.62,-1.14,1.14,1.04)
	if "bat_wing" in mounts and variants.get("bat_wing") == "arm_membrane":
		# Leave the leading wrist room for a silk nozzle or a palm eye.
		frame = frame.merge(Rect2(-.43,-1.02,.93,1.07))
	elif "bat_wing" in mounts:
		var large := kind in ["wolf","spider"]
		var top := -1.47 if large else (-1.34 if kind == "brute" else -1.20)
		frame = frame.merge(Rect2(-1.12 if large else -.80,top,1.25,1.15))
	if not mounts.is_empty():
		if kind in ["wolf","spider"]:
			frame = frame.merge(Rect2(-.94,-1.15,1.91,1.27))
		elif kind == "iron_guard" or kind == "brute":
			frame = frame.merge(Rect2(-.56,-1.12,1.,1.21))
		elif kind in ["skeleton","archer"]:
			frame = frame.merge(Rect2(-.39,-1.02,.75,1.07))
	return frame


static func draw_portrait(canvas: CanvasItem, kind: String, organs: Array, rect: Rect2,
		enemy := false, enraged := false, variants := {}) -> void:
	var part := _region(kind,enemy,enraged)
	if part.is_empty() or not rect.has_area():
		return
	if enemy or kind not in Units.PLAYABLE:
		ArmyTheme._paint(canvas,part.texture,part.region,rect,Color.WHITE)
		return
	var mounts := _mounts(kind,organs)
	var selected := resolved_variants(kind,organs,variants)
	var frame := _frame(kind,mounts,part,selected)
	var h := minf(rect.size.x/frame.size.x,rect.size.y/frame.size.y)*.96
	var pose := {"pos":rect.get_center()-frame.get_center()*h,"height":h,"organs":organs,
		"time":.0,"move_weight":.0,"walk_phase":.0,"attack_hit":.0,"hurt":.0,
		"attack_wind":.0,"enemy":false,"mounts":mounts,"variants":selected}
	_body_wc(canvas,kind,pose,part)


static func draw_organ_icon(canvas: CanvasItem, organ_id: String, rect: Rect2, silhouette := false) -> void:
	ArmyTheme.draw_organ_wc(canvas,organ_id,rect,silhouette)


static func draw_relic_icon(canvas: CanvasItem, relic_id: String, rect: Rect2) -> void:
	ArmyTheme.draw_relic_wc(canvas,relic_id,rect)


static func draw_lord_crest(canvas: CanvasItem, lord_id: String, rect: Rect2) -> void:
	ArmyTheme.draw_lord_art(canvas,lord_id,rect)
	var r := minf(rect.size.x,rect.size.y)*0.095
	for side: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var corner := rect.get_center()+side*rect.size*0.5
		var center := corner-side*r
		var last := center+Vector2(r*side.x,0)
		for i in range(1,8):
			var next := center+Vector2.from_angle(PI*0.5*i/7)*side*r
			Ink.fill(canvas,[corner,last,next],ArmyTheme.INK)
			last = next


static func draw_live_preview(canvas: CanvasItem, kind: String, organs: Array, rect: Rect2,
		time: float, attack_pulse := 0.0, highlight_organs := NO_GRAFTS, highlight_strength := 0.0,
		variants := {}) -> void:
	var part := _region(kind,false,false)
	if part.is_empty() or not rect.has_area():
		return
	var mounts := _mounts(kind,organs)
	var selected := resolved_variants(kind,organs,variants)
	var frame := _frame(kind,mounts,part,selected)
	var h := minf(rect.size.y/(frame.size.y+.18),rect.size.x/maxf(1.25,frame.size.x+.38))
	var p := rect.get_center()-frame.get_center()*h
	var move := .52+.46*sin(time*1.45)
	var args := {"pos":p,"height":h,"organs":organs,"time":time,"move_weight":move,
		"walk_phase":ArmyWcRig.walk_phase(kind,time*h*.82,h,organs) if ArmyWcRig.has_rig(kind) else fposmod(time,1),
		"attack_hit":attack_pulse,"hurt":0.0,"attack_wind":0.0,"enemy":false,"mounts":mounts,
		"highlight_organs":highlight_organs,"highlight_strength":highlight_strength,
		"variants":selected}
	_body_wc(canvas,kind,args,part)


static func _loose_sockets(kind: String, a: Dictionary) -> void:
	var p: Array = BODY_SOCKETS[kind]
	var xf: Transform2D = a.body_xf.scaled_local(Vector2.ONE*a.height)
	var s: Dictionary = a.anchors
	s.hip = xf.translated_local(p[0])
	s.chest = xf.translated_local(p[1])
	s.back = xf.translated_local(p[2])
	s.brow = xf.translated_local(p[3])
	s.jaw = xf.translated_local(p[4])
	s.head = s.brow
	s.near_arm = xf.translated_local(p[5])


# Work in body heights on every host. Rig sockets carry the rotation and
# signed plate-pixel scale including retreat, impact, fall and recall.
static func _graft_layer(canvas: CanvasItem, layer: String, s: Dictionary, a: Dictionary) -> void:
	if layer == "back":
		a.graft_points.jaw = s.jaw.origin
		a.graft_points.chest = s.chest.origin
	elif layer == "torso":
		_attachment(canvas,"venom_sac" if a.torso == "rib_venom" else "giant_heart",s,a,a.torso)
		return
	elif layer == "pre_near_arm":
		# The cold reflected light falls behind the swinging wrist.
		if a.get("graft_organ","") == "frost_touch" and "frost_touch" in a.mounts:
			_light(canvas,s.near_arm.origin,.18*a.height,Color(ICE,.62*a.graft_pulse))
		return
	if a.mounts.size()==1 and a.host in NEAR_CUTS and a.mounts[0] in NEAR_CUTS[a.host]:
		# The hound's leading leg crosses the ribs. Draw its flank after
		# the leg and the guard's shoulder graft over the moving pauldron.
		var surface := "front" if a.host=="iron_guard" else ("head" if a.host=="wolf" else "chest")
		if layer==surface:
			_attachment(canvas,a.mounts[0],s,a,a.mounts[0])
		return
	if layer == "front":
		# The cuff goes on first. A palm eye and a nozzle lie on its outside.
		if "frost_touch" in a.mounts:
			_attachment(canvas,"frost_touch",s,a,"frost_touch")
		if "web_silk" in a.mounts and a.variants.get("web_silk") == "wrist":
			_attachment(canvas,"web_silk",s,a,"web_silk")
		if "keen_eye" in a.mounts and a.variants.get("keen_eye") == "palm":
			_attachment(canvas,"keen_eye",s,a,"keen_eye")
		return
	for id in a.mounts:
		if id == "bat_wing" and a.host == "skeleton":
			# The rig paints both wings (or both moving arm webs) and their seams.
			continue
		if (id == "giant_heart" and not a.torso.is_empty()) or (id == "venom_sac" and a.torso == "rib_venom"):
			continue
		if id == "web_silk" and (a.shell_silk or a.torso == "combo_silk_heart"):
			continue
		if (id == "web_silk" and a.variants.get(id) == "wrist") or (id == "keen_eye" and a.variants.get(id) == "palm"):
			continue
		# These grafts sit on the visible side of the wing or cloak.
		var surface: String = LAYERS[id]
		if (a.host == "bat" and id in ["bone_marrow","web_silk","thorn_shell","venom_sac"]) or (
				a.host == "necromancer" and (id in ["bone_marrow","web_silk","venom_sac"] or (id == "thorn_shell" and a.shell_silk))):
			surface = "chest"
		if surface == layer:
			var piece: String = id
			if id == "thorn_shell" and a.shell_silk:
				piece = "combo_shell_silk"
			elif id == "iron_plate" and a.host in ["spider","wolf","bat"]:
				piece = "plate_beast"
			_attachment(canvas,id,s,a,piece)
	canvas.draw_set_transform(Vector2.ZERO)


# Use the same texture for a graft and its fine stitches. A constant UV
# samples a pale opaque highlight, so a suture needs no material switch.
class GraftInk:
	const PAPER := {"graft_parts_wc":Vector2(905.5,814.5),"wings_wc":Vector2(744.5,363.5),
		"fusion_parts_wc":Vector2(1338.5,109.5)}
	static var cuts := {}
	static var reversed := {}
	var texture: Texture2D
	var uv: PackedVector2Array
	var flat: PackedVector2Array

	func _init(id: String, mirror: bool) -> void:
		var key := ArmyTheme._graft_key(id)
		texture = ArmyTheme.atlas(key)
		var size := texture.get_size()
		var r := ArmyTheme.graft_region(id)
		var p := r.position/size
		var q := r.end/size
		if mirror:
			var x := p.x
			p.x = q.x
			q.x = x
		uv = PackedVector2Array([p,Vector2(q.x,p.y),q,Vector2(p.x,q.y)])
		var white: Vector2 = PAPER[key]/size
		flat = PackedVector2Array([white,white,white,white])

	func paint(canvas: CanvasItem, r: Rect2, tint: Color) -> void:
		var p := r.position
		var q := r.end
		canvas.draw_primitive([p,Vector2(q.x,p.y),q,Vector2(p.x,q.y)],[tint],uv,texture)

	func line(canvas: CanvasItem, p: Vector2, q: Vector2, tint: Color, width: float) -> void:
		var n := (q-p).orthogonal().normalized()*(width*.5)
		canvas.draw_primitive([p+n,q+n,q-n,p-n],[tint],flat,texture)


static func _attachment(canvas: CanvasItem, id: String, s: Dictionary, a: Dictionary, piece: String) -> void:
	var kind: String = a.host
	var mounts: Array = a.mounts
	var fit: Array = GRAFT_FIT[kind]
	var shared_silk := piece in ["combo_shell_silk","combo_silk_heart"]
	var trigger: String = a.get("graft_organ","")
	var stride: float = sin(a.walk_phase*TAU)*a.move_weight
	var wave := sin(a.time*4.2+.7)
	var flash: float = a.graft_pulse if trigger == id or (shared_silk and trigger == "web_silk") else 0.
	var mark: float = a.get("highlight_strength",0.)
	if mark > 0 and id not in a.highlight_organs and not (shared_silk and "web_silk" in a.highlight_organs):
		mark = 0.
	var beast := kind in ["spider","wolf","bat"]
	var wide := kind in ["iron_guard","brute"]
	var factor := 1.39 if beast else (1.14 if wide else 1.)
	var compact := .82 if mounts.size() >= 6 else 1.
	var wrist: bool = a.variants.get("web_silk") == "wrist"
	var palm: bool = a.variants.get("keen_eye") == "palm"
	var joint: Transform2D = s.back
	var offset := Vector2.ZERO
	var pivot := Vector2(.5,.5)
	var size := Vector2.ONE
	var turn := .0
	var mirror := false
	var hue: Color = FLARES.get(id,ICE)
	var tint: Color = a.get("exit_tint",Color.WHITE)
	tint.a *= 1.-smoothstep(.55,1.,a.get("dead",0.))
	var anchor := Vector2(.5,.5)
	match piece:
		"rib_heart","rib_venom","combo_silk_heart","cuirass_heart":
			# Replace the original torso at its neck-to-pelvis pivot. Keep
			# the shoulder and feet fixed while the cage expands with the beat.
			joint = s.chest
			var guard := piece == "cuirass_heart"
			var beat := pow(maxf(.0,sin(a.time*8.1)),4.) if id == "giant_heart" else .28*wave
			size *= (.592 if guard else .307)*(1.+.037*beat+.024*flash)
			offset = Vector2(.016,.060) if guard else Vector2(.019,.019)
			anchor = Vector2(.70,.57) if guard else Vector2(.56,.55)
			if id == "venom_sac":
				anchor = Vector2(.38,.53)
			else:
				hue = Color("fb4737")
				tint *= Color(1.+.24*beat,1.,1.)
		"bat_wing":
			size *= .57*factor
			turn = .12*wave+.24*stride-.15*a.attack_wind+.1*a.attack_hit
			pivot = Vector2(.94,.79)
			anchor = Vector2(.66,.53)
		"combo_shell_silk":
			size *= (.368 if not beast else .50)*compact
			if kind == "bat":
				size *= .66
			turn = -.12+.044*stride-.095*flash
			pivot = Vector2(.84,.48)
			anchor = Vector2(.39,.31)
			offset = Vector2(.017,.047) if not beast else Vector2(.055,.044)
		"thorn_shell":
			size *= .274*factor*compact*(1.+.09*flash)
			turn = -.19+.06*stride-.22*flash
			pivot = Vector2(.74,.57)
			anchor = Vector2(.32,.33)
		"bone_marrow":
			size *= fit[0]*compact
			turn = -.14 if beast else -.40
			mirror = true
			pivot = Vector2(.83,.84)
			offset = Vector2(.016,-.025 if "thorn_shell" in mounts else .02)
			if "thorn_shell" in mounts:
				turn += .52
				if kind == "necromancer":
					# Keep the crest above the carapace on the near shoulder.
					offset = Vector2(.022,-.094)
		"web_silk":
			var squeeze := maxf(flash,maxf(a.attack_wind*.82,a.attack_hit*.65))
			joint = s.near_arm if wrist else s.hip
			size *= (.193 if wrist else float(fit[5]))*compact
			size *= Vector2(1.-.29*squeeze,1.+.09*squeeze)
			mirror = not wrist
			# The brush faces right, nozzle at (0.82,0.76), root at (0.11,0.16).
			pivot = Vector2(.11 if wrist else .89,.16)
			anchor = Vector2(.82 if wrist else .18,.76)
			turn = -.63+.09*stride if wrist else .38+.08*stride+.035*wave
			offset = Vector2(-.099,-.036 if palm else -.017) if wrist else Vector2(-.012,-.076)
			if wrist and "frost_touch" in mounts:
				offset.y -= .041
			if kind == "wolf":
				turn = .79+.075*stride
				offset = Vector2(-.023,-.085)
			elif kind == "bat":
				offset = Vector2(.017,-.07)
			elif kind == "brute":
				offset = Vector2(-.046,-.10)
		"venom_sac":
			joint = s.hip
			mirror = true
			pivot = Vector2(.89,.10)
			offset = Vector2(-.03,-.098)*factor
			if "web_silk" in mounts and not wrist:
				offset = Vector2(-.032,.014)*factor
			turn = .14+.123*stride+.06*wave
			size *= .228*factor*compact*(1.+.07*flash)
			anchor = Vector2(.41,.61)
		"soul_siphon":
			mirror = true
			pivot = Vector2(.85,.55)
			anchor = Vector2(.26,.7)
			size *= .307*factor
			turn = -.26+.07*wave+.075*stride
			if "thorn_shell" in mounts:
				turn += .34
				offset = Vector2(0,.081)
			if mounts.size() >= 6:
				size *= .76
				offset = Vector2(-.005,.125)*factor
		"iron_plate","plate_beast":
			joint = s.back if beast else s.chest
			size *= .236 if not beast else .60
			if wide:
				size *= 1.25
			if beast:
				offset = Vector2(.01,.035)
				turn = -.09
				if kind == "bat":
					size *= .55
					offset = Vector2(-.04,.068)
				elif kind == "wolf":
					offset = Vector2(.015,.095)
					turn = -.19
				else:
					size *= 1.14
					offset = Vector2(.018,-.01)
			else:
				offset = Vector2(.018,.014)
				if not a.torso.is_empty() or "giant_heart" in mounts:
					size *= .64
					offset = Vector2(-.077,-.028)
					turn = -.33
			offset.x += .015*flash*sin(flash*35.)
			turn += .09*flash*sin(flash*27.)
		"giant_heart","volatile_core":
			joint = s.chest
			var beat := pow(maxf(.0,sin(a.time*8.1)),4.)
			if id == "giant_heart":
				size *= .148*factor*(1.+.10*beat+.025*wave+.026*absf(stride))
				offset = Vector2(.026,.002)
			else:
				size *= fit[4]*(1.+.037*wave)
				offset = Vector2(-.052,.134) if not a.torso.is_empty() or "giant_heart" in mounts else Vector2(.018,.03)
				if kind == "iron_guard":
					offset = Vector2(.041,.211)
				elif kind == "bat":
					offset = Vector2(.071,.083)
				hue = Color("ff6627")
			if beast:
				offset.x -= .075 if kind == "wolf" else .03
			size *= compact
		"keen_eye":
			joint = s.near_arm if palm else s.brow
			size *= .141 if kind in ["skeleton","archer"] else (.153 if beast else .095)
			turn = -.09
			if palm:
				size *= .83+.05*wave
				offset = Vector2(.021,.017)
				turn = -.37
				hue = Color("ffb041")
		"wolf_fang","leech_fang":
			joint = s.jaw
			size *= fit[1] if id == "wolf_fang" else fit[2]
			pivot = Vector2(.36,.30) if id == "wolf_fang" else Vector2(.22,.35)
			turn = -.095+.16*a.attack_hit
			anchor = Vector2(.78,.53)
			if "leech_fang" in mounts and "wolf_fang" in mounts:
				offset = Vector2(.012,-.01) if id == "wolf_fang" else Vector2(-.022,.029)
				size *= .79
		"frost_touch":
			joint = s.near_arm
			size *= fit[3]
			turn = -.52
			pivot = Vector2(.50,.47)
			anchor = Vector2(.81,.77)
			if beast:
				offset = Vector2(-.051,0)
			if kind == "brute":
				turn = .89
			elif kind == "necromancer":
				turn = .29
			elif wrist or palm:
				offset = Vector2(-.028,.042)
				size *= .82
			hue = ICE
	if mounts.size()==1:
		match kind:
			"iron_guard":
				if id=="web_silk":
					joint = s.back
					offset = Vector2(-.03,-.055-.068*a.attack_hit)
					turn = .55+.06*stride-.25*a.attack_hit
					size *= 1.05
				elif id=="venom_sac":
					joint = s.back
					offset = Vector2(-.068,.10)
					turn -= .23
					size *= 1.27
			"wolf":
				if id=="web_silk":
					offset = Vector2(.14,-.21)
					turn = .72+.075*stride
					size *= 1.16
				elif id=="giant_heart":
					offset = Vector2(-.26,-.055)
					size *= 2.08
				elif id=="volatile_core":
					offset = Vector2(-.39,-.22)
					size *= 1.42
			"wraith":
				match id:
					"bone_marrow":
						offset = Vector2(-.01,.026)
						turn = .09+.07*wave
						size *= 1.86
					"web_silk":
						offset = Vector2(.042,-.12)
						size *= 1.65
					"venom_sac":
						offset = Vector2(.09,-.11)
						size *= 1.58
					"thorn_shell":
						offset = Vector2(-.044,.045)
						size *= 1.53
					"soul_siphon":
						joint = s.hip
						offset = Vector2(-.024,-.05)
						size *= 1.54
	# Source bounds are tight, so the pivot and emitter always refer to
	# the actual fitted ink, including non-square lantern and silk cuts.
	var rig_scale: float = a.socket_scale
	var bone := joint.scaled_local(Vector2.ONE*rig_scale)
	var xf := bone*Transform2D(turn,Vector2.ONE,0,offset)
	var region: Rect2 = ArmyTheme.graft_region(piece)
	var ink := region.size*minf(size.x/region.size.x,size.y/region.size.y)
	if piece == "web_silk":
		# Compress the silk along its own axis, holding its root stationary.
		ink = Vector2(size.x,size.y*region.size.y/region.size.x)
	var dst := Rect2(-ink*pivot,ink)
	var emitter := dst.position+ink*anchor
	var point := xf*emitter
	a.graft_points[id] = point
	# If both structures are worn, the hammock supports the heart and the
	# outlet under the shell remains the single physical source of the cast.
	if shared_silk and (piece == "combo_shell_silk" or not a.shell_silk):
		var outlet := Vector2(.29,.85) if piece == "combo_shell_silk" else Vector2(.76,.63)
		a.graft_points.web_silk = xf*(dst.position+ink*outlet)
		if trigger == "web_silk":
			point = a.graft_points.web_silk
			hue = ICE
	if a.has("graft_bounds"):
		a.graft_bounds = a.graft_bounds.merge(xf*dst)
	canvas.draw_set_transform_matrix(xf)
	if flash > 0 or mark > 0:
		tint *= Color.WHITE+Color(hue.r,hue.g,hue.b,0)*flash*.92+Color(.32,.77,.89,0)*mark
	var cuts := GraftInk.reversed if mirror else GraftInk.cuts
	if not cuts.has(piece):
		cuts[piece] = GraftInk.new(piece,mirror)
	var brush: GraftInk = cuts[piece]
	if id == "bat_wing":
		for side in 2:
			var wing := xf*Transform2D(-.34,Vector2(.83,.81),0,Vector2.ZERO) if side == 0 else xf
			canvas.draw_set_transform_matrix(wing)
			brush.paint(canvas,dst,tint*Color("b5c1da") if side == 0 else tint)
			if "web_silk" in a.organs or kind == "spider":
				ArmyWcRig._Pose.lace_wing(canvas,Transform2D(0,dst.size,0,dst.position),
					brush.texture,brush.flat,tint)
	else:
		brush.paint(canvas,dst,tint)
	if piece == "web_silk":
		brush.line(canvas,emitter-Vector2(.008,.009),emitter+Vector2(.009,-.008),INK*tint,.028*factor)
		brush.line(canvas,emitter-Vector2(.008,.009),emitter+Vector2(.009,-.008),ICE*tint,.007)
	if piece in ["bat_wing","venom_sac","web_silk","soul_siphon","thorn_shell","combo_shell_silk","bone_marrow"]:
		# Tendons bridge the ink to the joint, rather than swinging with
		# the free end. Work in socket space so the stitch pitch stays fixed.
		canvas.draw_set_transform_matrix(bone)
		var stitch := Vector2(.66,.38)
		if piece == "web_silk":
			stitch = Vector2(.17 if wrist else .83,.24)
		elif piece == "bone_marrow":
			stitch = Vector2(.80,.86)
		var root: Vector2 = offset+(-pivot+stitch)*ink
		root = offset+(root-offset).rotated(turn)
		if id == "bat_wing":
			root = Vector2(-.035,-.023).rotated(turn)
		brush.line(canvas,Vector2.ZERO,root,Color("352a30")*tint,.025)
		brush.line(canvas,Vector2.ZERO,root,Color("826f62")*tint,.011)
		for i in 2:
			var seam := root.lerp(Vector2.ZERO,.24+.36*i)
			brush.line(canvas,seam-Vector2(.006,-.012),seam+Vector2(.006,-.012),ICE*tint,.006)
	canvas.draw_set_transform(Vector2.ZERO)
	var glow := maxf(mark,flash)
	if id == "soul_siphon" or id == "volatile_core" or (palm and id == "keen_eye"):
		glow += .26+.09*wave
	if glow > 0:
		var radius: float = a.height*(.10+.13*glow)*factor
		var light := Color(ICE if mark > 0 else hue,.83*glow*tint.a)
		if a.has("lights"):
			a.lights.append([point,radius,light])
		else:
			_light(canvas,point,radius,light)
	if mark > 0:
		for i in 4:
			var dir := Vector2.from_angle(i*2.4+a.time*1.8)
			var q: Vector2 = point+dir*a.height*(.044+.023*i)
			Ink.line(canvas,q,q+dir*.022*a.height,Color(ICE,mark),1.6,true)


# Keep paint and solid details in the same GLES primitive batch. Sample a
# white highlight inside the mane for flat ink, so switching to a scarf,
# socket or bowstring does not break the batch or change occlusion order.
class BatchPose:
	extends ArmyWcRig._Pose
	const PAPER := Vector2(97.5,116.5)
	static var uv := {}
	static var flat := PackedVector2Array()
	static var pieces := {}

	static func _static_init() -> void:
		var size := SHEET.get_size()
		for key in CUTS:
			var r: Rect2 = CUTS[key][0]
			uv[key] = PackedVector2Array([r.position/size,Vector2(r.end.x,r.position.y)/size,
				r.end/size,Vector2(r.position.x,r.end.y)/size])
		var white: Vector2 = (CUTS.alpha_mane[0].position+PAPER)/size
		flat = PackedVector2Array([white,white,white,white])

	func line(start, end, col, width):
		var normal: Vector2 = (end-start).orthogonal().normalized()
		var inner := normal*maxf(0,width*.5-.5)
		var outer: Vector2 = normal*(width*.5+.5)
		var tint: Color = col*body_tint
		var fade := Color(tint,0)
		var edge := [fade,fade,tint,tint]
		canvas.draw_primitive([start+outer,end+outer,end+inner,start+inner],edge,flat,SHEET)
		canvas.draw_primitive([start-outer,end-outer,end-inner,start-inner],edge,flat,SHEET)
		if width > 1:
			canvas.draw_primitive([start+inner,end+inner,end-inner,start-inner],[tint],flat,SHEET)

	func cut(id: String, src: Vector2, dst: Vector2, ang := 0.0, sz := Vector2.ONE, col := Color.WHITE):
		# The atlas pivot is local to the cut. Retain those four corners
		# and move them together under the rig's existing world transform.
		var piece: Array = pieces[id] if pieces.has(id) else []
		if not piece or piece[0]!=src:
			var original: Rect2 = CUTS[id][1]
			var a := original.position-src
			var b := original.end-src
			piece = [src,PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])]
			pieces[id] = piece
		var local: PackedVector2Array = piece[1]
		canvas.draw_primitive(Transform2D(ang,sz,0,dst)*local,[col*body_tint],uv[id],SHEET)

	func lines(points, col, width):
		for i in range(1,points.size()):
			line(points[i-1],points[i],col,width)

	func fill(points: PackedVector2Array, col: Color):
		var indices := Geometry2D.triangulate_polygon(points)
		for i in range(0,indices.size(),3):
			var a := points[indices[i]]
			canvas.draw_primitive([a,points[indices[i+1]],points[indices[i+2]],a],[col*body_tint],flat,SHEET)

	func dot(p, radius, col):
		var count := clampi(ceili(sqrt(radius)*5),6,36)
		var prev: Vector2 = p+Vector2.RIGHT*radius
		var tint := PackedColorArray([col*body_tint])
		# Adjacent triangles of the fan share a diagonal in one quad.
		for i in range(1,count+1,2):
			var mid: Vector2 = p+Vector2.from_angle(i*TAU/count)*radius
			var next: Vector2 = p+Vector2.from_angle((i+1)*TAU/count)*radius if i<count else p
			canvas.draw_primitive([p,prev,mid,next],tint,flat,SHEET)
			prev = next

	func spot(p, rx, ry, col):
		var size := Vector2(rx,ry)*2.1
		canvas.draw_texture_rect(HALO,Rect2(p-size*0.5,size),false,col*body_tint)


static var _shared_batch := BatchPose.new()


static func uses_rig(kind: String, _enemy: bool) -> bool:
	return ArmyWcRig.has_rig(kind)


# Each unit's body, attached layers and retreat mirror share one foot transform.
# The rig uses plate pixels. Loose layers on the other units use local UI pixels.
static func _root(a: Dictionary) -> Transform2D:
	var arrival: float = a.get("arrival",0.0)
	if arrival<=0. and not a.has("decay") and not a.has("recycle"):
		return Transform2D(0,a.pos)
	var drop := smoothstep(.58,1.,arrival)
	var settle := sin(PI*smoothstep(.0,.65,arrival))
	var size := Vector2(1.+.055*settle,1.-.10*settle+.05*drop)
	var origin: Vector2 = a.pos - Vector2(0,drop*.18*a.height)
	var decay: float = a.get("decay",0.)
	var recycle: float = a.get("recycle",0.)
	if decay > 0:
		origin.y -= .23*a.height*decay*decay
		size.y += decay*.12
		a.exit_tint = Color(.92,1.42,1.7,1.-smoothstep(.12,.95,decay))
	elif recycle > 0:
		var pull := smoothstep(.0,.88,recycle)
		origin += Vector2(-.4,-.55)*a.height*pull
		size *= Vector2(1.-.93*pull,1.-.72*pull)
		a.exit_tint = Color(.80,1.65,2.,1.-smoothstep(.16,.81,recycle))
	return Transform2D(0,size,0,origin)


static func _piece(canvas: CanvasItem, root: Transform2D, id: String, pivot: Vector2,
		at: Vector2, rotation: float, scale: Vector2, tint: Color) -> void:
	var cut: Array = ArmyWcRig.CUTS[id]
	var original: Rect2 = cut[1]
	canvas.draw_set_transform_matrix(root*Transform2D(rotation,scale,0,at))
	canvas.draw_texture_rect_region(ArmyWcRig.SHEET,Rect2(original.position-pivot,original.size),cut[0],tint)


static func _light(canvas: CanvasItem, point: Vector2, radius: float, tint: Color) -> void:
	var half := Vector2.ONE*radius
	canvas.draw_texture_rect(HALO,Rect2(point-half,half*2),false,tint)


static func _brute_body(canvas: CanvasItem, a: Dictionary, stride: float, tint: Color) -> void:
	# Near shoulder is a separate cut, with paint overlap inside the socket.
	var pivot := Vector2(909,446) if a.enemy else Vector2(160,907)
	var foot := Vector2(855,666) if a.enemy else Vector2(209,1198)
	var scale: Vector2 = Vector2.ONE*a.height/(305. if a.enemy else 371.)
	var side := -1. if a.enemy else 1.
	var shoulder: Vector2 = (pivot-foot)*scale
	var throw_angle: float = .38*a.attack_wind - .81*a.attack_hit - .13*stride
	var lift: float = .056*a.attack_wind - .025*a.attack_hit + .018*stride
	_piece(canvas,a.body_xf,"foe_brute_body" if a.enemy else "brute_body",foot,Vector2.ZERO,0,scale,tint)
	if a.has("draw_layer") and not a.enemy:
		var arm := Transform2D(throw_angle,scale*Vector2(1,1.+.16*a.attack_hit),0,
			shoulder-Vector2(0,lift*a.height))
		var wrist: Vector2 = arm*Vector2(-60,199)
		a.anchors.near_arm = a.body_xf*Transform2D(throw_angle,Vector2.ONE*a.height,0,wrist)
		_loose_front(canvas,a)
	_piece(canvas,a.body_xf,"foe_brute_arm" if a.enemy else "brute_arm",pivot,
		shoulder-Vector2(0,lift*a.height),side*throw_angle,scale*Vector2(1,1.+.16*a.attack_hit),tint)


static func _bat_body(canvas: CanvasItem, a: Dictionary, flap: float, tint: Color) -> void:
	var scale: Vector2 = Vector2.ONE*a.height/131.
	# Counter-rotate at the two shoulder joints, folding on the downstroke.
	for side in [-1.,1.]:
		var wing_scale := scale*Vector2(-side*(.94-.13*flap),.81+.13*flap)
		_piece(canvas,a.body_xf,"bat_wing",Vector2(296,310),
			Vector2(side*9,-51)*scale,side*(.57*flap-.52*a.attack_hit),wing_scale,tint)
		if "web_silk" in a.get("mounts",NO_GRAFTS):
			var cut: Rect2 = ArmyWcRig.CUTS.bat_wing[1]
			var space := Transform2D(0,cut.size,0,cut.position-Vector2(296,310))
			ArmyWcRig._Pose.lace_wing(canvas,space,ArmyWcRig.SHEET,BatchPose.flat,tint,true)
	_piece(canvas,a.body_xf,"bat_body",Vector2(313,354),Vector2.ZERO,0,scale,tint)


static func _alpha_body(canvas: CanvasItem, a: Dictionary, cast: float, stride: float, tint: Color) -> void:
	var scale: Vector2 = Vector2.ONE*a.height/433.
	var foot := Vector2(275,472)
	var neck := Vector2(208,258)
	var tail := Vector2(391,311)
	var at := (neck-foot)*scale
	var shoulder := Vector2(13,-22)*scale+at
	var turn: float = -.34 + .54*cast - .17*a.attack_wind - .20*a.attack_hit + .035*stride
	var sweep: float = -.13 + .14*sin(a.time*3.3) - .23*stride - .33*cast
	var tail_at := (tail-foot)*scale
	var pulse := .5+.5*sin(a.time*5.)
	_light(canvas,shoulder,.47*a.height,Color(.85,.08,.13,.49+.18*pulse)*tint)
	var tip := tail_at + (Vector2(88,66)*scale).rotated(sweep)
	Ink.line(canvas,tip-Vector2(44,33).rotated(sweep)*scale,tip,Color(.67,.87,1.,.69)*tint,2.,true)
	_piece(canvas,a.body_xf,"alpha_tail",tail,tail_at,sweep,scale,tint)
	_piece(canvas,a.body_xf,"alpha_body",foot,Vector2.ZERO,0,scale,tint)
	# Project raised silver hackles beyond the shoulder in a crowded lane.
	canvas.draw_set_transform_matrix(a.body_xf)
	for i in 5:
		var base := shoulder+Vector2(10+i*13,12+i*4)*scale
		var end := base+Vector2(24+i*3,-43-9*cast+7*i)*scale
		Ink.line(canvas,base,end,Color("782639")*tint,5.0,true)
		Ink.line(canvas,base+Vector2(0,-1),end,Color("c5d1d8")*tint,1.2,true)
	_piece(canvas,a.body_xf,"alpha_mane",neck,at,turn,scale,tint)


# The three spellcasters carry lantern staves. Split through the wrist in
# empty space below the grip, so lifting the light never moves the torso.
static func _caster(canvas: CanvasItem, kind: String, a: Dictionary, part: Dictionary,
		dst: Rect2, cast: float, tint: Color) -> void:
	var lich := kind == "boss_crypt_lich"
	var joint := Vector2(.82,.45)
	var lamp := Vector2(.89,.71)
	if a.enemy:
		joint = Vector2(.29,.296) if lich else Vector2(.30,.445)
		lamp = Vector2(.16,.48) if lich else Vector2(.17,.71)
	var split := roundf(part.region.size.x*joint.x)
	var left := Rect2(0,0,split,part.region.size.y)
	var right := Rect2(split,0,part.region.size.x-split,part.region.size.y)
	var s: float = dst.size.y/part.region.size.y
	var body := right if a.enemy else left
	var staff := left if a.enemy else right
	canvas.draw_texture_rect_region(part.texture,Rect2(dst.position+body.position*s,body.size*s),
		Rect2(part.region.position+body.position,body.size),tint)
	if kind == "necromancer" and a.has("draw_layer"):
		_loose_front(canvas,a,part,tint)
	var charge := maxf(a.attack_wind,cast)
	var turn: float = (.33*charge-.23*a.attack_hit+.037*sin(a.time*4.))*(1 if a.enemy else -1)
	var wrist := dst.position+joint*dst.size
	canvas.draw_set_transform_matrix(a.body_xf*Transform2D(turn,wrist))
	canvas.draw_texture_rect_region(part.texture,Rect2(dst.position+staff.position*s-wrist,staff.size*s),
		Rect2(part.region.position+staff.position,staff.size),tint)
	var color := Color("65ffca") if lich else (Color("ff4733") if a.enemy else ICE)
	var focus := (lamp-joint)*dst.size
	if kind == "necromancer":
		a.lamp_point = a.body_xf*(wrist+focus.rotated(turn))
	var radius: float = a.height*(.17+.23*charge)
	var light := Color(color,.36+.62*charge)*tint
	if a.has("lights") and not lich:
		a.lights.append([a.body_xf*(wrist+focus.rotated(turn)),radius,light])
	else:
		_light(canvas,focus,radius,light)
	if lich and cast > 0:
		Ink.arc(canvas,focus,a.height*(.12+.15*cast),a.time*3.,a.time*3.+5.6,22,
			Color(color,.77*cast)*tint,1.6,true)


static func _loose_front(canvas: CanvasItem, a: Dictionary, part := {}, tint := Color.WHITE) -> void:
	canvas.draw_set_transform(Vector2.ZERO)
	a.draw_layer.call(canvas,"chest",a.anchors)
	a.draw_layer.call(canvas,"head",a.anchors)
	a.draw_layer.call(canvas,"pre_near_arm",a.anchors)
	if SLEEVE.has(a.host) and ("iron_plate" in a.mounts or "giant_heart" in a.mounts or "volatile_core" in a.mounts):
		var vertices := PackedVector2Array()
		var uv := PackedVector2Array()
		var scale: float = a.height/part.region.size.y
		var sheet_size: Vector2 = part.texture.get_size()
		for p: Vector2 in SLEEVE[a.host]:
			vertices.append(a.body_xf*((p-part.foot)*scale))
			uv.append((part.region.position+p)/sheet_size)
		canvas.draw_polygon(vertices,PackedColorArray([tint]),uv,part.texture)


static func _torso(kind: String, mounts: Array, back_silk: bool) -> String:
	if kind in ["skeleton","archer"]:
		if "giant_heart" in mounts:
			return "combo_silk_heart" if back_silk else "rib_heart"
		if "venom_sac" in mounts:
			return "rib_venom"
	if kind == "iron_guard" and "giant_heart" in mounts:
		return "cuirass_heart"
	return ""


static func _body_wc(canvas: CanvasItem, kind: String, a: Dictionary, part: Dictionary) -> void:
	a.root_xf = _root(a)
	var hurt: float = a.get("hurt",0.)
	if hurt>0. and kind in ["bat","wolf","spider","enemy_spider"]:
		# Pin the transform at the feet. Sockets and silk follow the rebound.
		var spring := hurt*cos((1.-hurt)*TAU)
		a.root_xf = a.root_xf.scaled_local(Vector2(1.+.32*spring,1.-.38*spring))
	if a.get("mounts",NO_GRAFTS).is_empty():
		_paint_body(canvas,kind,a,part)
		return
	a.host = kind
	if not a.has("variants"):
		a.variants = NO_VARIANTS
	var back_silk: bool = "web_silk" in a.mounts and a.variants.get("web_silk") != "wrist"
	a.torso = _torso(kind,a.mounts,back_silk)
	a.shell_silk = back_silk and "thorn_shell" in a.mounts
	a.socket_scale = ArmyWcRig.STRIDES[kind].x if ArmyWcRig.has_rig(kind) else 1.
	a.anchors = {}
	a.graft_points = {}
	a.draw_layer = _graft_layer.bind(a)
	_paint_body(canvas,kind,a,part)
	if a.anchors.has("wing"):
		a.graft_points.bat_wing = a.anchors.wing
		if a.get("highlight_strength",0.) > 0. and "bat_wing" in a.highlight_organs:
			_light(canvas,a.anchors.wing,.23*a.height,Color(ICE,.83*a.highlight_strength))
	if a.anchors.has("near_arm"):
		_graft_layer(canvas,"front",a.anchors,a)
	# Do not retain a self-bound callable on a snapshot or an exit pose.
	a.erase("draw_layer")
	a.erase("anchors")


static func _paint_body(canvas: CanvasItem, kind: String, a: Dictionary, part: Dictionary) -> void:
	if uses_rig(kind,a.enemy):
		if kind in ["spider","enemy_spider","boss_iron_colossus","archer","bone_guard",
				"skeleton","iron_guard","armored"]:
			var pose := _shared_batch if _shared_batch.canvas == null else BatchPose.new()
			pose.render(canvas,kind,a)
			canvas.draw_set_transform(Vector2.ZERO)
		else:
			ArmyWcRig.draw_unit(canvas,kind,a)
		return
	if part.is_empty():
		return
	var side := -1.0 if a.enemy else 1.0
	var facing: float = a.get("facing",side)
	var h: float = a.height
	var stride: float = sin(TAU*a.walk_phase)*a.move_weight
	var breath := sin(3.3*a.time)*.014
	var dead: float = a.get("dead",0.0)
	var fall := smoothstep(.08,.88,dead)
	var hit: float = a.attack_hit
	var wind: float = a.attack_wind
	var hurt: float = a.hurt
	var landing := sin(PI*smoothstep(0.,.57,hit))
	var cast_clock: float = a.get("cast",0.)
	var cast := smoothstep(.0,.36,cast_clock)*(1.-smoothstep(.8,1.,cast_clock))*(1.-fall)
	var flap := sin(a.time*16.)
	var tilt := .0
	var shift := .0
	var lift := .0
	var stretch := Vector2(1.-breath,1.+breath)
	match kind:
		"brute","enemy_brute":
			var stomp := maxf(.0,cos(2.*TAU*a.walk_phase-.6))*float(a.move_weight)
			shift = .04*stride-.04*wind+.07*hit-.018*hurt
			tilt = .035*stride-.18*wind+.20*hit-.05*hurt
			stretch += Vector2(.09,-.17)*hurt
			stretch += Vector2(.06,-.08)*(stomp+.9*hit+.45*landing)-Vector2(.04,-.08)*wind
		"enemy_mage","necromancer","boss_crypt_lich":
			lift = .035+.026*sin(a.time*4.)+.018*stride+.075*maxf(wind,cast)
			if kind == "boss_crypt_lich":
				lift += .077+.027*sin(a.time*2.7)
			tilt = -.12*wind + .15*hit - .075*hurt
			shift = .022*stride-.05*wind+.088*hit-.06*hurt
			stretch.y += .049*wind-.058*hit
		"wraith","enemy_wraith":
			lift = .12+.07*sin(a.time*4.5)+.05*wind-.09*hit
			shift = -.14*wind+.33*hit-.13*hurt
			tilt = -.15*wind+.29*hit+.064*sin(a.time*3.)
			stretch += Vector2(.18*hit+.13*hurt,-.085*hit-.13*hurt)
		"bat":
			lift = .17+.065*flap+.10*wind-.21*hit
			shift = .28*hit-.07*wind-.09*hurt
			tilt = .51*hit-.20*wind-.18*landing+.055*flap
		"boss_alpha_wolf":
			var leap := smoothstep(.31,.82,hit)
			lift = .027*absf(stride)+.22*leap
			shift = .29*hit-.09*wind-.04*hurt
			tilt = .04*stride+.085*wind-.10*leap+.12*landing-.05*cast
			stretch += Vector2(.09*wind+.05*leap,.09*cast-.15*wind-.12*landing)
		"boss_broodmother":
			shift = -.075*wind+.14*hit-.048*hurt
			tilt = .028*stride-.09*wind+.13*hit
			stretch += Vector2(.13*wind-.05*hit,.10*cast-.18*wind+.10*hit-.07*landing+.04*absf(stride))
		"boss_monarch":
			var raise := maxf(a.get("slam_rise",0.),wind)
			var slam: float = a.get("slam_pound",0.)
			tilt = .023*stride-.19*raise+.16*hit+.09*slam-.064*landing
			shift = -.058*raise+.08*hit-.023*hurt
			stretch += Vector2(.07*slam,.058*raise-.087*hit-.065*slam+.025*stride)
	var offset := Vector2(facing*(shift-.25*fall),-lift*(1.-fall)-.12*fall)*h
	stretch.y *= 1.-.35*fall
	a.body_xf = a.root_xf*Transform2D(facing*(tilt-1.25*fall),stretch*Vector2(side*facing,1.),0,offset)
	var attached := a.has("draw_layer") and kind in BODY_SOCKETS
	if attached:
		_loose_sockets(kind,a)
		a.draw_layer.call(canvas,"back",a.anchors)
	canvas.draw_set_transform_matrix(a.body_xf)
	var tint := Color(1+hurt*.72,1+hurt*.49,1+hurt*.4,1.-smoothstep(.57,1.,dead))
	tint *= a.get("exit_tint",Color.WHITE)
	var scale: float = h/part.region.size.y
	var dst := Rect2(-part.foot*scale,part.region.size*scale)
	if hurt>0. and kind in ["necromancer","enemy_mage","wraith","enemy_wraith"]:
		# Reuse the current sheet, before drawing the opaque torso and staff.
		var separation := Vector2(.22+.06*sin(89.*a.time),.09*cos(106.*a.time))*h*hurt
		for sign_x in [-1.,1.]:
			canvas.draw_texture_rect_region(part.texture,Rect2(dst.position+separation*sign_x,dst.size),
				part.region,Color(.18,1.8,2.4,.58*hurt*tint.a))
		tint.a *= 1.-.45*hurt
	elif kind in ["brute","enemy_brute"]:
		tint += Color(.45,.33,-.23,0.)*hurt
	match kind:
		"brute","enemy_brute":
			_brute_body(canvas,a,stride,tint)
		"bat":
			_bat_body(canvas,a,flap,tint)
		"boss_alpha_wolf":
			_alpha_body(canvas,a,cast,stride,tint)
		"necromancer","enemy_mage","boss_crypt_lich":
			_caster(canvas,kind,a,part,dst,cast,tint)
		_:
			if kind in ["enemy_wraith","wraith"]:
				for i in 3:
					var trail := Vector2(-side*(.25+.06*i),-.19-.11*i)*h
					var angle := sin(a.time*5.2+i)
					var spread := Vector2(-side*(.23+.12*hurt),angle*(.09+.14*hurt))
					Ink.line(canvas,trail,trail+spread*h,Color(.14,.11,.25,.51)*tint,3.,true)
				tint.a *= 1.-.13*hurt
			elif kind == "boss_broodmother":
				var sac := dst.position+dst.size*Vector2(.68,.27)
				_light(canvas,sac,.49*h,Color(.41,1.,.14,.17+cast*(.60+.21*sin(a.time*14.)))*tint)
			elif kind == "boss_monarch" and a.get("enraged",false):
				var pulse := sin(a.time*6.1)
				var mantle := dst.position+dst.size*Vector2(.59,.43)
				_light(canvas,mantle,h*(.49+.07*pulse),Color(.71,.018,.05,.77)*tint)
				var crown := dst.position+dst.size*Vector2(.24,.18)
				_light(canvas,crown,h*.39,Color(1.,.065,.025,.92)*tint)
				for i in 5:
					var spark := crown+Vector2((i-2)*.061,-.07-.016*sin(i*5+a.time*8))*h
					Ink.line(canvas,spark,spark+Vector2(.017,-.061)*h,Color("ff7146")*tint,1.8,true)
				# The outer mantle is beyond the gauntlet. Keep its root
				# fixed while the far edge swells and lifts in the updraft.
				var seam := 272.
				var src := Rect2(part.region.position,Vector2(seam,part.region.size.y))
				var body := Rect2(dst.position,src.size*scale)
				canvas.draw_texture_rect_region(part.texture,body,src,tint)
				src.position.x += seam
				src.size.x = part.region.size.x-seam
				var wave := Vector2(1.11+.12*pulse,-.12+.17*sin(a.time*5.6))
				canvas.draw_set_transform_matrix(a.body_xf*Transform2D(wave,Vector2.DOWN,
					dst.position+Vector2(body.size.x,0)))
				canvas.draw_texture_rect_region(part.texture,Rect2(Vector2.ZERO,src.size*scale),src,tint)
				canvas.draw_set_transform(Vector2.ZERO)
				return
			canvas.draw_texture_rect_region(part.texture,dst,part.region,tint)
	if attached and kind in ["bat","wraith"]:
		_loose_front(canvas,a,part,tint)
	canvas.draw_set_transform(Vector2.ZERO)


# The offline v0.10 baker still calls these vector source routines. They are
# never used for runtime animation, portraits, buildings or icon drawing.
static func pivot(key: String) -> Vector2:
	# Reserve extra room above the broken crown and ahead of the sweeping sword.
	if key in Units.STAGE_BOSSES:
		return Vector2(96,135)
	return Vector2(83,133) if key == "boss_monarch" else PIVOT


func _shape(coords: Array, color: Color, border := 0.0, offset := Vector2.ZERO) -> void:
	var pts := PackedVector2Array()
	for i in range(0,coords.size(),2):
		pts.append(offset+Vector2(coords[i],coords[i+1]))
	c.draw_colored_polygon(pts,color)
	pts.append(pts[0])
	c.draw_polyline(pts,INK if border > 0 else color,maxf(border,0.8),true)


func _oval(p: Vector2, radius: Vector2, color: Color, border := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 24:
		points.append(p+Vector2.from_angle(i*TAU/24)*radius)
	c.draw_colored_polygon(points,color)
	points.append(points[0])
	c.draw_polyline(points,INK if border > 0 else color,maxf(border,0.8),true)


func _stroke(points: PackedVector2Array, color: Color, width: float, border := 0.0) -> void:
	if border > 0:
		c.draw_polyline(points,INK,width+2*border,true)
	c.draw_polyline(points,color,width,true)


func _glow(p: Vector2, radius: float, tint: Color) -> void:
	c.draw_texture_rect(HALO,Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),false,tint)


func _limb(a: Vector2, b: Vector2, width: float, color: Color) -> void:
	# Rounded bone ends avoid sharp miter spikes when a joint bends back.
	var finish := b-a
	var length := finish.length()
	if length < 0.1:
		return
	var normal := finish.orthogonal().normalized()*width*0.5
	c.draw_line(a,b,INK,width+4.6,true)
	for p in [a,b]:
		c.draw_circle(p,width*0.63+2.2,INK,true,-1,true)
	c.draw_line(a,b,color,width,true)
	for p in [a,b]:
		c.draw_circle(p,width*0.63,color,true,-1,true)
	c.draw_line(a+normal*0.56,b+normal*0.56,color.darkened(0.22),1.2,true)


func _body(kind: String, step: float, reach: float) -> void:
	match kind:
		"spider","enemy_spider":
			_spider(step,reach,kind == "enemy_spider")
		"wolf","enemy_wolf":
			_wolf(step,reach,kind == "enemy_wolf")
		"armored","iron_guard":
			_iron(step,reach,kind == "armored")
		"bat":
			_bat(step,reach)
		"brute","enemy_brute":
			_giant(step,reach,kind == "enemy_brute")
		"boss_monarch":
			_monarch(step,reach)
		"boss_alpha_wolf":
			_alpha(step,reach)
		"boss_broodmother":
			_brood(step,reach)
		"boss_iron_colossus":
			_colossus(step,reach)
		"boss_crypt_lich":
			_lich(step,reach)
		"necromancer","enemy_mage":
			_mage(step,reach,kind == "enemy_mage")
		"wraith","enemy_wraith":
			_wraith(step,reach,kind == "enemy_wraith")
		_:
			_skeleton(kind,step,reach)


func _skeleton(kind: String, step: float, reach: float) -> void:
	var thrall := kind == "bone_thrall"
	var archer := kind in ["archer","enemy_archer"]
	var enemy := kind in ["bone_guard","enemy_archer"]
	var bone := Color("958b8c") if enemy else (ICE if thrall else BONE)
	var shade := Color("595161") if enemy else Color("879eae")
	var eye := RED if enemy else (ICE if thrall else SOUL)
	var thickness := 4.0 if thrall else 6.0
	# Pivoting knees and alternating kicks keep the grounded toe on the baseline.
	for side in [-1,1]:
		var stride: float = side*step
		var toe := Vector2(side*11+stride*9,minf(stride,0)*8-3)
		var knee := toe*0.51+Vector2(5,-14)
		var color := bone if side == 1 else bone.darkened(0.18)
		_limb(Vector2(side*6,-30),knee,thickness,color)
		_limb(knee,toe,thickness-0.8,color)
		_oval(toe+Vector2(4,0),Vector2(8,3.6),color,2.6)
	# Spine, pelvis and open ribs.
	_stroke([Vector2(-1,-63),Vector2(-4,-42),Vector2(0,-29)],shade,7,3)
	_shape([-15,-34,-5,-32,0,-34,12,-35,8,-26,-1,-23,-11,-27],bone,3)
	for j in (2 if thrall else 3):
		var y := -55+j*7
		var r := 14-j*2
		_stroke([Vector2(-r,y+4),Vector2(-r+3,y),Vector2(2,y+3),
			Vector2(r,y),Vector2(r+1,y+4)],bone,3.6,1.65)
	_stroke([Vector2(2,-54),Vector2(2,-37)],bone,3.6)
	var wrist := Vector2(-21-step*6,-30+step*4)
	if archer:
		wrist = Vector2(8+reach*20,-43)
	if not thrall:
		var back_elbow := Vector2(-18,-40) if archer else Vector2(-25,-43)
		_limb(Vector2(-12,-52),back_elbow,5,bone)
		_limb(back_elbow,wrist,5,bone)
		_oval(wrist,Vector2(5,5),bone,2.4)
	if archer:
		_shape([-15,-52,-38,-57,-26,-67,-33,-84,-21,-99,0,-107,19,-98,27,-78,
			22,-56,9,-49],Color("471a2a" if enemy else "172c41"),4)
		_shape([-31,-85,-14,-100,1,-103,16,-97,-5,-96,-26,-78],Color("ad4243" if enemy else "699498"))
	_skull(bone,shade,eye,thrall)
	if archer:
		_shape([-27,-62,-23,-86,-12,-96,4,-101,21,-95,28,-85,12,-90,-7,-84,-12,-69],Color("742131" if enemy else "234e60"),3)
		_shape([-26,-58,-13,-63,10,-55,19,-59,14,-50,-2,-48],Color("9c3841" if enemy else "347179"),2)
	var grip := Vector2(42,-38) if archer else Vector2(26+reach*11,-37+reach*4)
	var elbow := Vector2(16+reach*3,-35)
	_limb(Vector2(12,-50),elbow,thickness,bone)
	_limb(elbow,grip,thickness,bone)
	if archer:
		_bow(wrist)
	elif not thrall:
		var end := grip+Vector2(8+reach*13,-32+reach*15)
		if enemy:
			_stroke([grip+Vector2(-3,10),end],Color("895943"),5,2.5)
			_shape([-6,2,-3,-7,11,-11,18,-4,16,11,5,6],Color("8c4a37"),3,end)
			_shape([11,-10,18,-4,16,10,12,4],Color("ccb5a0"),0,end)
		else:
			_stroke([grip+Vector2(-3,9),end],BONE,6,2.4)
			for side in [-1,1]:
				_oval(end+Vector2(side*4,side),Vector2(4.8,5),BONE,2)
	_oval(grip,Vector2(5,5),bone,2.4)


func _skull(bone: Color, shade: Color, eye: Color, broken: bool) -> void:
	# The cranium projects over a narrower jaw. The near socket is larger.
	_oval(Vector2(1,-80),Vector2(21.5,18.5),shade,4)
	_oval(Vector2(4,-82),Vector2(18,15),bone)
	_shape([-14,-76,21,-79,21,-68,16,-65,15,-56,-3,-56,-6,-64,-14,-67],bone)
	_stroke([Vector2(-14,-68),Vector2(-6,-64),Vector2(-3,-56),Vector2(15,-56),
		Vector2(16,-65),Vector2(21,-68),Vector2(21,-76)],INK,3)
	_shape([-14,-80,-8,-74,-8,-68,-2,-65,0,-59,-4,-59,-6,-64,-14,-67],shade)
	_oval(Vector2(-3,-75),Vector2(8.3,7.7),INK)
	_oval(Vector2(15,-76),Vector2(5.5,7),INK)
	_shape([-12,-86,4,-80,9,-81,20,-86,19,-82,10,-78,4,-78,-11,-82],bone)
	for x in [-1,16]:
		_glow(Vector2(x,-75),10,Color(eye,0.56))
		_shape([-2,1,0,-4,2,0,1,2,-1,2],eye,0,Vector2(x,-75))
		c.draw_circle(Vector2(x+0.5,-75),0.95,Color.WHITE,true,-1,true)
	_shape([7,-70,10,-65,5,-65],INK)
	for i in 3:
		c.draw_line(Vector2(1+i*5,-61),Vector2(1+i*5,-56),INK,1.9,true)
	if broken:
		_shape([-17,-93,-7,-99,-3,-89,-9,-90,-8,-83],INK)
	else:
		_stroke([Vector2(-9,-94),Vector2(-2,-91),Vector2(-6,-87)],shade,2)


func _bow(draw: Vector2) -> void:
	var curve := PackedVector2Array()
	for i in 16:
		var t := i/15.0
		curve.append(Vector2(24+19*sin(PI*t),-87+t*82))
	_stroke(curve,Color("d5c9aa"),4.3,2.8)
	_stroke([curve[0],draw,curve[-1]],Color("ece0c7"),1.8)
	_stroke([draw,Vector2(55,-43)],Color("d5c498"),2.2,1.2)
	_shape([49,-48,62,-43,49,-38],Color("d9d8c4"),1.5)


func _iron(step: float, reach: float, enemy: bool) -> void:
	var plate := Color("30384a")
	var steel := Color("737d8e")
	for side in [-1,1]:
		var toe := Vector2(side*(16+step*8),minf(side*step,0)*8-7)
		_stroke([Vector2(side*12,-45),toe,toe+Vector2(11,0)],plate,16,4)
		_stroke([toe-Vector2(5,8),toe+Vector2(9,-8)],steel,3)
	_shape([-35,-29,-29,-65,-18,-80,22,-77,28,-33,6,-21],plate,5)
	_shape([-32,-32,-6,-39,17,-33,9,-25],Color("101622"))
	_shape([-44,-54,-35,-75,-19,-80,0,-67,-10,-48,-34,-46],plate,5)
	_stroke([Vector2(-41,-55),Vector2(-32,-72),Vector2(-20,-76),Vector2(-5,-69)],steel,4)
	if not enemy:
		_skull(BONE,Color("738792"),SOUL,false)
		_shape([-29,-85,-24,-103,-6,-113,12,-109,27,-98,29,-88,7,-82],plate,4)
		_stroke([Vector2(-26,-87),Vector2(7,-83),Vector2(27,-89)],Color("81b0bd"),3)
		_shape([-40,-65,-34,-71,-25,-75,-11,-69,-21,-66],Color("8ca8bc"))
	else:
		# Closed iron visor behind a single heavy kite shield.
		_shape([-22,-77,-24,-96,-14,-109,4,-115,21,-107,27,-94,21,-70,5,-62],plate,5)
		_shape([-21,-97,-12,-107,4,-112,19,-106,3,-106,-12,-96],steel)
		_shape([-18,-91,7,-85,26,-92,24,-79,7,-71,-17,-79],INK)
		_shape([-13,-87,4,-82,2,-77,-10,-81],RED)
		_shape([12,-82,24,-88,20,-80,13,-77],RED)
		_shape([4,-103,11,-97,10,-73,5,-67,2,-92],steel)
		_glow(Vector2(4,-81),17,Color("ff333388"))
	var offset := Vector2(8*reach,0)
	_shape([-5,-64,24,-74,52,-64,49,-29,24,-6,-3,-28],steel,5,offset)
	_shape([1,-60,24,-68,46,-60,43,-32,24,-14,2,-31],Color("121928"),2,offset)
	_shape([2,-59,23,-67,23,-16,4,-32],Color("303a4c"),0,offset)
	_stroke([offset+Vector2(24,-67),offset+Vector2(24,-16)],steel,3)
	for p in [Vector2(7,-55),Vector2(40,-55),Vector2(24,-24)]:
		c.draw_circle(p+offset,2.7,Color("bbc3c9"),true,-1,true)


func _spider(step: float, reach: float, enemy: bool) -> void:
	# Alternating diagonal leg groups around a low abdomen.
	for side in [-1,1]:
		for i in 4:
			var sway: float = step*(1 if i%2 else -1)*side
			var knee := Vector2(side*(54-i*10)+4*sway,-42+i*6)
			var foot := Vector2(side*(63-14*i)+7*sway,-2+minf(sway,0)*10)
			var joint := knee.lerp(foot,0.5)+Vector2(side*3,0)
			_stroke([Vector2(side*7,-26),knee,joint],INK,7.3)
			_stroke([Vector2(side*7,-26),knee,joint],Color("712f50" if enemy else "246061"),3.7)
			c.draw_colored_polygon([joint+Vector2(-4,-2),joint+Vector2(4,-2),foot],INK)
			c.draw_line(knee,knee.lerp(joint,0.54),Color("bc5562" if enemy else "5a9d99"),1.5,true)
	_oval(Vector2(-12,-36),Vector2(28,25),Color("311629" if enemy else "0c3039"),4.5)
	_oval(Vector2(-16,-44),Vector2(20,13),Color("542039" if enemy else "184754"))
	_stroke([Vector2(-33,-46),Vector2(-27,-53),Vector2(-12,-58)],Color("a7485d" if enemy else "43817d"),2.7)
	if enemy:
		for i in 4:
			var p := Vector2(-36+i*12,-47-sin(i*0.9)*10)
			_shape([-5,8,-9,-14-i*2,6,1,7,8],Color("642c49"),3,p)
			_shape([-8,-12-i*2,5,1,1,4],Color("cb656e"),0,p)
	var face := Vector2(18+reach*4,-24)
	_oval(face,Vector2(20,16),Color("102835"),4)
	if enemy:
		for i in 4:
			_oval(face+Vector2(-10+7*i,-8),Vector2(2.4,2.6),RED,1)
	for side in [-1,1]:
		var eye := face+Vector2(side*8+3,-1)
		_glow(eye,11,Color("ff2222be" if enemy else "29ffb474"))
		_shape([-5,-5,4,-1,5,2,2,5,-3,3],RED if enemy else SOUL,0,eye)
		var fang := face+Vector2(side*7+3,10)
		_shape([-4,0,4,-1,1,11],BONE,1.8,fang)


func _wolf(step: float, reach: float, enemy: bool) -> void:
	var red := Color("6e3037" if enemy else "44586d")
	var dark := Color("341d2a" if enemy else "1a2539")
	for side in [-1,1]:
		for i in 2:
			var stride: float = step*(1 if i else -1)*side
			var hip := Vector2(side*20,-25)
			var paw := Vector2(side*28+stride*16+(i*2-1)*8,-4+minf(stride,0)*11)
			var knee := hip.lerp(paw,0.52)+Vector2(-10+side*3,0)
			_stroke([hip,knee,paw,paw+Vector2(9,0)],dark if i == 0 else red,6.0,2.8)
	var wag := step*6
	_shape([-28,-44,-47,-40,-68,-51+wag,-60,-33+wag,-41,-23,-18,-28],dark,4)
	_shape([-39,-28,-31,-43,-10,-46,13,-53,34,-49,42,-31,19,-16,-10,-22,-27,-15],dark,4)
	_shape([-33,-37,-17,-44,13,-50,24,-39,12,-27,-11,-32],red)
	_shape([-11,-55,13,-50,20,-61,35,-48,44,-57,47,-40,52,-34,
		67,-30,63,-20,45,-17,35,-21,16,-13,18,-25,1,-19,8,-34,-8,-31,3,-43],red,4)
	_shape([20,-54,33,-43,22,-45,12,-37,17,-47],Color("ba5548" if enemy else "879bb0"))
	_shape([18,-26,27,-36,47,-38,50,-31,63,-29,61,-23,42,-20,34,-27,24,-18],Color("251727"))
	_shape([30,-37,44,-35,40,-30],RED if enemy else SOUL)
	_glow(Vector2(39,-33),11,Color(RED if enemy else SOUL,0.78))
	c.draw_line(Vector2(36,-35),Vector2(41,-34),Color("ffcf91" if enemy else "bcfff1"),2,true)
	_shape([43,-25,63,-24,54,-17+reach*4,42,-21],INK)
	for i in 2:
		_shape([0,0,5,0,2,7],BONE,0,Vector2(46+i*9,-25))
	_shape([61,-31,68,-30,65,-25,61,-26],INK)


func _bat(step: float, reach: float) -> void:
	for side in [-1,1]:
		var tip := -79-19*step
		var elbow := -93-10*step
		var lift := step*24
		_shape([side*6,-52,side*29,elbow,side*35,elbow-6,side*36,elbow+2,
			side*58,elbow+4,side*83,tip,side*69,tip+6,side*64,-44-lift,
			side*57,-51-lift,side*45,-49-lift,side*39,-32-lift,
			side*30,-43-lift*0.6,side*21,-41-lift*0.5,side*8,-29],Color("302241"),3)
		var joint := Vector2(side*32,elbow+5)
		for i in 3:
			var end := Vector2(side*(12+i*26),-33-i*6-lift)
			_shape([joint.x,joint.y,end.x,end.y-6,end.x-side*6,end.y-12],Color("614275"))
			_stroke([joint,end],Color("1a152d"),2)
		_stroke([Vector2(6*side,-51),joint,Vector2(side*55,elbow+6),Vector2(side*79,tip)],
			Color("917694"),2.4,1.3)
		_stroke([Vector2(side*4,-37),Vector2(side*13,-23),Vector2(side*19,-26)],Color("85668c"),2,1)
	_shape([-15,-55,0,-66,11,-54,9,-35,-9,-18,-6,-31,-19,-28],Color("191528"),3)
	var head := Vector2(12+reach*6,-54)
	_shape([-14,4,-19,-24,-6,-15,6,-14,13,-26,14,-6,20,1,12,11,1,14],Color("291d39"),3,head)
	_shape([-16,-19,-8,-12,-10,-5],Color("986794"),0,head)
	_shape([-6,2,17,1,10,11,2,9],INK,0,head)
	for i in 2:
		var eye := head+Vector2(-3+13*i,-4)
		_glow(eye,9,Color(SOUL,0.5))
		_shape([-4,-2,3,0,0,3],SOUL,0,eye)
		_shape([-1,9,3,9,1,16],BONE,0,eye)


func _giant(step: float, reach: float, enemy: bool) -> void:
	var bone := Color("68606a" if enemy else "d5d4bf")
	var shade := Color("382e41" if enemy else "72798a")
	var rim := Color("afa09a" if enemy else "fff7d8")
	for side in [-1,1]:
		var foot := Vector2(side*(23+step*10),-8+minf(0,step*side*10))
		_limb(Vector2(side*14,-42),foot,17,shade)
		_limb(foot,foot+Vector2(12,1),12,bone)
		_oval(foot+Vector2(3,-13),Vector2(11,9),bone,3)
	_shape([-39,-63,-33,-90,-18,-99,14,-98,44,-80,36,-43,15,-23,-17,-28],shade,5)
	for i in 4:
		var y := -77+i*12
		var r := 35-i*4
		_shape([-r,y,-r+12,y-4,4,y+6,r,y-3,r-3,y+5,5,y+16,-r+4,y+8],bone,2.6)
		_stroke([Vector2(-r+4,y+1),Vector2(1,y+9)],rim,1.9)
	if not enemy:
		_shape([-2,-48,6,-54,15,-48,10,-32,3,-34,-3,-40],INK,2)
		_shape([0,-46,5,-45,9,-49,12,-46,7,-35,1,-40],Color("6efbff"))
		_glow(Vector2(6,-42),13,Color("29defabb"))
	for side in [1,-1]:
		var shoulder := Vector2(side*36,-73+side*5)
		var elbow := shoulder+Vector2(side*14,27)
		var fist := Vector2(side*43+reach*(15 if side == 1 else 9),-19-reach*13)
		if enemy and side == 1:
			fist = Vector2(47+reach*12,-44+reach*10)
			_stroke([fist+Vector2(-9,22),fist+Vector2(12,-39)],Color("968174"),7,3)
			var hammer := fist+Vector2(12,-42+reach*6)
			_shape([-22,-18,16,-12,23,-19,24,14,12,10,-23,16,-18,6],shade,4,hammer)
			_shape([-17,-13,15,-8,19,-11,18,-3,-15,-6],bone,0,hammer)
			for j in [-1,1]:
				_stroke([hammer+Vector2(11*j,-14),hammer+Vector2(8*j,11)],rim,3)
		_limb(shoulder,elbow,18,shade)
		_limb(elbow,fist,20,bone)
		_shape([-20,1,-14,-17,3,-22,17,-13,21,6,10,16,-10,14],bone,4,shoulder)
		_shape([-17,-1,-11,-14,2,-19,14,-11,-5,-10],rim,0,shoulder)
		_shape([-14,4,4,11,15,1,11,12,2,15],shade,0,shoulder)
		_oval(fist,Vector2(16,12),shade,3)
		for j in 4:
			var knuckle := fist+Vector2(j*7-10,-3+absf(j-1.5)*2)
			_limb(knuckle,knuckle+Vector2(2,10),6,bone)
	if enemy:
		for i in 9:
			var link := Vector2(-41+i*9,-78+i*4+sin(i*0.35)*15)
			_oval(link,Vector2(7,5 if i%2 else 3),INK,2)
			_stroke([link+Vector2(-4,-2),link+Vector2(4,0)],Color("a89487"),2.5)
	var head := Vector2(20,-81)
	_shape([-21,-1,-19,-14,-8,-21,10,-19,21,-9,20,8,14,12,11,22,-6,18,-8,10,-18,6],bone,4,head)
	_shape([-16,-10,-5,-19,10,-17,-6,-13],rim,0,head)
	_shape([-14,-5,5,-1,19,-6,16,5,7,8,3,4,-6,8,-13,3],INK,0,head)
	for i in 2:
		var p := head+Vector2(-4+i*16,2)
		_glow(p,14,RED if enemy else SOUL)
		_shape([-4,-2,2,0,0,3],Color.WHITE,0,p)
	for i in 4:
		_limb(head+Vector2(i*5-4,13),head+Vector2(i*5-4,19),3,rim)


# Both casters expose a narrow rib cage and bony feet. Their hoods and
# implements have different negative spaces, even with the eye light removed.
func _mage(step: float, reach: float, enemy: bool) -> void:
	var cloth := Color("26182f" if enemy else "112e35")
	var fold := Color("54304d" if enemy else "215762")
	var rim := Color("af5870" if enemy else "70ac9f")
	var bone := Color("b4989a" if enemy else "efe6c7")
	var light := RED if enemy else SOUL
	for side in [-1,1]:
		var toe := Vector2(side*(10+step*9),minf(step*side,0)*8-4)
		_limb(Vector2(side*7,-31),toe,5,bone)
		_oval(toe+Vector2(4,0),Vector2(8,3),bone,2)
	var tail := -35-step*5
	_shape([-17,-69,-26,-52,tail,-13,tail+14,-21,-22,-6,-9,-16,-2,-8,6,-18,
		20,-9,14,-36,15,-62],cloth,3.7)
	_shape([-9,-48,tail+6,-19,-16,-26,-16,-16,-2,-33,2,-25,9,-17,8,-39],fold)
	_stroke([Vector2(-17,-42),Vector2(-7,-33),Vector2(8,-34)],INK,4)
	if enemy:
		_shape([-16,-75,-49,-81,-36,-65,-49,-48,-34,-52,-41,-30,-19,-43,2,-68],fold,3)
		_shape([-45,-78,-25,-67,-36,-59,-31,-67],rim)
	_stroke([Vector2(0,-69),Vector2(1,-41)],bone,5,2)
	for j in 3:
		var y := j*7-62
		_stroke([Vector2(-14+j,y),Vector2(3,y+5),Vector2(15-j,y+1)],bone,3.6,1.7)
	var palm := Vector2(-15+4*step,-34-5*reach)
	_limb(Vector2(-16,-61),Vector2(-24,-46),5,bone.darkened(0.2))
	_limb(Vector2(-24,-46),palm,4,bone)
	for i in 3:
		_stroke([palm+Vector2(i*3-3,0),palm+Vector2(i*3,5),palm+Vector2(i*3+4,6)],bone,2,1)
	# The necromancer wears a rounded cowl, the hostile mage a swept peak.
	if enemy:
		_shape([-31,-58,-26,-88,-43,-114,-19,-108,-4,-120,18,-109,31,-84,23,-62,3,-55],cloth,4)
		_shape([-36,-109,-13,-102,0,-116,16,-106,26,-90,9,-101,-12,-86,-25,-71,-18,-93],fold)
		_stroke([Vector2(-20,-104),Vector2(-5,-117),Vector2(16,-105)],rim,2)
	else:
		_shape([-32,-58,-25,-76,-25,-95,-16,-108,0,-116,17,-111,28,-96,
			28,-81,20,-63,6,-58],cloth,4)
		_shape([-28,-65,-21,-92,-14,-105,1,-112,15,-107,23,-99,3,-101,-13,-85],fold)
		_stroke([Vector2(-22,-95),Vector2(-14,-106),Vector2(1,-113),Vector2(14,-109)],rim,2.5)
	_shape([-16,-73,-11,-92,9,-104,23,-97,28,-82,19,-66,3,-59],INK,2)
	_shape([-8,-86,7,-98,20,-94,23,-80,18,-77,17,-69,4,-69,1,-75,-7,-78],bone,1.7)
	_shape([-9,-89,8,-85,24,-91,22,-81,15,-79,11,-82,5,-78,-5,-80],INK)
	_shape([9,-79,12,-75,7,-75],INK)
	for x in [6,11,15]:
		_stroke([Vector2(x,-73),Vector2(x,-68)],INK,1.5)
	for x in [1,18]:
		var eye := Vector2(x,-84)
		_glow(eye,12,Color(light,0.67))
		_shape([-4,-3,3,-1,2,2,-2,2],light,0,eye)
		c.draw_circle(eye,1.2,Color.WHITE)
	_stroke([Vector2(-19,-73),Vector2(-12,-92),Vector2(9,-104),Vector2(23,-97)],rim,2.4)
	_shape([-27,-70,-10,-69,4,-62,23,-66,14,-58,0,-55,-18,-60],fold,2.5)
	_stroke([Vector2(-22,-68),Vector2(2,-60),Vector2(19,-64)],rim,1.8)
	var hand := Vector2(37+10*reach,-47-4*step-8*reach)
	_limb(Vector2(14,-56),Vector2(21,-40),5,bone)
	_limb(Vector2(21,-40),hand,5,bone)
	var head := Vector2(hand.x+7+9*reach,-95+step*3+reach*5)
	var shaft := Color("916562") if enemy else bone
	_stroke([Vector2(31+reach*4,-4-absf(step)*4),hand,head+Vector2(-4,13),head],shaft,5,2.2)
	if enemy:
		_shape([0,16,-15,3,-19,-17,-8,-3,0,3,9,-4,18,-19,16,3],fold,3,head)
		_shape([-17,-13,-7,2,0,7,13,-5,9,4,0,11,-11,3],rim,0,head)
		_glow(head+Vector2(0,-8),20,Color("ff102bc0"))
		_shape([-9,-6,-8,-15,-4,-11,2,-26,4,-15,9,-18,8,-7,0,1],RED,0,head)
		_shape([-4,-6,1,-16,4,-7,0,-2],Color("fff3af"),0,head)
	else:
		_stroke([head+Vector2(-1,4),head+Vector2(-3,-14),head+Vector2(5,-20),head+Vector2(21,-17),
			head+Vector2(23,-11)],bone,4,2.1)
		var lamp := head+Vector2(21-step*4-reach*6,4)
		_stroke([head+Vector2(23,-12),lamp],Color("ebba71"),2,1)
		_shape([-10,-4,0,-11,10,-4,7,10,0,15,-7,10],Color("685538"),2.3,lamp)
		_shape([-7,-3,7,-3,5,9,-5,9],Color("19856d"),0,lamp)
		_glow(lamp,18,Color("42ffa8c0"))
		_shape([-4,3,1,-5,4,5,0,9,-3,7],Color("e4ff9b"),0,lamp)
		for y in [-5,10]:
			_stroke([lamp+Vector2(-9,y),lamp+Vector2(9,y)],Color("ffd482"),2.5,0.8)
	_oval(hand,Vector2(5,6),bone,2.3)
	for i in [-2,2]:
		_stroke([hand+Vector2(-1,i),hand+Vector2(5,i+1)],INK,1.3)


# Taper and fade each strip independently so the spirit trails part in motion.
func _veil(start: Vector2, bend: Vector2, tip: Vector2, width: float, tint: Color) -> void:
	var prev := start
	var across := (bend-start).orthogonal().normalized()*width
	for i in range(1,15):
		var t := i/14.0
		var a := start.lerp(bend,t)
		var b := bend.lerp(tip,t)
		var p := a.lerp(b,t)
		var edge := (b-a).orthogonal().normalized()*width*(1.0-0.97*t)
		var top := Color(tint,1.0-pow((i-1)/14.0,2.3))
		var bottom := Color(tint,1.0-pow(t,2.3))
		c.draw_primitive([prev-across,prev+across,p+edge,p-edge],[top,top,bottom,bottom],[])
		prev = p
		across = edge


func _wraith(step: float, reach: float, enemy: bool) -> void:
	var dark := Color("231323" if enemy else "113442")
	var fold := Color("621f37" if enemy else "176174")
	var rim := Color("c23a48" if enemy else "68d7d8")
	var light := Color("ff3935" if enemy else "77fff5")
	var bone := Color("b89699" if enemy else "b6e5e1")
	var drift := step*7
	_glow(Vector2(-14,-41),39,Color(rim,0.46))
	_veil(Vector2(-19,-57),Vector2(-27,-22+drift),Vector2(-58,-23-drift),12,fold)
	_veil(Vector2(-1,-58),Vector2(7,-14),Vector2(-54+drift,-10),17,dark)
	_veil(Vector2(-5,-52),Vector2(-3+drift,-20),Vector2(-52,-16+drift),7,rim)
	_veil(Vector2(4,-47),Vector2(9+drift,-22),Vector2(-19,-4),6,fold)
	_veil(Vector2(-32,-42+drift),Vector2(-44,-20),Vector2(-64,-34+drift),3,rim)
	_shape([-49,-38+drift,-31,-64,-16,-78,14,-77,19,-56,0,-29,-3,-43,-18,-32,
		-24,-46,-40,-31+drift,-35,-46],dark,3.3)
	_shape([-45,-42+drift,-27,-63,3,-70,-18,-54,-24,-41,-24,-50],fold)
	_shape([-26,-54,-5,-65,19,-66,4,-46,-6,-40,-4,-51,-16,-42,-13,-53],fold)
	for j in 3:
		var x := -11+4*j
		var y := -63+6*j
		_stroke([Vector2(x,y),Vector2(3,y+5),Vector2(12-j*2,y+2)],bone,2.7,1.3)
	if enemy:
		# A jagged mantle, split spines and a long, open screaming jaw.
		_shape([-28,-57,-64,-58+drift,-48,-69,-66,-86+drift,-24,-80,-41,-102,
			-9,-90,12,-107,33,-93,29,-73,12,-61],dark,4)
		_shape([-58,-82+drift,-20,-74,-32,-94,-4,-87,-19,-65,-43,-64,-33,-70],fold)
		_shape([-51,-80,-29,-76,-18,-68],rim)
	else:
		_shape([-54,-76+drift,-30,-79,-12,-95,12,-101,29,-91,34,-76,18,-60,
			-7,-60,-29,-66,-46,-54,-38,-68],dark,3.4)
		_shape([-47,-74+drift,-23,-77,-11,-92,11,-97,23,-90,4,-88,-15,-74,-33,-65],fold)
		_stroke([Vector2(-27,-77),Vector2(-11,-93),Vector2(11,-98),Vector2(22,-92)],rim,2.3)
	_shape([-6,-78,4,-90,19,-94,30,-86,32,-72,26,-70,24,-59,18,-64,13,-61,6,-70],bone,2.7)
	_shape([-3,-85,16,-80,31,-87,32,-76,24,-74,19,-77,12,-73,3,-75],INK)
	_shape([10,-71,24,-72,22,-57,17,-54,13,-62] if enemy else [11,-71,24,-71,19,-64],INK)
	for x in [9,26]:
		var eye := Vector2(x,-79)
		_glow(eye,14,Color(light,0.62))
		_shape([-5,-3,4,-2,2,2,-2,2],light,0,eye)
		c.draw_circle(eye,1,Color.WHITE)
	for side in [-1,1]:
		var wrist := Vector2(35-side*2+reach*16,-48+side*14+step*4-reach*6)
		var elbow := Vector2(16+reach*8-side*6,-39+side*10+step*3)
		_limb(Vector2(-2,-57),elbow,4.5,bone.darkened(0.27))
		_limb(elbow,wrist,4,bone.darkened(0.16))
		_shape([-9,-5,4,-9,9,0,1,6,-8,4],dark,2,wrist)
		_glow(wrist,16,Color(light,0.45))
		for j in 3:
			var p := wrist+Vector2(3+j*2,-6+j*6)
			var length: int = 22-j*3+side*3
			var bend: float = -6+j*2+side*2
			_shape([-4,-1,7,bend,length,bend+1,length+4,10-j*2,length-3,bend+5,
				9,bend+4,0,4],light,1.7,p)
			_shape([0,-1,8,bend+1,length-1,bend+2,8,bend+3],Color("ffb78c") if enemy else Color.WHITE,0,p)



# New attack strips run from anticipation to follow-through. The five sampled
# poses are addressed in chronological order, independently of the gait cycle.
func _strike_frame(reach: float) -> int:
	return clampi(roundi(reach/0.23),0,5)


func _alpha(step: float, reach: float) -> void:
	var phase := _strike_frame(reach)
	var lunge: float = [0,-0.42,0.18,1,0.89,0.3][phase]
	var gape: float = [0.18,0.42,0.85,1,0,0.12][phase]
	var hide := Color("352036")
	var mane := Color("853544")
	var rim := Color("d3695f")
	var ivory := Color("eddfbe")
	var tail := step*9+6*lunge
	_shape([-32,-58,-51,-60,-70,-78+tail,-68,-68+tail,-84,-73+tail,-78,-51+tail,
		-65,-35+tail,-66,-43+tail,-50,-34,-16,-39],hide,4)
	_shape([-76,-64+tail,-57,-52,-38,-52,-57,-42,-66,-52+tail,-65,-46+tail],mane)
	for layer in [-1,1]:
		for side in [-1,1]:
			var stride: float = side*layer*step
			var hip := Vector2(side*27,-40)
			var paw := Vector2(side*(36+layer*10+lunge*14)+stride*14,-5+minf(0,stride)*12-absf(lunge)*6)
			var knee := hip.lerp(paw,0.48)+Vector2(-9*side,-1)
			var hock := knee.lerp(paw,0.57)+Vector2(-8,0)
			var coat := mane if layer == 1 else hide
			_stroke([hip,knee,hock,paw],coat,10,3)
			_oval(paw,Vector2(9,4),coat,2.6)
			for k in 3:
				_shape([0,-2,4,-2,7,2,0,1],ivory,1,paw+Vector2(3*k,1))
	_shape([-49,-35,-45,-56,-29,-66,2,-70,19,-76,37,-63,38,-31,23,-21,-9,-35,-27,-27,-40,-20],hide,4)
	_shape([-44,-50,-32,-62,12,-66,24,-48,-8,-47,-28,-52,-44,-36],mane)
	for j in 4:
		var root := Vector2(-34+j*13,-59-j*4)
		_shape([-5,6,-15,-11,1,-6,8,8],Color("be998a"),2,root)
		_shape([-13,-10,-1,-5,3,3],ivory,0,root)
	# The notched ivory crescent is hollow against the sky, even in silhouette.
	var crest := Vector2(-15,-8)
	_shape([-20,-100,-22,-88,-15,-80,-8,-78,3,-82,9,-94,6,-105,16,-96,17,-85,
		14,-77,17,-74,7,-73,-4,-65,-19,-69,-29,-82,-28,-93],ivory,3,crest)
	_shape([-25,-92,-22,-79,-12,-73,6,-76,-4,-68,-18,-71,-27,-83],Color("a88c83"),0,crest)
	_glow(crest+Vector2(-7,-76),13,Color("ff214ab0"))
	_shape([-12,-75,-7,-85,-3,-75,-7,-69],RED,1.5,crest)
	var head := Vector2(38+12*lunge,-56-7*gape+6*lunge)
	_shape([-27,-13,-37,-32,-12,-20,-6,-34,8,-19,20,-26,17,-8,27,3,39,6,35,17,
		10,19,-6,16,-19,33,-22,20,-42,28,-34,14,-55,14,-37,-2,-52,-12],mane,4,head)
	_shape([-37,-8,-9,-17,-4,-27,3,-14,-12,-10,-28,2,-22,-6],rim,0,head)
	for j in 3:
		var a := head+Vector2(-23-j*4,j*12-9)
		_shape([5,1,-14,1,-27,8,-17,-6,0,-8],Color("ae8c80"),2,a)
		_shape([-24,6,-16,-5,-3,-6],ivory,0,a)
	_shape([-14,-6,3,-2,16,-8,25,3,39,6,33,15,5,13,-15,24,-7,10,-26,12],Color("23172a"),0,head)
	var drop := 9*gape
	_shape([1,11,36,9,30,20+drop,12,17+drop],INK,2,head)
	_shape([5,14,24,18+drop,13,16+drop],RED,0,head)
	_stroke([head+Vector2(7,16),head+Vector2(19,21+drop),head+Vector2(32,19+drop)],mane,5,2)
	_shape([18,20+drop,26,14+drop,28,20+drop],ivory,1,head)
	for i in 4:
		var p := head+Vector2(12+i*6,10)
		_shape([0,0,5,0,3,6+(i%2)*5],ivory,1,p)
		if i%2:
			var drip := 14+drop+(i-1)*2
			_stroke([p+Vector2(3,9+drop),p+Vector2(3,drip)],RED,1)
			_oval(p+Vector2(3,drip+2),Vector2(1.4,2),RED)
	_shape([31,4,40,5,36,11,31,9],INK,0,head)
	for i in 2:
		var eye := head+Vector2(5+13*i,1-i*2)
		_glow(eye,12,Color("ff0525db"))
		_shape([-8+4*i,-4,5,-1,2,3,-2,3],RED,0,eye)
		_stroke([eye+Vector2(-2,-1),eye+Vector2(2,0)],Color("fffbbf"),1.9)


func _brood(step: float, reach: float) -> void:
	var phase := _strike_frame(reach)
	var rear: float = [0,0.48,1,0.95,0.5,0.16][phase]
	var venom := Color("adff40")
	var shade := Color("21152f")
	var chitin := Color("604068")
	var rim := Color("ae78a5")
	var abdomen := Vector2(-22,-69+step*2+rear*4)
	_oval(abdomen,Vector2(47,42),shade,4)
	_oval(abdomen+Vector2(-2,-5),Vector2(41,35),chitin)
	_oval(abdomen+Vector2(-4,-5),Vector2(36,31),Color("165044"),2.4)
	_glow(abdomen+Vector2(-8,-7),37,Color("7bdc3488"))
	for i in range(-2,3):
		var p := abdomen+Vector2(i*13-5,absf(i)*5-5)
		_shape([-6,-16,0,-7,6,-16,4,3,0,14,-5,5],Color("538c45"),1.8,p)
		_shape([-3,-7,0,-4,3,-8,1,3,-1,6],venom,0,p)
		_oval(p+Vector2(-2,-18),Vector2(2.3,3),venom)
	_stroke([abdomen+Vector2(-38,-16),abdomen+Vector2(-27,-30),abdomen+Vector2(-11,-37),
		abdomen+Vector2(2,-37)],rim,2.4)
	_oval(Vector2(7,-43),Vector2(40,24),shade,4)
	for i in 8:
		var side := -1 if i%2 == 0 else 1
		var idx := floori(i/2.0)
		var front := rear if side == 1 and idx >= 2 else 0.0
		var gait := step*(1 if idx%2 else -1)*side
		var base := Vector2(6+side*12,-44+idx*3)
		var knee := Vector2(side*(63-11*idx)+gait*4,-76+idx*9-front*44)
		var ankle := Vector2(side*(76-11*idx)+gait*3+front*17,-43+idx*5-front*59)
		var tip := Vector2(side*(83-16*idx)+gait*4+front*35,-1+minf(gait,0)*14-front*63)
		var shell := chitin if idx >= 2 else Color("38273f")
		_stroke([base,knee,ankle],shell,8,3)
		_stroke([knee+Vector2(0,-2),ankle],rim,1.8)
		_shape([-6,0,side*3,-14,6,2,0,8],shell,2,knee)
		_shape([-side*5,-8,side*10,-13,side*5,-1,tip.x-ankle.x,tip.y-ankle.y],
			shade,2.5,ankle)
		_stroke([ankle,tip],rim,1.5)
		if i in [0,5,7]:
			var silk := ankle+Vector2(side*7,0)
			_stroke([silk,silk+Vector2(0,17+gait*3)],Color("c0f3a0"),1)
			_oval(silk+Vector2(0,20+gait*3),Vector2(2,3),venom,1)
	var face := Vector2(27+rear*7,-36-rear*23)
	_oval(face,Vector2(29,22),chitin,4)
	_shape([-26,-7,-12,-16,3,-9,20,-16,29,-1,20,10,1,16,-18,10],shade,2,face)
	for side in [-1,1]:
		for j in 3:
			var eye := face+Vector2(4+side*(7+j*5),4-j*7)
			_glow(eye,10,Color("ff0036ad"))
			_oval(eye,Vector2(4-j,4.6-j),RED,1)
			c.draw_circle(eye,1.2,Color("ffe8a4"))
		var fang := face+Vector2(side*13+5,13)
		_shape([-side*4,0,side*6,-5,side*9,9,-side*3,20,side,9],venom,2.1,fang)
	if phase in [3,4]:
		for j in range(-1,2):
			var a := face+Vector2(16,11)
			var b := Vector2(88-absf(j)*5,face.y+9+j*13+phase)
			_stroke([a,a.lerp(b,0.6)+Vector2(0,-3),b],Color("ddffc4"),1.6)
			_oval(b,Vector2(3,2.4),venom)


func _maul(p: Vector2, angle: float, steel: Color, rim: Color) -> void:
	var axis := Vector2.UP.rotated(angle)
	var across := axis.orthogonal()
	var center := p+axis*29
	_stroke([p-axis*15,center],Color("915d50"),6,2.4)
	for side in [-1,1]:
		var a: Vector2 = center+across*side*18
		var b: Vector2 = center+across*side*11
		c.draw_colored_polygon([a-axis*13,b-axis*10,b+axis*10,a+axis*13],rim)
		_stroke([a-axis*13,a+axis*13],steel,5,2)
		_stroke([a-axis*10,a+axis*9],rim,1.7)
	_stroke([center-across*13,center+across*13],steel,21,2)
	_stroke([center-across*12+axis*8,center+across*12+axis*8],rim,2)
	for i in [-1,1]:
		_stroke([center+across*9*i-axis*9,center+across*9*i+axis*8],Color("718ca0"),3,1)
	_shape([-5,0,0,-7,5,0,0,7],RED,1.5,center)
	_stroke([center-Vector2(0,3),center+Vector2(0,3)],Color("ffcf71"),1.8)


func _colossus(step: float, reach: float) -> void:
	var iron := Color("263248")
	var steel := Color("506480")
	var rim := Color("b0c7d1")
	var coal := Color("1c1a29")
	var lava := Color("ff4926")
	var phase := _strike_frame(reach)
	var lift: float = [0,0.57,1,0.44,0,0][phase]
	var crush: float = [0,0,0,0.47,1,0.34][phase]
	for side in [-1,1]:
		var foot := Vector2(side*(18+step*8),-5+minf(step*side,0)*10)
		_limb(Vector2(side*13,-52),foot+Vector2(0,-12),18,coal)
		_shape([-13,-26,9,-31,12,-12,17,-7,18,3,-15,3],iron,3,foot)
		_shape([-11,-23,8,-28,9,-21,-9,-16],steel,0,foot)
		_stroke([foot+Vector2(-10,-23),foot+Vector2(7,-27)],rim,2)
		_shape([-11,-5,8,-11,16,-6,16,-3,-12,0],steel,1.7,foot)
	var body := Vector2(6*crush,8*crush-3*lift)
	_shape([-34,-87,-15,-104,20,-104,35,-80,23,-38,10,-28,-17,-31,-31,-52],coal,5,body)
	for i in 3:
		var y := -62+i*10
		_shape([-23,y,-2,y+6,24,y,21,y+10,0,y+17,-19,y+12],steel,2.8,body)
		_shape([-21,y+4,0,y+10,21,y+4,18,y+10,0,y+15,-18,y+10],iron,0,body)
	var core := body+Vector2(2,-68)
	_oval(core,Vector2(22,22),iron,3.5)
	_oval(core,Vector2(16,17),Color("591823"),2.5)
	_glow(core,24,Color("ff3605c9"))
	for i in range(-1,2):
		var v := core+Vector2(8*i,0)
		var h := 16-absf(i)*5
		_shape([-3,-h,3,-h,2,0,4,h*0.56,0,h,-4,1],lava,1.7,v)
		_shape([0,-h+2,1,2,0,h-2,-2,0],Color("ffdb76"),0,v)
	var head := body+Vector2(4,-102)
	_shape([-19,8,-16,-11,-6,-19,11,-16,18,-6,15,11,5,19,-10,16],steel,4,head)
	_shape([-16,-7,-6,-16,10,-13,13,-9,-4,-11],rim,0,head)
	_shape([-16,-6,3,-1,17,-5,14,9,5,15,-11,9],INK,0,head)
	_stroke([head+Vector2(-9,-2),head+Vector2(3,3),head+Vector2(13,-2)],lava,3)
	for j in 4:
		_stroke([head+Vector2(-5+5*j,6),head+Vector2(-4+5*j,12)],steel,2.5)
	for side in [-1,1]:
		var shoulder := body+Vector2(side*33,-84)
		var fist := Vector2(side*(42+lift*9-crush*12)+crush*8,-36-lift*49+crush*3+side*step*4)
		var elbow := shoulder.lerp(fist,0.54)+Vector2(side*8,13*lift)
		_limb(shoulder,elbow,17,iron)
		_limb(elbow,fist,18,steel)
		_shape([-22,-13,-11,-24,-10,-33,-3,-26,12,-22,22,-9,18,9,0,21,-19,8],iron,4,shoulder)
		_shape([-20,-12,-9,-21,10,-19,19,-9,0,-4],steel,0,shoulder)
		_stroke([shoulder+Vector2(-17,-13),shoulder+Vector2(-9,-21),shoulder+Vector2(11,-18)],rim,2)
		_shape([-16,-6,0,0,16,-6,13,6,0,16,-13,6],steel,2,shoulder)
		for j in range(-1,2):
			_oval(shoulder+Vector2(j*12,6-absf(j)*8),Vector2(2.3,2.3),rim,1.3)
		var angle: float = side*(1.15-lift*1.09+0.82*crush)
		_maul(fist,angle,iron,rim)
		_oval(fist,Vector2(12,10),iron,2.7)
		for j in range(-1,2):
			var finger := fist+Vector2(j*6,-5+absf(j)*2)
			_stroke([finger,finger+Vector2(1,9)],steel,4,1.2)


func _lich(step: float, reach: float) -> void:
	var cloth := Color("231637")
	var silk := Color("583977")
	var trim := Color("b990c9")
	var bone := Color("d6e3cd")
	var soul := Color("94ffae")
	var chant: float = [0,0.24,0.74,1,0.81,0.35][_strike_frame(reach)]
	var turn := step*0.14+chant*0.64
	var halo := Vector2(-3,-86)
	for i in 2:
		var r := 30+i*9
		c.draw_arc(halo,r,0,TAU,72,INK,3.7,true)
		c.draw_arc(halo,r,0,TAU,72,Color("81e5f9"),1.4,true)
		for j in 12:
			var d := Vector2.from_angle(j*TAU/12+turn*(1-i*2))
			var p := halo+d*r
			_stroke([p-d*4,p+d*3,p+d.orthogonal()*3],ICE,1.5)
	# Split, tapering hem lifts off the ground. The tattered train lags the staff.
	var drift := step*5-chant*4
	_veil(Vector2(-17,-60),Vector2(-23,-21),Vector2(-47+drift,-12),13,silk)
	_veil(Vector2(-7,-54),Vector2(10,-17),Vector2(-22+drift,-6),9,Color("62cfa9"))
	_shape([-32,-72,-28,-47,-51,-25+drift,-29,-31,-37,-12,-17,-25,-10,-11,0,-24,18,-10,
		15,-32,30,-25,19,-58,19,-76],cloth,3.5)
	_shape([-24,-52,-39,-32,-23,-42,-29,-21,-8,-40,-1,-59],silk)
	_shape([3,-58,9,-30,15,-18,13,-40,24,-32,16,-60],silk)
	_stroke([Vector2(-17,-58),Vector2(-10,-34),Vector2(-18,-23)],trim,2)
	_shape([-41,-81,-17,-75,1,-67,30,-80,21,-56,3,-43,-24,-53],silk,3)
	_stroke([Vector2(-35,-76),Vector2(-15,-69),Vector2(-4,-55),Vector2(24,-72)],trim,2)
	for i in 3:
		var y := -62+i*6
		_stroke([Vector2(-11+i,y),Vector2(3,y+6),Vector2(15-i,y)],bone,3,1.6)
	_shape([-10,-43,1,-50,9,-44,4,-22,-2,-13],silk,2)
	_shape([-6,-42,0,-47,4,-42,-1,-30],soul)
	_shape([-20,-78,-15,-96,0,-104,13,-100,20,-88,18,-78,14,-75,12,-64,-3,-66,-7,-75],bone,3.5)
	_shape([-15,-92,0,-100,12,-97,-3,-94,-16,-80],Color("8a9eaa"))
	_shape([-15,-88,4,-83,18,-89,16,-79,10,-77,4,-81,-2,-76,-12,-79],INK)
	_shape([4,-78,7,-74,1,-74],INK)
	for j in 4:
		_stroke([Vector2(j*4,-71),Vector2(j*4,-65)],INK,1.8)
	for i in 2:
		var eye := Vector2(-5+16*i,-82)
		_glow(eye,14,Color("50ff9ccb"))
		_shape([-4,-2,5,-1,0,3],Color.WHITE,0,eye)
	var crown := Vector2(-1,-110+step*1.6)
	_shape([-20,-12,-10,-4,-7,-10,-4,-5,1,-18,7,-6,11,-12,13,-5,20,-11,15,5,0,2,-14,6],bone,2,crown)
	_shape([-5,-3,1,-9,5,-3,1,4],soul,1.6,crown)
	var palm := Vector2(-32,-48-chant*15)
	_limb(Vector2(-21,-62),palm,5,bone)
	for j in 3:
		var a := palm+Vector2(j*3-5,0)
		_stroke([a,a+Vector2(-4,7),a+Vector2(-9,4)],bone,2,1)
	var hand := Vector2(36+chant*7,-50-chant*29+step*2)
	_limb(Vector2(16,-60),Vector2(25,-46-chant*21),6,silk)
	_limb(Vector2(25,-46-chant*21),hand,5,bone)
	var staff := hand+Vector2(8-chant*6,-36+chant*6)
	_stroke([hand+Vector2(-6,41),hand,staff],trim,5,2.3)
	_shape([-17,-13,-7,-3,0,-20,7,-4,17,-14,13,5,0,23,-12,5],silk,2.6,staff)
	_stroke([staff+Vector2(-14,-9),staff+Vector2(0,12),staff+Vector2(14,-10)],bone,2)
	for j in 2:
		var p := staff+Vector2(0,-7+j*17)
		var light := soul if j == 0 else RED
		_glow(p,15+chant*3,Color(light,0.76))
		_shape([-6,0,0,-9,6,0,0,9],light,1.7,p)
		_shape([-3,0,0,-6,1,1,0,4],Color.WHITE,0,p)
	_oval(hand,Vector2(5,6),bone,1.7)


func _monarch(step: float, reach: float) -> void:
	var blood := Color("7f122d")
	var brass := Color("bc8b6c")
	var steel := Color("342739")
	var drift := step*5
	# Ragged train, fur mantle and ribs of a long reliquary.
	_shape([-21,-84,-44,-74,-55,-58,-72,-56+drift,-61,-48,-74,-32,-56,-38,
		-70,-13+drift,-47,-20,-59,1,-31,-9,-23,-2,4,-19,32,-8,21,-63],Color("230e21"),4)
	_shape([-20,-82,-48,-68,-65,-55,-48,-59,-71,-19,-44,-42,-50,-23,-26,-47],blood)
	_shape([-18,-66,-32,-30,-46,-5,-31,-14,-15,-4,0,-10,18,-2,26,-10,42,-5,26,-44,21,-68],steel,4)
	_shape([-19,-60,-24,-30,-36,-12,-21,-19,-18,-10,-6,-41,-4,-56],blood)
	_shape([9,-41,23,-13,31,-11,23,-41],Color("591529"))
	for i in 4:
		var y := -65+i*8
		_shape([-19,y,-4,y+6,19,y,15,y+6,-3,y+12,-15,y+7],brass,2)
	_shape([-10,-43,0,-47,13,-44,8,-28,2,-9,-5,-26],blood,2)
	_shape([-5,-42,1,-46,7,-40,2,-29],RED)
	for side in [-1,1]:
		var p := Vector2(side*23,-67)
		_shape([-19,5,-18,-16,-8,-9,1,-19,9,-11,15,-17,20,8,6,3,1,10,-10,6,-16,12],steel,3,p)
		_stroke([p+Vector2(-16,5),p+Vector2(-8,1),p+Vector2(3,6),p+Vector2(15,0)],brass,2)
	_limb(Vector2(-27,-60),Vector2(-32,-37),8,steel)
	for i in 4:
		_stroke([Vector2(-33+i*3,-38),Vector2(-39+i*4,-30),Vector2(-39+i*3,-24)],BONE,2.3,1)
	# Blade sweeps from upright through a diagonal arc on impact.
	var grip := Vector2(39-reach*4,-44+reach*10-step*5)
	_limb(Vector2(25,-55),grip,10,steel)
	var axis := Vector2.UP.rotated(0.34+reach*1.57+step*0.31)
	var cross := axis.orthogonal()
	_stroke([grip-axis*17,grip+axis*13],brass,5,2)
	var guard := grip+axis*11
	var tip := guard+axis*(63-16*reach)
	_stroke([guard+cross*17+axis*6,guard,guard-cross*17+axis*6],brass,4,2)
	var blade := PackedVector2Array([guard,guard+cross*11+axis*7,guard+cross*7+axis*19,
		tip,guard-cross*7+axis*19,guard-cross*11+axis*7])
	c.draw_colored_polygon(blade,BONE)
	blade.append(guard)
	c.draw_polyline(blade,INK,2.8,true)
	c.draw_colored_polygon([guard,guard+cross*8+axis*7,guard+cross*6+axis*19,tip],Color("99817c"))
	_stroke([guard,tip-axis*14],blood,3)
	for i in 3:
		var tooth := guard+axis*(11+i*8)
		c.draw_colored_polygon([tooth-cross*5,tooth-cross*(14-i*2)+axis*6,tooth-cross*5+axis*10],BONE)
	_oval(guard,Vector2(4,4),RED,1.6)
	for i in 3:
		_stroke([grip+axis*(i*4-4)-cross*4,grip+axis*(i*4-4)+cross*4],BONE,2.6,1)
	_shape([-18,-85,-13,-94,0,-99,16,-95,23,-85,21,-74,16,-71,13,-57,-3,-59,-6,-70,-15,-73],Color("dbcaaf"),3)
	_shape([-15,-83,-6,-91,8,-94,19,-87,-3,-88,-9,-76],Color("fff2cf"))
	_shape([-13,-85,6,-80,22,-86,18,-74,10,-72,6,-76,-2,-72,-11,-75],INK)
	_shape([5,-71,9,-66,2,-66],INK)
	for i in 5:
		_stroke([Vector2(-3+i*4,-65),Vector2(-3+i*4,-58)],INK,1.7)
	for x in [-3,15]:
		_glow(Vector2(x,-78),17,Color("ff0307e0"))
		_shape([-6,-1,-11,-8,-1,-4,3,-7,3,0,0,3],RED,0,Vector2(x,-78))
		_stroke([Vector2(x-3,-79),Vector2(x+1,-77)],Color("fff5ab"),2)
	# Broken crown floats clear of the skull.
	for i in range(-2,3):
		var p := Vector2(3+i*10,-108-absf(i)*1.7+drift*0.25)
		var h := 14 if i == 0 else (8 if absi(i) == 1 else 11)
		_shape([-4,-3,i*3,-h,4,-3,3,4,-3,3],brass,1.7,p)
		_shape([-3,-3,i*3,-h+2,0,1],BONE,0,p)
		_oval(p,Vector2(1.8,2.6),RED)


static func prepare_body(u: Dictionary) -> void:
	u.row = _row(u.kind,u.enemy)
	u.mounts = _mounts(u.row,u.organs)
	u.height = HEIGHT[u.row]
	if u.kind == "boss_monarch" and u.get("enraged",false):
		u.height *= 1.08
	u.part = _region(u.kind,u.enemy,u.get("enraged",false))


static func prepare(u: Dictionary, bars: Array) -> void:
	prepare_body(u)
	var height: float = u.height
	if u.kind in ["wraith","enemy_wraith","bat","boss_crypt_lich"]:
		height *= 1.18
	if not u.mounts.is_empty():
		height = maxf(height,-_frame(u.kind,u.mounts,u.part).position.y*u.height)
	var width := _bar_width(u)+6
	var box := Rect2(u.feet-Vector2(width/2,height+12),Vector2(width,10))
	# Each retry moves above at least one occupied interval.
	for i in bars.size():
		var top := box.position.y
		for other: Rect2 in bars:
			if box.intersects(other):
				box.position.y = other.position.y-box.size.y
		if box.position.y == top:
			break
	u.bar = box.position+Vector2(width/2,2)
	bars.append(box)


func reset() -> void:
	motion.clear()
	opacity.clear()
	hovered = -1
	inspected = -1
	paused = false


func wants_bar(u: Dictionary) -> bool:
	if paused or u.is_boss or bar_mode == "always" or u.uid in [inspected,hovered]:
		return true
	return bar_mode == "smart" and (u.hp < u.current_max_hp or u.current_max_hp < u.initial_max_hp
		or u.hp < 0.45*u.initial_max_hp)


func seed_motion(uid: int, feet: Vector2, distance: float, dir: Vector2, clock: float, weight := 1.0) -> void:
	motion[uid] = {"last":feet,"distance":distance,"weight":weight,"dir":dir,"last_step":clock}


func update_motion(units: Array, tick: int, delta: float, fx, view := Rect2(), defer_pose := false) -> void:
	# The visible path is sampled once per visual tick, in unzoomed pixels.
	# Multiple simulation updates between frames cannot advance a foot twice.
	var next := {}
	var alphas := {}
	var clip := view.has_area()
	var near := view.grow(165)
	var bosses := view.grow(265)
	for u in units:
		var id: int = u.uid
		var state: Dictionary = motion[id] if motion.has(id) else {"last":u.feet,"distance":0.0,"weight":0.0,
			"dir":Vector2.LEFT if u.enemy else Vector2.RIGHT,"last_step":-1.0}
		if not paused and delta > 0:
			var step: Vector2 = u.feet-state.last
			var distance := step.length()
			var in_melee: bool = u.get("visual_engaged",false)
			var attacking: bool = fx.attack.has(id)
			var contact := in_melee or attacking
			# delta and the FX clock are both in simulation seconds. A distant
			# target must not turn subpixel travel into combat foot shuffling.
			var speed_px := distance/maxf(delta,.0001)
			var snap := distance > maxf(48.,float(u.get("speed",60.))*2.5*maxf(delta,.05))
			var moving := not snap and distance > .0005 and speed_px >= (18. if contact else 4.)
			if snap:
				# A new slot contributes no phantom stride. Preserve the gait
				# through a hitch, including the gate's first seeded frame.
				if state.weight > 0. and fx.clock-delta-state.last_step <= .085:
					state.last_step = fx.clock
			elif moving:
				state.dir = step.normalized()
				state.distance += distance
				state.last_step = fx.clock
			elif not contact and distance > .0005 and fx.clock-state.last_step <= .085:
				# Count the end of a stride while easing to a stop. Tiny slot
				# corrections alone cannot renew the grace period or turn us.
				state.distance += distance
			if distance > .0005:
				state.last = u.feet
			var walking: bool = fx.clock-state.last_step <= .085 and tick >= u.root_until
			if contact and speed_px < 18.:
				walking = false
			state.walking = walking
			var rate := 11.0 if walking else (16.0 if contact else 8.0)
			# A fast step out of contact may already cover half a foot length
			# in the first sample. Let the legs catch up proportionally.
			var blend := maxf(delta*rate,distance/(.15*u.height)) if moving and walking else delta*rate
			state.weight = move_toward(state.weight,float(walking),blend)
		next[id] = state
		var target := float(wants_bar(u))
		alphas[id] = target if paused or u.is_boss else move_toward(opacity.get(id,target),target,delta*8)
		if clip and (defer_pose or not (bosses if u.is_boss else near).has_point(u.feet)):
			# Keep the live direction available to travelling FX. Camera-only
			# redraws and departures can resolve the full pose without a step.
			u.pose = {"facing":u.facing_hint,"deferred":true}
		else:
			_pose(u,tick,state,fx)
	motion = next
	opacity = alphas


func _pose(u: Dictionary, tick: int, state: Dictionary, fx) -> void:
	u.pose = pose_for(u,tick,state,fx,visual_variants)
	if u.get("mounts",NO_GRAFTS):
		u.pose.mounts = u.mounts
	if u.pose.has("variants"):
		u.pose.variant_revision = _variant_revision


func resolve_pose(u: Dictionary, tick: int, fx) -> void:
	if u.pose.has("deferred"):
		_pose(u,tick,motion[u.uid],fx)


static func pose_for(u: Dictionary, tick: int, state: Dictionary, fx, preferences := {}) -> Dictionary:
	var id: int = u.uid
	var hit := clampf((fx.attack.get(id,fx.clock)-fx.clock)/0.28,0,1)
	var pose_clock: float = fx.clock
	if hit>0. and fx.get("hitstop") is Dictionary:
		hit = fx.attack_phase(id,u.kind)
		if fx.hitstop.has(id):
			pose_clock = fx.attack[id]-.28
	var hurt := clampf((fx.hurt.get(id,fx.clock)-fx.clock)/0.2,0,1)
	var h: float = u.height
	if u.enemy and tick<u.get("windup",0):
		h *= .76
	var phase := fposmod(state.distance/(0.93*h),1)
	if uses_rig(u.kind,u.enemy):
		phase = ArmyWcRig.walk_phase(u.kind,state.distance,h,u.organs)
	var wind := 0.0
	var in_melee: bool = u.get("visual_engaged",false)
	var ranged: bool = u.get("reach",0.) > 45. and state.weight < .35 and not state.get("walking",false)
	var in_reach: bool = in_melee or (u.target >= 0 and ranged and u.get("target_in_reach",true))
	if in_reach and u.ready_tick >= tick and hit == 0:
		wind = smoothstep(0,1,1-(u.ready_tick-tick)/6.0)
	var rise := 0.0
	if fx.warnings.has(id):
		var warning: Dictionary = fx.warnings[id]
		rise = smoothstep(0,0.76,1-(warning.due_tick-tick)/float(warning.duration))
	var facing := -1.0 if u.enemy else 1.0
	if u.target < 0 and state.weight > .01 and absf(state.dir.x) > .08:
		facing = signf(state.dir.x)
	var hint := float(u.get("facing_hint",facing))
	if hint != 0.0:
		facing = signf(hint)
	var arrival := 0.0
	var cast := 0.0
	if u.is_boss:
		var arrivals = fx.get("boss_arrive")
		var summons = fx.get("boss_summon_cast")
		if arrivals is Dictionary:
			arrival = clampf((arrivals.get(id,fx.clock)-fx.clock)/.68,0,1)
		if summons is Dictionary:
			cast = clampf((summons.get(id,fx.clock)-fx.clock)/.78,0,1)
	var graft := ""
	var pulse := .0
	var triggers = fx.get("graft_pulse")
	if triggers is Dictionary and triggers.has(id):
		var event: Dictionary = triggers[id]
		graft = event.organ
		pulse = clampf((event.until-fx.clock)/event.get("span",.42),0.,1.)
	var pose := {"graft_organ":graft,"graft_pulse":pulse,"pos":u.feet,"height":h,"enemy":u.enemy,"organs":u.organs,"facing":facing,
		"arrival":arrival,"cast":cast,"enraged":u.get("enraged",false),
		"time":pose_clock+id*0.43,"move_weight":state.weight,"travel_dir":state.dir,
		"walk_phase":phase,"attack_wind":wind*(1.0-state.weight),"attack_hit":hit,"released":hit > 0,
		"hurt":hurt,"brace":maxf(hurt,float(in_reach or hit > 0.)),"bump":hurt*0.55,
		"slam_rise":rise,"slam_pound":hit if fx.slam.has(id) else 0.0}
	if u.get("field_walk",false):
		pose.field_walk = true
	if not preferences.is_empty() and FUSION_VARIANTS.has(u.kind):
		pose.variants = _unit_variants(u,preferences)
	return pose


static func _exit(canvas: CanvasItem, entry: Dictionary, clock: float) -> void:
	var a: Dictionary = entry.pose
	var t := clampf((clock-entry.start)/entry.duration,0,1)
	var reason: String = entry.get("reason","kill" if entry.mode == "dead" else "despawn")
	var h: float = a.height
	var at: Vector2 = a.pos
	if reason == "kill":
		a.dead = t
		a.hurt = 0.
	elif reason == "recycle":
		a.recycle = t
	else:
		a.decay = t
	_body_wc(canvas,entry.kind,a,entry.part)
	var fade := 1.-smoothstep(.48,1.,t)
	if reason == "kill":
		if entry.kind in ["skeleton","bone_thrall","archer","bone_guard"]:
			var scale := Vector2.ONE*h/530.
			for i in 3:
				var scatter := Vector2((-0.74+.57*i)*t,-.31*(1.-t)-(.21+.09*i)*sin(t*PI))
				_piece(canvas,Transform2D.IDENTITY,"tibia",Vector2(257,340),at+scatter*h,
					i*.92+t*(5.-i),scale,Color(BONE,fade))
			canvas.draw_set_transform(Vector2.ZERO)
		return
	if reason == "recycle":
		var focus := at+Vector2(-.4*t*t,-.47-.50*t)*h
		_light(canvas,focus,h*(.25+.18*t),Color(ICE,fade))
		for i in 3:
			var tip := focus+Vector2(-.43*t,-.14-.12*i)*h
			Ink.line(canvas,focus+Vector2(4*i-4,0),tip,Color(ICE,fade),1.6,true)
	else:
		# No tumble. A stationary, upright crack opens into rising ash.
		var crack := at-Vector2(0,.70)*h
		Ink.polyline(canvas,PackedVector2Array([crack,crack+Vector2(5,9),
			crack+Vector2(-2,12),crack+Vector2(6,23)]),Color("d4afff",fade),1.7,true)
		for i in 7:
			var point := at+Vector2(.24*sin(i*7.+t*3.),-.07-.09*i-.72*t*t)*h
			Ink.line(canvas,point,point+Vector2(1,-4.-5*t),
				Color(ICE if i%2 else Color("c69cff"),fade),1.4,true)


func render_army(canvas: Node2D, units: Array, tick: int, fx, scenery := [], paint := Callable(),
		include_exits := true, view := Rect2()) -> void:
	c = canvas
	for u in units:
		var r := Vector2(clampf(u.height*0.42,22,57),u.height*0.102)
		c.draw_texture_rect(SHADOW,Rect2(u.feet-r,r*2),false,Color(0.38,0.36,0.45,0.63))
	for u in units:
		if u.uid == inspected:
			c.draw_set_transform(u.feet,0,Vector2(1,0.32))
			Ink.arc(c,Vector2.ZERO,36,0,TAU,40,Color(ICE,0.32),9,true)
			Ink.arc(c,Vector2.ZERO,36,0,TAU,40,ICE,3,true)
			c.draw_set_transform(Vector2.ZERO)
	if include_exits:
		var bounds := view.grow(340)
		for entry in fx.exits:
			if not view.has_area() or bounds.has_point(entry.pose.pos):
				_exit(c,entry,fx.clock)
	# Keep contact geometry in rig order, then submit the soft halos together.
	var lights := []
	var item := 0
	for u in units:
		while item < scenery.size() and scenery[item].depth < u.feet.y:
			paint.call(canvas,scenery[item])
			item += 1
		var attached: bool = not u.mounts.is_empty()
		if attached:
			u.pose.mounts = u.mounts
			if FUSION_VARIANTS.has(u.kind) and u.pose.get("variant_revision",0) != _variant_revision:
				u.pose.variants = _unit_variants(u,visual_variants)
				u.pose.variant_revision = _variant_revision
		var lit: bool = attached or u.kind in ["necromancer","enemy_mage"]
		if lit:
			u.pose.lights = lights
		_body_wc(c,u.kind,u.pose,u.part)
		if lit:
			u.pose.erase("lights")
		if attached:
			u.graft_points = u.pose.graft_points
	while item < scenery.size():
		paint.call(canvas,scenery[item])
		item += 1
	for glow in lights:
		_light(c,glow[0],glow[1],glow[2])
	for u in units:
		var feet: Vector2 = u.feet
		if u.root_until > tick:
			c.draw_texture_rect(WEB,Rect2(feet-Vector2(28,40),Vector2(56,48)),false,Color(0.84,0.91,1,0.62))
		elif u.slow_until > tick:
			c.draw_texture_rect(WEB,Rect2(feet-Vector2(26,13),Vector2(52,22)),false,Color(ICE,0.8))
	for u in units:
		_status(u,u.feet,fx.clock,tick)
	for u in units:
		var alpha: float = opacity.get(u.uid,0)
		if alpha > 0.01:
			_bar(u.bar,u,alpha)
	c.draw_set_transform(Vector2.ZERO)


func _status(u: Dictionary, feet: Vector2, time: float, tick: int) -> void:
	var height: float = u.height
	if u.poison_until > tick:
		for j in 3:
			var t := fposmod(time*0.9+j*0.34,1)
			var drop := feet+Vector2(16+3*sin(j*5+t*4),-height*(1-t)*0.78)
			Ink.line(c,drop,drop+Vector2.UP*5,Color("6cca38"),2,true)
			Ink.circle(c,drop,2.3,Color("c7ff74"))
	if not u.enemy and u.stable_ticks_left <= 0 and u.decay_rate_per_sec > 0:
		var p := feet - Vector2(7,height*0.72)
		var crack := PackedVector2Array([p,p+Vector2(7,7),p+Vector2(1,10),p+Vector2(9,21)])
		Ink.polyline(c, crack,Color("462e60"),3.5,true)
		Ink.polyline(c, crack,Color("eab9ff"),1.4,true)
		for i in 7:
			var t := fposmod(time*0.63+i/7.0,1)
			var a := feet+Vector2(-13+sin(i*7.0+t*4)*10,-t*height)
			Ink.line(c, a,a+Vector2(1,-5),Color(0.66,0.87,1,1-t),2,true)


static func _bar_width(u: Dictionary) -> float:
	return 82.0 if u.is_boss else (24.0 if u.is_summoned_minion else 36.0)


static func health_segments(u: Dictionary) -> Vector3:
	var health: float = u.hp/float(u.initial_max_hp)
	var cap: float = u.current_max_hp/float(u.initial_max_hp)
	return Vector3(health,cap-health,1.0-cap)


# Local quads stay in the untextured batch. A separate mesh per soldier
# would trade CPU work for one extra submission per health bar.
class HealthBar:
	var signature := []
	var points: Array[PackedVector2Array] = []
	var colors: Array[PackedColorArray] = []
	var faded: Array[PackedColorArray] = []
	var opacity := -1.

	func quad(vertices: PackedVector2Array, tint: PackedColorArray) -> void:
		points.append(vertices)
		colors.append(tint)

	func stroke(a: Vector2,b: Vector2,tint: Color,h: float,aa := false) -> void:
		var normal := (b-a).orthogonal().normalized()
		var edge := normal*(h*.5)
		if aa:
			var inner := normal*maxf(0,h*.5-.5)
			var outer := edge+normal*.5
			var fade := Color(tint,0)
			quad([a+outer,b+outer,b+inner,a+inner],[fade,fade,tint,tint])
			quad([a-outer,b-outer,b-inner,a-inner],[fade,fade,tint,tint])
			if h<=1:
				return
			edge = inner
		quad([a+edge,b+edge,b-edge,a-edge],[tint])

	func cap(p: Vector2,r: float,color: Color) -> void:
		if r<=4:
			var x := Vector2(r*.42,0)
			var y := Vector2(0,r)
			var a := Vector2(0,r*.42)
			var b := Vector2(r,0)
			quad([p-x-y,p+x-y,p+x+y,p-x+y],[color])
			quad([p+x-y,p+b-a,p+b+a,p+x+y],[color])
			quad([p-x-y,p-b-a,p-b+a,p-x+y],[color])
			return
		var count := ceili(sqrt(r)*5)
		var prev := Vector2.RIGHT
		var fade := Color(color,0)
		for i in range(1,count+1):
			var next := Vector2.from_angle(i*TAU/count)
			quad([p,p+prev*(r-.4),p+next*(r-.4),p],[color])
			quad([p+prev*(r-.4),p+prev*(r+.4),p+next*(r+.4),p+next*(r-.4)],[color,fade,fade,color])
			prev = next

	func draw(canvas: CanvasItem, origin: Vector2, alpha: float) -> void:
		if alpha!=opacity and alpha<1.:
			faded.clear()
			for group in colors:
				var tints := PackedColorArray()
				for color in group:
					tints.append(Color(color,color.a*alpha))
				faded.append(tints)
			opacity = alpha
		var paint := colors if alpha>=1. else faded
		canvas.draw_set_transform(origin)
		for i in points.size():
			canvas.draw_primitive(points[i],paint[i],[])


func _bar(p: Vector2, u: Dictionary, alpha: float) -> void:
	var width := _bar_width(u)
	var left := (p-Vector2(width*.5,0)).round()
	var state: Dictionary = motion[u.uid]
	var key := [u.hp,u.initial_max_hp,u.current_max_hp,u.enemy,width,u.mounts,c.scale]
	if not state.has("bar") or state.bar.signature!=key:
		var geometry := HealthBar.new()
		geometry.signature = key
		_build_bar(geometry,u,width)
		state.bar = geometry
	state.bar.draw(c,left,alpha)


static func _build_bar(bar: HealthBar, u: Dictionary, width: float) -> void:
	var h := 6.0 if u.is_boss else 4.0
	var parts := health_segments(u)*width
	var tint := Color("d65f57") if u.enemy else Color("60ccca")
	var edge_color := Color("101523",.92)
	var empty := Color("462435" if u.enemy else "18333a",.87)
	var left := Vector2.ZERO
	var end := Vector2(width,0)
	if u.is_boss:
		for color: Color in [edge_color,empty]:
			var thick := h+2.5 if color==edge_color else h
			bar.stroke(left,end,color,thick,true)
			bar.cap(left,thick*.5,color)
			bar.cap(end,thick*.5,color)
	else:
		var d := Vector2(0,3.25)
		bar.quad([left-d,end-d,end+d,left+d],[edge_color])
		for side in [-1,1]:
			var at := left if side<0 else end
			var tip := at+Vector2(2*side,0)
			bar.quad([at-d,tip-Vector2.DOWN,tip+Vector2.DOWN,at+d],[edge_color])
		bar.stroke(left,end,empty,h)
	bar.stroke(left,Vector2(parts.x,0),tint,h)
	bar.stroke(Vector2(0,-h*.35),Vector2(parts.x,-h*.35),tint.lightened(.52),1)
	if parts.z>0:
		var edge := width-parts.z
		bar.stroke(Vector2(edge,0),end,Color("50475f"),h)
		while edge<width:
			bar.stroke(Vector2(edge,h*.5),Vector2(minf(edge+3,width),-h*.5),Color("b0a1b4"),1,true)
			edge += 4


static func capsule(cvs: Node2D, p: Vector2, width: float, h: float, color: Color) -> void:
	Ink.line(cvs, p,p+Vector2(width,0),color,h,true)
	Ink.circle(cvs, p,h/2,color,true,-1,true)
	Ink.circle(cvs, p+Vector2(width,0),h/2,color,true,-1,true)
