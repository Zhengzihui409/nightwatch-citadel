extends RefCounted
const CUTS := {
	"brute_body": [Rect2(12, 12, 269, 371), Rect2(93, 828, 269, 371)],
	"brute_arm": [Rect2(305, 12, 135, 319), Rect2(50, 887, 135, 319)],
	"foe_brute_body": [Rect2(464, 12, 243, 305), Rect2(698, 362, 243, 305)],
	"alpha_mane": [Rect2(731, 12, 256, 297), Rect2(20, 39, 256, 297)],
	"bat_body": [Rect2(1011, 12, 172, 263), Rect2(273, 223, 86, 131.5)],
	"alpha_body": [Rect2(1207, 12, 277, 262), Rect2(147, 210, 277, 262)],
	"giant_chest": [Rect2(12, 407, 198, 242), Rect2(147, 40, 198, 242)],
	"cuirass": [Rect2(234, 407, 185, 223), Rect2(956, 528, 185, 223)],
	"foe_brute_arm": [Rect2(443, 407, 111, 221), Rect2(883, 420, 111, 221)],
	"spider": [Rect2(578, 407, 236, 196), Rect2(248, 53.5, 118, 98)],
	"wing": [Rect2(838, 407, 198, 186), Rect2(12, 12, 99, 93)],
	"foe_spider": [Rect2(1060, 407, 183, 183), Rect2(441, 424, 183, 183)],
	"helm": [Rect2(1267, 407, 174, 175), Rect2(971, 443, 174, 175)],
	"foe_helm": [Rect2(12, 673, 179, 156), Rect2(469, 29, 179, 156)],
	"wolf_head": [Rect2(215, 673, 189, 154), Rect2(193, 507, 189, 154)],
	"bat_wing": [Rect2(428, 673, 183, 153), Rect2(218.5, 262.5, 91.5, 76.5)],
	"foe_wolf_body": [Rect2(635, 673, 171, 152), Rect2(777, 108, 171, 152)],
	"foe_axe": [Rect2(830, 673, 309, 149), Rect2(345, 127, 309, 149)],
	"foe_hood": [Rect2(1163, 673, 158, 145), Rect2(118, 706, 158, 145)],
	"foe_wolf_head": [Rect2(1345, 673, 120, 140), Rect2(707, 99, 120, 140)],
	"skull": [Rect2(12, 853, 168, 137), Rect2(116, 18, 168, 137)],
	"giant_near": [Rect2(204, 853, 145, 137), Rect2(279, 41, 145, 137)],
	"archer_skull": [Rect2(373, 853, 153, 136), Rect2(923, 26, 153, 136)],
	"giant_arm": [Rect2(550, 853, 117, 132), Rect2(333, 116, 117, 132)],
	"giant_shin": [Rect2(691, 853, 84, 130), Rect2(135, 337, 84, 130)],
	"giant_hip": [Rect2(799, 853, 154, 128), Rect2(187, 217, 154, 128)],
	"alpha_tail": [Rect2(977, 853, 118, 127), Rect2(374, 265, 118, 127)],
	"wolf_body": [Rect2(1119, 853, 165, 124), Rect2(107, 546, 165, 124)],
	"giant_far": [Rect2(1308, 853, 98, 123), Rect2(96, 63, 98, 123)],
	"giant_cuff": [Rect2(12, 1014, 108, 121), Rect2(345, 211, 108, 121)],
	"pauldron": [Rect2(144, 1014, 138, 120), Rect2(889, 519, 138, 120)],
	"steel_cuff": [Rect2(306, 1014, 114, 116), Rect2(885, 615, 114, 116)],
	"bow_base": [Rect2(444, 1014, 66, 114), Rect2(1089, 193, 66, 114)],
	"bow_top": [Rect2(534, 1014, 64, 109), Rect2(1093, 57, 64, 109)],
	"giant_head": [Rect2(622, 1014, 89, 109), Rect2(172, 23, 89, 109)],
	"foe_wolf_tail": [Rect2(735, 1014, 75, 107), Rect2(923, 103, 75, 107)],
	"giant_thigh": [Rect2(834, 1014, 105, 106), Rect2(147, 283, 105, 106)],
	"ribs": [Rect2(963, 1014, 63, 104), Rect2(192, 136, 63, 104)],
	"foe_spear": [Rect2(1050, 1014, 277, 99), Rect2(23, 162, 277, 99)],
	"steel_arm": [Rect2(1351, 1014, 117, 96), Rect2(885, 584, 117, 96)],
	"giant_fist": [Rect2(12, 1159, 102, 93), Rect2(316, 297, 102, 93)],
	"foe_wolf_thigh": [Rect2(138, 1159, 62, 91), Rect2(892, 172, 62, 91)],
	"foe_wolf_front": [Rect2(224, 1159, 84, 90), Rect2(779, 230, 84, 90)],
	"spider_leg": [Rect2(332, 1159, 64, 90), Rect2(303, 129, 32, 45)],
	"wolf_tail": [Rect2(420, 1159, 145, 87), Rect2(31, 540, 145, 87)],
	"greave_thigh": [Rect2(589, 1159, 61, 85), Rect2(1075, 662, 61, 85)],
	"foe_wolf_shoulder": [Rect2(674, 1159, 48, 83), Rect2(817, 183, 48, 83)],
	"foe_wolf_rear": [Rect2(746, 1159, 58, 80), Rect2(910, 229, 58, 80)],
	"tibia": [Rect2(828, 1159, 48, 79), Rect2(232, 303, 48, 79)],
	"rear_paw": [Rect2(900, 1159, 91, 72), Rect2(47, 633, 91, 72)],
	"femur": [Rect2(1015, 1159, 75, 71), Rect2(184, 246, 75, 71)],
	"forearm": [Rect2(1114, 1159, 51, 71), Rect2(123, 197, 51, 71)],
	"upper_arm": [Rect2(1189, 1159, 66, 65), Rect2(148, 151, 66, 65)],
	"front_paw": [Rect2(1279, 1159, 110, 63), Rect2(245, 633, 110, 63)],
	"giant_knee": [Rect2(1413, 1159, 79, 63), Rect2(135, 341, 79, 63)],
	"steel_glove": [Rect2(12, 1276, 49, 56), Rect2(1153, 656, 49, 56)],
	"greave_shin": [Rect2(85, 1276, 64, 55), Rect2(1081, 711, 64, 55)],
	"giant_foot": [Rect2(173, 1276, 108, 51), Rect2(111, 434, 108, 51)],
	"pelvis": [Rect2(305, 1276, 53, 47), Rect2(185, 222, 53, 47)],
	"hand": [Rect2(382, 1276, 37, 41), Rect2(278, 207, 37, 41)],
	"greave_foot": [Rect2(443, 1276, 90, 38), Rect2(1084, 739, 90, 38)],
	"fist": [Rect2(557, 1276, 42, 35), Rect2(116, 255, 42, 35)],
	"foot": [Rect2(623, 1276, 69, 31), Rect2(1046, 348, 69, 31)],
}

## Each cut pairs an atlas rect with its original position and size on the
## study plate. No runtime image access or encounter dependency.
const SHEET := preload("res://army/art/v11/bridge_pieces_wc.png")
# Authored height and distance between consecutive footfalls in plate pixels.
const STRIDES := {
	"skeleton": Vector2(367, 108),
	"bone_thrall": Vector2(367, 94),
	"bone_guard": Vector2(367, 108),
	"armored": Vector2(350, 116),
	"enemy_spider": Vector2(121, 42),
	"winged_skeleton": Vector2(367, 131),
	"archer": Vector2(367, 131),
	"iron_guard": Vector2(333, 131),
	"spider": Vector2(121, 42),
	"wolf": Vector2(214, 161),
	"boss_iron_colossus": Vector2(460, 116),
}


static var _shared_pose := _Pose.new()
const EMPTY_ORGANS := []
const EMPTY_VARIANTS := {}


static func has_rig(kind: String) -> bool:
	return STRIDES.has(kind)


## Pixels traveled along the actual displayed path. One cycle = two steps.
## Pass the height before zoom, in the same units as distance. Freeze at rest.
static func walk_phase(kind: String, distance: float, height: float, organs = EMPTY_ORGANS) -> float:
	if kind == "skeleton" and "bat_wing" in organs:
		kind = "winged_skeleton"
	if not has_rig(kind) or height <= 0:
		return 0.0
	var stride: Vector2 = STRIDES[kind]
	return fposmod(distance * stride.x / (2.0 * stride.y * height), 1.0)


## Call inside CanvasItem._draw() with the identity draw transform.
## All clocks/weights belong to the caller. No autonomous updates on pause.
static func draw_unit(canvas: CanvasItem, kind: String, params: Dictionary) -> void:
	if not has_rig(kind) or params.get("height", 64.0) <= 0:
		return
	var pose := _shared_pose if _shared_pose.canvas == null else _Pose.new()
	pose.render(canvas, kind, params)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


class _Pose:
	const IVORY := Color("d7c4aa")
	const DEEP := Color("b7afad")
	const TEAL := Color("b6eeed")
	var canvas: CanvasItem
	var world: Transform2D
	var body_tint := Color.WHITE
	var t := 0.0
	var move := 0.0
	var field_walk := false
	var phase := 0.0
	var pitch := 0.0
	var wind := 0.0
	var hit := 0.0
	var recoil := 0.0
	var pressure := 0.0
	var waiting := 0.0
	var brace := 0.0
	var rest := 0.0
	var archer := false
	var iron := false
	var spear := false
	var axe := false
	var thrall := false
	var landing := 0.0
	# Opt in with params.anchors = {} or a draw_layer(canvas, layer, anchors)
	# callable. Positions and local plate-pixel axes are in canvas space.
	var anchors: Variant
	var draw_layer := Callable()
	var winged := false
	var membrane := false
	var laced := false
	var replace_torso := false
	var running := false
	var enemy := false
	var release := false
	# Scratch buffers are owned by this render slot, including giant legs.
	var feet := [{}, {}]
	var bones := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var far_wing := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var joint_l := [[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]]
	var nearhand := Vector2.ZERO
	var bowarm := Vector2.ZERO
	var head := Vector2.ZERO
	var hip := Vector2.ZERO
	var chest := Vector2.ZERO
	var angle := 0.0
	var neckangle := 0.0
	var rise := 0.0
	var pound := 0.0
	var heat := 0.0
	var broken := 0.0
	var bend := 0.0
	var cross_weight := 0.0
	var travel_dir := Vector2.RIGHT

	func weight(p: Dictionary, key: String) -> float:
		return clampf(float(p.get(key, 0.0)), 0, 1)

	func render(target: CanvasItem, kind: String, p: Dictionary) -> void:
		# A nested layer callback gets another slot until this canvas is released.
		canvas = target
		body_tint = Color.WHITE
		world = Transform2D.IDENTITY
		bend = 0.
		angle = 0.
		neckangle = 0.
		nearhand = Vector2.ZERO
		bowarm = Vector2.ZERO
		head = Vector2.ZERO
		hip = Vector2.ZERO
		chest = Vector2.ZERO
		_render(kind, p)
		canvas = null
		anchors = null
		draw_layer = Callable()

	func _render(kind: String, p: Dictionary) -> void:
		if kind == "skeleton" and "bat_wing" in p.get("organs", EMPTY_ORGANS):
			kind = "winged_skeleton"
		var giant := kind == "boss_iron_colossus"
		spear = kind == "bone_guard"
		axe = kind == "armored"
		thrall = kind == "bone_thrall"
		enemy = p.get("enemy", giant or spear or axe or kind == "enemy_spider")
		archer = kind == "archer"
		iron = kind == "iron_guard" or axe
		winged = kind == "winged_skeleton"
		var variants: Dictionary = p.get("variants",EMPTY_VARIANTS)
		membrane = winged and variants.get("bat_wing") == "arm_membrane"
		laced = winged and "web_silk" in p.get("mounts",EMPTY_ORGANS)
		running = kind == "skeleton" or membrane or thrall or spear
		draw_layer = p.get("draw_layer", Callable())
		replace_torso = draw_layer.is_valid() and not p.get("torso","").is_empty()
		anchors = p.get("anchors")
		if anchors == null and draw_layer.is_valid():
			anchors = {}
			p.anchors = anchors
		t = p.get("time", 0.0)
		rest = sin(3.5 * t)
		field_walk = p.get("field_walk",false)
		move = weight(p, "move_weight")
		phase = fposmod(p.get("walk_phase", 0.0), 1.0)
		pitch = STRIDES[kind].y
		pressure = weight(p, "bump")
		if anchors != null and "iron_plate" in p.get("mounts", EMPTY_ORGANS):
			pressure += .16
		brace = weight(p, "brace") * (1.0 - move)
		waiting = 1.0 - move
		wind = weight(p, "attack_wind")
		hit = weight(p, "attack_hit")
		landing = sin(PI * smoothstep(0.0, .57, hit))
		recoil = weight(p, "hurt")
		release = p.get("released", hit > 0.0)
		rise = weight(p, "slam_rise")
		pound = weight(p, "slam_pound")
		heat = maxf(rise, pound)
		var death := weight(p, "dead")
		broken = smoothstep(.06, .84 if giant else .70, death)
		var fade := 1.0 - smoothstep(.55, 1.0, death)
		if fade <= 0:
			return
		var flash := Color(1.1,.63,-.17,0.) if iron or giant else Color(.98,.96,1.08,0.)
		body_tint = Color(1,1,1,fade)+flash*recoil
		body_tint *= p.get("exit_tint", Color.WHITE)
		if enemy and archer:
			body_tint *= Color(.99, .9, .85)
		var zoom: float = float(p.get("height", 64.0)) / STRIDES[kind].x
		var facing := -1.0 if float(p.get("facing", -1 if enemy else 1)) < 0 else 1.0
		# The colossus alone is authored looking left.
		var mirror := -facing if giant else facing
		travel_dir = p.get("travel_dir", Vector2(facing, 0))
		travel_dir = travel_dir.normalized() * Vector2(facing, 1)
		cross_weight = absf(travel_dir.y)
		var beast := kind == "wolf" or kind == "spider" or kind == "enemy_spider"
		var fall := (-.22 if beast else (-.14 if giant else -1.29)) * broken
		var root: Transform2D = p.root_xf if p.has("root_xf") else Transform2D(0,p.get("pos",Vector2.ZERO))
		var sink := .57 if beast else .19
		var offset := Vector2(-.27 if beast else -.05, -.12 if not beast else -.04)
		if giant:
			offset = Vector2.ZERO
		world = root * Transform2D(fall * facing, Vector2(mirror, 1.0 - sink * broken) * zoom,
			0, offset * Vector2(facing, 1) * STRIDES[kind].x * zoom * broken)
		move *= 1.0 - broken
		canvas.draw_set_transform_matrix(world)
		match kind:
			"boss_iron_colossus":
				giant_pose()
				draw_giant()
			"wolf":
				hound()
			"spider", "enemy_spider":
				arachnid()
			_:
				walk_pose()
				if recoil>0. and not iron:
					var shake := sin(13.*(1.-recoil))*recoil
					neckangle += .37*shake-.24*recoil
					head += Vector2(9.*shake,-7.*recoil)
				if not membrane and variants.get("keen_eye") == "palm":
					# Keep the elbow hinged while turning the eye toward the target.
					var lift := .74-.39*move+.18*wind
					nearhand = bones[1]+(nearhand-bones[1]).rotated(-lift*(1.-hit))
					bones[2] = nearhand
				if anchors != null:
					var skull := chest + Vector2(-1, -32) if iron else head
					var rot := neckangle + (.53 * angle if iron else 0.0)
					var eye := Vector2(31,-29) if iron else (Vector2(21,-35) if archer else Vector2(16,-49))
					sockets(hip, chest, angle, skull, rot, eye, Vector2(47,11 if iron else -6),
						bones[1], nearhand)
					if winged and not membrane:
						wings()
					if not membrane:
						layer("back")
				if iron:
					plated()
				else:
					boneskin()

	func sockets(pelvis: Vector2, ribs: Vector2, tilt: float, skull: Vector2, turn: float,
			brow: Vector2, jaw: Vector2, elbow: Vector2, hand: Vector2):
		anchors.hip = world * Transform2D(tilt * .36, pelvis)
		anchors.chest = world * Transform2D(tilt, ribs)
		anchors.back = anchors.chest.translated_local(Vector2(-51, -17) if iron else Vector2(-24, -14))
		anchors.head = world * Transform2D(turn, skull)
		anchors.brow = anchors.head.translated_local(brow)
		anchors.jaw = anchors.head.translated_local(jaw)
		anchors.near_arm = world * Transform2D((hand-elbow).angle(), hand)

	func layer(id: String):
		if draw_layer.is_valid():
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
			draw_layer.call(canvas, id, anchors)
			canvas.draw_set_transform_matrix(world)

	func project_foot(f, index):
		# At a stop both feet settle, regardless of the last sampled phase.
		var x := (1.0 if index == 0 else -1.0) * (48.0 if iron else (25.0 if thrall else 34.0))
		var rest_pos := Vector2(x, 0 if index == 0 else -4)
		var ground: Vector2 = f.sole
		var side := 18.0 if index else -18.0
		var projected := travel_dir * ground.x + Vector2(side * cross_weight, ground.y)
		var adjust := ground.lerp(projected, cross_weight) - ground
		f.sole = rest_pos.lerp(ground + adjust, move)
		f.ankle = (rest_pos - Vector2(0, 21)).lerp(f.ankle + adjust, move)
		f.tilt *= move * (1.0 - cross_weight * .63)

	func cut(id: String, src: Vector2, dst: Vector2, ang := 0.0, sz := Vector2.ONE, col := Color.WHITE):
		var piece: Array = CUTS[id]
		var original: Rect2 = piece[1]
		canvas.draw_set_transform_matrix(world * Transform2D(ang, sz, 0, dst))
		canvas.draw_texture_rect_region(SHEET, Rect2(original.position - src, original.size), piece[0], col * body_tint)
		canvas.draw_set_transform_matrix(world)

	func dot(p, radius, col):
		canvas.draw_circle(p, radius, col * body_tint)

	func fill(points: PackedVector2Array, col: Color):
		canvas.draw_colored_polygon(points, col * body_tint)

	func line(start, end, col, width):
		canvas.draw_line(start, end, col * body_tint, width, true)

	func lines(points, col, width):
		canvas.draw_polyline(points, col * body_tint, width, true)

	func spot(p, rx, ry, col):
		canvas.draw_set_transform_matrix(world * Transform2D(0.0, Vector2(rx, ry), 0, p))
		for k in [1.0, .58, .32, .17]:
			canvas.draw_circle(Vector2.ZERO, k, Color(col, col.a * .12 / k) * body_tint)
		canvas.draw_set_transform_matrix(world)

	func fur_limb(start, finish, front, col):
		var limb: Vector2 = finish - start
		var width := 1.08 if front else .88
		var rot := Vector2.DOWN.angle_to(limb)
		# Texture the upper leg with fur cut from the wolf's own flank.
		var src: Rect2 = CUTS.wolf_body[0]
		src.position += Vector2(46, 46)
		src.size = Vector2(39, 54)
		canvas.draw_set_transform_matrix(world * Transform2D(rot, Vector2(width, 1), 0, start))
		canvas.draw_texture_rect_region(SHEET, Rect2(-19, -6, 39, limb.length() + 12), src, col * body_tint)
		canvas.draw_set_transform_matrix(world)

	func bonepoly(coords: String, base: Vector2, end: Vector2, st: Vector2, en: Vector2, tint := Color.WHITE, thick := 1.0):
		var ang := (en - st).angle() - (end - base).angle()
		var f := clampf(en.distance_to(st) / base.distance_to(end), .81, 1.21)
		cut(coords, base, st, ang, Vector2(f, f) * thick, tint)

	func hinge(start: Vector2, end: Vector2, r1: float, r2: float, side: float) -> Vector2:
		var d := maxf(start.distance_to(end), .1)
		var step := clampf((r1 * r1 + d * d - r2 * r2) / (2 * d), 0, r1)
		var n := (end - start) / d
		return start + n * step + Vector2(-n.y, n.x) * side * sqrt(maxf(0, r1 * r1 - step * step))

	static func sole_at(s: float, d: float, height: float, y: float) -> Vector2:
		var q := clampf((s - .55) / .45, 0., 1.)
		var step_x := .55 * d - 2. * d * s + 2. * d * smoothstep(0., 1., q)
		var lift := -height * pow(maxf(0, sin(q * PI)), 1.38) * (1.23 - .4 * q)
		return Vector2(step_x, y + lift)

	static func foot_at(left, cycle, d, height, body_alt = 1.0, out = null):
		# World distance per two footfalls = 2*d. During support, -2*d
		# exactly counters forward displacement. Swing transitions toe -> heel.
		var s = fposmod(cycle + (.5 if left else 0.), 1.)
		var tilt = (
			-.31 * (1 - smoothstep(0, .065, s))
			+ .21 * smoothstep(.40, .555, s) * (1. - smoothstep(.55, .78, s))
			- .31 * smoothstep(.77, .99, s)
		)
		var y = (0 if left else -4) * body_alt
		var fixed_p := sole_at(s,d,height,y)
		var basepoint = Vector2(40 if tilt > 0 else -9, 0)
		var ankle = fixed_p + basepoint + (Vector2(0, -21) - basepoint).rotated(tilt)
		if out == null:
			out = {}
		out.q = s
		out.sole = fixed_p
		out.ankle = ankle
		out.tilt = tilt
		out.plant = s <= .55
		return out

	# The value on the ground advances by two step lengths per cycle.
	# At a constant pace, support ends before the opposite heel lands.
	# On the final approach contact widens until both feet are on the road.

	static func jog_foot(left, cycle, d, running, out = null):
		var s = fposmod(cycle + (.5 if left else 0.), 1.)
		var stance = .50 - .135 * running
		var u = clampf((s - stance) / (1.0 - stance), 0., 1.)
		# Heel leaves first. The foot folds behind the hip before the knee travels forward.
		var travel = u - .105 * sin(u * PI)
		var step_x = .375 * d - 2.0 * d * s + d * 2. * smoothstep(0., 1., travel)
		var clear = pow(maxf(0., sin(u * PI)), 1.38) * (1.28 - .61 * u)
		var rise = (18. + 29. * running) * clear
		# Extend at push-off, then fold the leg under the body.
		step_x -= running * 18. * smoothstep(.0, .205, u) * (1. - smoothstep(.205, .59, u))
		var roll = (
			.39 * smoothstep(.19, .37, s)
			+ .47 * smoothstep(.37, .535, s)
			- .98 * smoothstep(.565, .905, s)
			- .12 * (1. - smoothstep(.0, .07, s))
		)
		roll *= running
		var spot_x = 48. if roll > 0. else -10.
		var ground = Vector2(step_x, (-4. if !left else 0.) - rise)
		var pivot = Vector2(spot_x, 0)
		var ankle = ground + pivot + (Vector2(0, -21) - pivot).rotated(roll)
		ankle.x = lerpf(ankle.x, step_x, smoothstep(.0, .26, u))
		if out == null:
			out = {}
		out.q = s
		out.sole = ground
		out.ankle = ankle
		out.tilt = roll
		out.plant = s <= stance + .000001
		return out

	func jog_pose():
		var rate = clampf(move, 0., 1.)
		var q = phase * TAU
		var arm_cycle = cos(q + .16) * rate
		# Catch the last half-stride with bent elbows before attacking.
		var force = pressure + recoil * .52
		# Lower the pelvis just after a step, highest at the passing / flight phase.
		var bounce = cos(2. * q - 1.24)
		var recoil_x = hit * 21. - wind * 12. - force * 12. - recoil * 12.
		var body_y = (
			-144.
			+ cross_weight * 14.
			- 1. * rate
			+ rate * 8.5 * bounce
			+ rest * 1.25
			+ 9. * wind
			+ 12. * force
			+ 6. * waiting
			+ (8. if thrall else 0.)
			+ 13. * broken
		)
		hip = Vector2(arm_cycle * 1.7 + rate * 2.7 + recoil_x, body_y)
		for j in 2:
			var f = jog_foot(j == 0, phase, pitch, rate, feet[j])
			project_foot(f, j)
			var pivot = hip + Vector2(-12 if j else 5, 9)
			var knee = hinge(pivot, f.ankle, 69, 65, -1)
			joint_l[j][0] = pivot
			joint_l[j][1] = knee
			joint_l[j][2] = f.ankle
		# Ribcage leads, the skull lags slightly and the face looks ahead.
		var slant = (
			.043 + .053 * waiting + .124 * brace + .262 * rate + .020 * rate * sin(2. * q - 1.8) - .019 * arm_cycle
		)
		angle = slant + .23 * hit - .15 * wind - (.33 if iron else .62) * recoil + .10 * pressure + .017 * rest
		chest = hip + Vector2(0, -62).rotated(angle)
		neckangle = (
			.068 * brace
			+ rate * (.095 + .033 * sin(2. * q - .8) - .016 * arm_cycle)
			+ .018 * rest
			+ .11 * hit
			- .24 * recoil
			+ .05 * pressure
		)
		head = hip + Vector2(-4 + 4. * rate, -103).rotated(angle)
		if membrane:
			# Open the shoulders into a glide. The leading wrist carries the
			# palm and silk sockets through the same wind-up and downstroke.
			wing_arm(bones, 1.)
			wing_arm(far_wing, -1.)
			nearhand = bones[2]
			return
		var axis = chest + Vector2(-12 - 2. * arm_cycle, -16).rotated(angle)
		var shoulder = (
			.093 - .12 * brace + rate * .12 + .82 * arm_cycle + .84 * wind - 1.23 * hit + .34 * recoil - .27 * waiting
		)
		var elbow = axis + Vector2(0, 57).rotated(shoulder)
		var forearm = (
			shoulder - 1.23 * brace - lerpf(.43, 1.29, rate) - .19 * rate * sin(q + .21) - .45 * hit - .39 * wind
		)
		nearhand = elbow + Vector2(0, 56).rotated(forearm)
		if spear:
			# Both grips follow the same shaft. Lead with the front hand
			# and extend the back elbow into the thrust.
			nearhand = chest + Vector2(-33 - 31*wind + 75*hit + arm_cycle*9,
				61 - 20*wind - 45*hit + bounce*5*rate)
			elbow = hinge(axis, nearhand, 55, 57, 1)
			bowarm = nearhand + Vector2(99, 0).rotated(spear_angle() - .32)
		bones[0] = axis
		bones[1] = elbow
		bones[2] = nearhand

	func spear_angle() -> float:
		return .12 + .28*hit + .17*wind + .084*swing_value() - .23*recoil - .44*broken

	func walk_pose():
		if running:
			jog_pose()
			return
		var q = phase * TAU
		var stride = cos(q - .24) * move
		var stress = pressure + recoil * .52
		var compression = cos(2. * q - .6) * move
		var avg_height = -144. if !iron else -113.
		var bounce = (5.2 if !iron else 4.6) * compression
		var shift = (hit * 21. - wind * 12. - stress * 12.) * (.71 if iron else 1.)
		hip = Vector2(
			3.5 * stride + shift,
			avg_height + cross_weight * 19. + bounce + 1.2 * rest + 9.0 * wind + 12. * stress + 6. * waiting
		)
		if iron:
			hip += Vector2(9 * brace - 9 * recoil, 13 * brace + 21 * recoil + 8 * landing + 6 * maxf(compression, 0.0))
		for j in 2:
			var f = foot_at(j == 0, phase, pitch, 17. if iron else 30., 1., feet[j])
			project_foot(f, j)
			if iron:
				f.ankle.y -= 2
			if move < .01 and f.plant:
				f.tilt = 0.
				f.ankle = f.sole - Vector2(0, 23 if iron else 21)
			var pivot = hip + Vector2((-22 if j else 20) if iron else (-12 if j else 5), 9 if !iron else 1)
			var lengths = Vector2(58, 57) if iron else Vector2(69, 65)
			var knee = hinge(pivot, f.ankle, lengths.x, lengths.y, -1)
			joint_l[j][0] = pivot
			joint_l[j][1] = knee
			joint_l[j][2] = f.ankle
		var slant = .043 + .039 * move - .046 * stride + .053 * waiting
		angle = slant + .23 * hit - .15 * wind - (.33 if iron else .62) * recoil + .10 * pressure + .017 * rest
		if iron:
			angle = .075 + .52 * angle + .12 * pressure + .09 * brace
			if axe:
				angle += .18 * hit - .21 * wind
		if archer:
			angle = .036 + .035 * stride - .15 * wind + .10 * hit - .53 * recoil
		if field_walk:
			# Lean from the hips without disturbing the planted sole or
			# shoulder sockets. Heavy rigs carry less forward momentum.
			angle += (.061 if iron else .135)*move*(1.-.7*cross_weight)*(1.-brace)
		chest = hip + Vector2(0, -62 if !iron else -65).rotated(angle)
		neckangle = (
			.044 * move * sin(q - .4) + .025 * rest + .065 * compression + .11 * hit - .24 * recoil + .05 * pressure
		)
		head = hip + Vector2(-4, -103).rotated(angle)
		# Near arm opposes the near foot. An exposed elbow gets a softer delay.
		var drag = -stride
		var axis = chest + Vector2(-12, -16).rotated(angle)
		var shoulder = .093 - .61 * drag + .84 * wind - 1.23 * hit + .34 * recoil - .27 * waiting
		var elbow = axis + Vector2(0, 57).rotated(shoulder)
		nearhand = elbow + Vector2(0, 56).rotated(shoulder - .43 + .10 * sin(q) * move - .45 * hit - .39 * wind)
		bowarm = chest + Vector2(139 - 8 * move + 13 * wind - 12 * hit, -3 - 8 * wind + 3 * move - 11 * hit)
		bones[0] = axis
		bones[1] = elbow
		bones[2] = nearhand
		if archer:
			nearhand = chest + Vector2(59 - 65 * wind + 51 * hit, -12 - 11 * wind + move * 16)
			bones[1] = axis + Vector2(-43 - 28 * wind + 65 * hit, 28 - 35 * wind)
			bones[2] = nearhand
		if iron:
			nearhand = (
				axis
				+ Vector2(-43 - 33 * stride + 129 * hit + 55 * pressure, 103 - 44 * wind - 71 * hit - 51 * pressure)
			)
			axis += Vector2(-42, -7)
			if axe:
				nearhand = chest + Vector2(-7 - 17*stride - 41*wind + 83*hit, 64 - 127*wind)
			else:
				nearhand += Vector2(10 + 43*brace, -30*brace)
			bones[0] = axis
			bones[1] = hinge(axis, nearhand, 74, 78, 1)
			bones[2] = nearhand

	func skeleton_leg(i):
		var p = joint_l[i]
		var col = Color("c5c1c4") if !i else Color.WHITE
		var angle1 = feet[i].tilt
		# Femur, shin and complete painted foot use their own pivots.
		bonepoly("femur", Vector2(197, 257), Vector2(242, 301), p[0], p[1], col)
		bonepoly("tibia", Vector2(244, 316), Vector2(265, 364), p[1], p[2], col)
		cut("foot", Vector2(1059, 356), p[2], angle1, Vector2.ONE, col)

	func arm(p, q, r, col, near = false):
		bonepoly("upper_arm", Vector2(200, 170), Vector2(162, 207), p, q, col)
		bonepoly("forearm", Vector2(160, 209), Vector2(138, 254), q, r, col)
		if near && !archer:
			cut("fist", Vector2(138, 259), r, (r - q).angle() - 1.9, Vector2(.99, .99), col)
		else:
			cut("hand", Vector2(287, 225), r, 0, Vector2(.90, .90), col)

	func headbone(p, ang):
		if broken > 0:
			# Loose skull leaves the spine, then skips once along the road.
			var roll := smoothstep(.05, 1., broken)
			var tumble := Vector2(-332*roll, -231 + 174*roll - 92*sin(PI*roll))
			p = p.lerp(tumble.rotated(1.29*broken), roll)
			ang -= roll * 3.6
			if anchors != null:
				var old: Transform2D = anchors.head
				var next := world*Transform2D(ang,p)
				var delta := next*old.affine_inverse()
				anchors.head = next
				anchors.brow = delta*anchors.brow
				anchors.jaw = delta*anchors.jaw
		if archer and enemy:
			cut("foe_hood", Vector2(180, 834), p, ang, Vector2(-1.08, 1.08))
		elif archer:
			cut("archer_skull", Vector2(1008, 151), p, ang, Vector2(1.02, 1.02))
		else:
			cut("skull", Vector2(207, 144), p, ang)
		if enemy and broken < .5:
			var eye = p + (Vector2(-10, -46) if archer else Vector2(22, -45)).rotated(ang)
			dot(eye, 10, Color("bc2d29"))
			dot(eye, 5, Color("ffb17d"))
			dot(p + (Vector2(31, -46) if archer else Vector2(58, -57)).rotated(ang), 6, Color("ff6251"))

	# Wing-local distances are fractions of the painted cut. All strands use
	# the parent wing's own texture, rotation and opacity, including the far wing.
	static func lace_wing(canvas: CanvasItem, xf: Transform2D, texture: Texture2D,
			flat: PackedVector2Array, tint: Color, bat := false) -> void:
		var knuckle := Vector2(.60,.13) if bat else Vector2(.71,.10)
		var tips := [Vector2(.14,.20),Vector2(.19,.79),Vector2(.55,.95),Vector2(.90,.64)] if bat else [
			Vector2(.10,.38),Vector2(.14,.84),Vector2(.54,.93),Vector2(.91,.79)]
		var silk := Color("d3eaf5c7")*tint
		for i in 3:
			var start: Vector2 = tips[i]
			var end: Vector2 = tips[i+1]
			for depth in [.39,.68]:
				var p := xf*knuckle.lerp(start,depth)
				var q := xf*knuckle.lerp(end,depth)
				var n := (q-p).orthogonal().normalized()*xf.x.length()*.0065
				canvas.draw_primitive([p+n,q+n,q-n,p-n],[silk],flat,texture)
			var a := xf*knuckle.lerp(start,.39)
			var b := xf*knuckle.lerp(end,.68)
			var normal := (b-a).orthogonal().normalized()*xf.x.length()*.004
			canvas.draw_primitive([a+normal,b+normal,b-normal,a-normal],[silk],flat,texture)

	func wings():
		var f = sin(phase * TAU - .44)
		var flap = (.35 * f - .18) * move - .2 * wind + .10 * hit
		var base = chest + Vector2(-24, -14).rotated(angle)
		for i in 2:
			var sz = 1.50 if i == 0 else 1.96
			cut(
				"wing",
				Vector2(105, 84),
				base,
				flap + .26 * i,
				Vector2(sz, sz),
				Color("c5cde1") if i == 0 else Color.WHITE
			)
			var surface := Transform2D(flap+.26*i,Vector2.ONE*sz,0,base)
			surface = surface.translated_local(Vector2(-93,-72)).scaled_local(Vector2(99,93))
			if laced:
				var uv := (CUTS.alpha_mane[0].position+Vector2(97.5,116.5))/SHEET.get_size()
				lace_wing(canvas,surface,SHEET,PackedVector2Array([uv,uv,uv,uv]),body_tint)
			if anchors != null:
				anchors.wing = world*(surface*Vector2(.65,.58))
		for i in 3:
			var p = base + Vector2(-4 + 4 * i, -9 + 7 * i)
			line(p, p + Vector2(-9, 9), TEAL, 3.3)

	func wing_arm(joints: Array, side: float):
		var beat := move * sin(TAU * phase + .35) * side
		var sweep := move * cos(TAU * phase) * side + .25 * rest
		var upper := .20 + .14 * beat + .32 * wind - .16 * hit + .15 * recoil
		var fore := -.39 + .16 * sweep - .35 * wind + .47 * hit
		if side < 0:
			upper = -.21 + .13 * beat + .16 * wind - .05 * hit
			fore = .18 + .23 * sweep + .22 * wind - .44 * hit
		joints[0] = chest + Vector2(13 * side, -13).rotated(angle)
		joints[1] = joints[0] + Vector2(57 * side * cos(upper), 57 * sin(upper))
		joints[2] = joints[1] + Vector2(56 * side * cos(fore), 56 * sin(fore))

	# Fan the original watercolor panels from the elbow. The two finger
	# bones follow the wrist with softer motion at their trailing tips.
	func arm_web(shoulder: Vector2, elbow: Vector2, wrist: Vector2, near: bool):
		var side := 1. if near else -1.
		var flank := hip + Vector2(13 * side, 1).rotated(angle)
		var flutter := 7 * move * sin(TAU * phase - .5) * side + 3 * rest
		var inner := flank.lerp(wrist, .33) + Vector2(-4, 60 + flutter)
		var outer := flank.lerp(wrist, .81) + Vector2(6 * side, 73 + flutter)
		var tips := [flank, inner, outer, wrist]
		var coords := [Vector2(126,125), Vector2(94,129), Vector2(44,127), Vector2(48,53)]
		var src: Vector2 = CUTS.wing[0].position
		var scale := SHEET.get_size()
		var center := (src+Vector2(115,28))/scale
		var tint := body_tint * (Color(1.18, .99, 1.24) if near else Color("d4c3f3"))
		var last := shoulder
		var uv := (src+Vector2(132,65))/scale
		var rim := PackedVector2Array([shoulder])
		for i in 4:
			var end: Vector2 = tips[i]
			var start := last
			var start_uv := uv
			var end_uv: Vector2 = (src+coords[i])/scale
			var steps := 1 if i == 0 else 4
			for j in range(1,steps+1):
				var u := float(j)/steps
				var curve := u * (1.-u)
				var point := start.lerp(end,u).lerp(elbow, .83 * curve)
				var sample_uv := start_uv.lerp(end_uv,u).lerp(center, .40 * curve)
				canvas.draw_primitive([elbow,last,point,elbow],[tint],[center,uv,sample_uv,center],SHEET)
				rim.append(point)
				last = point
				uv = sample_uv
		lines(rim,Color("302134"),4.)
		for tip: Vector2 in [inner,outer]:
			line(elbow,tip,Color("39283e"),5.)
			line(elbow,elbow.lerp(tip,.94),Color("c29eb5") if near else Color("9b829e"),2.4)
		if laced:
			for i in 3:
				line(elbow.lerp(tips[i],.48),elbow.lerp(tips[i+1],.53),Color("c9e6f0cb"),1.8)
		for i in 3:
			var seam := shoulder.lerp(elbow,.27+.19*i)
			line(seam+Vector2(-3,9),seam+Vector2(3,15),TEAL,2.6)
		if near and anchors != null:
			anchors.wing = world*elbow.lerp(inner,.43)

	func scarf(p):
		var flap = sin(t * 7 + move * 1.2) * (7 + 8 * move) - 12*hit
		var points = PackedVector2Array(
			[
				p + Vector2(35, 0),
				p + Vector2(9, 18),
				p + Vector2(-32, 26),
				p + Vector2(-100, 12 + flap),
				p + Vector2(-79, 4 + flap),
				p + Vector2(-99, -12 + flap),
				p + Vector2(-36, 0),
				p + Vector2(3, 6)
			]
		)
		fill(points, Color("833e37"))
		lines(points, Color("422e35"), 2)
		lines(
			PackedVector2Array([p + Vector2(-85, 1 + flap), p + Vector2(-18, 12), p + Vector2(26, 4)]),
			Color("c86d53"),
			5
		)

	func boneskin():
		var far = chest + Vector2(16, -14)
		var alt = cos(TAU * phase - .24) * move
		var upper = .09 - .65 * alt + .29 * hit
		var e = far + Vector2(0, 55).rotated(upper)
		var hand = e + Vector2(0, 50).rotated(upper - .85 - .3 * alt)
		if membrane:
			far = far_wing[0]
			e = far_wing[1]
			hand = far_wing[2]
			arm_web(far,e,hand,false)
			arm_web(bones[0],bones[1],bones[2],true)
		elif running:
			var amp = cos(TAU * phase + .16) * move
			upper = .09 - .55 * brace + .12 * move - .82 * amp + .29 * hit
			e = far + Vector2(0, 55).rotated(upper)
			hand = (
				e + Vector2(0, 50).rotated(upper - .85 - .61 * brace - .44 * move + .19 * sin(TAU * phase + .21) * move)
			)
		if winged and not membrane and anchors == null:
			wings()
		if archer or spear:
			hand = bowarm
			e = hinge(far, hand, 64, 67, 1)
		if not (archer and replace_torso):
			arm(far, e, hand, Color("c4bec1"))
		if membrane and anchors != null:
			# The silk sac and shell must remain visible over the trailing web.
			layer("back")
		skeleton_leg(0)
		cut("pelvis", Vector2(210, 245), hip, angle * .36)
		skeleton_leg(1)
		# The motion follows the silhouette of the source study, including the small jaw.
		if replace_torso:
			layer("torso")
		else:
			cut("ribs", Vector2(211, 245), hip, angle)
		if anchors != null:
			layer("chest")
		if archer and replace_torso:
			arm(far,e,hand,Color("c4bec1"))
		if spear:
			scarf(head + Vector2(0, 7))
		headbone(head, neckangle)
		if anchors != null:
			layer("head")
		if spear:
			cut("foe_spear", Vector2(223, 231), nearhand, spear_angle(), Vector2(-1.16, 1.16))
			cut("hand", Vector2(287, 225), hand, spear_angle(), Vector2(.96, .96))
		if archer:
			var h = hand
			var top = h + Vector2(-44, -94)
			var bottom = h + Vector2(-44, 100)
			var string = nearhand if !release else (h - Vector2(44, 0))
			if !release:
				line(string, h + Vector2(28, 0), Color("c6ae86"), 4)
				fill(
					PackedVector2Array([h + Vector2(25, -7), h + Vector2(47, 0), h + Vector2(24, 7)]), IVORY
				)
			lines(PackedVector2Array([top, string, bottom]), Color("efd9aa"), 2)
			# Painted limbs of the bow, separated at its grip.
			cut("bow_top", Vector2(1140, 165), h + Vector2(0, 1), 0)
			cut("bow_base", Vector2(1138, 194), h + Vector2(0, 9), 0, Vector2(1, .86))
			line(h + Vector2(-3, -15), h + Vector2(-3, 19), Color("91683f"), 9)
		if anchors != null:
			layer("pre_near_arm")
		arm(bones[0], bones[1], bones[2], Color.WHITE, true)

	func plated():
		var tint = Color("b49691") if enemy else Color.WHITE
		var q = chest
		for i in 2:
			var p = joint_l[i]
			var f = p[2]
			var shade1 = Color("b4adb0") if !i else Color.WHITE
			var tilt = (p[1] - p[0]).angle() - 1.45
			cut("greave_thigh", Vector2(1089, 680), p[0], tilt, Vector2(1.1, 1.16), tint * shade1)
			cut("greave_shin", Vector2(1108, 728), p[1], (f - p[1]).angle() - 1.29, Vector2(.91, 1.24), tint * shade1)
			cut("greave_foot", Vector2(1111, 754), f, feet[i].tilt * .6, Vector2(.91, .96), tint * shade1)
		var far = q + Vector2(45, 5)
		var hand = far + Vector2(58 + 48 * hit - 23 * wind + 19 * swing_value(), 54 - 31 * hit - 20 * brace)
		var cleave := -.18 - 1.37*wind + .70*hit - .13*landing - .22*recoil
		if axe:
			hand = nearhand + Vector2(85, 0).rotated(cleave - .39)
		metal(far, hinge(far, hand, 74, 78, 1), hand, tint * .9)
		if replace_torso:
			layer("torso")
		else:
			cut("cuirass", Vector2(1046, 676), hip, angle, Vector2.ONE, tint)
		if anchors != null:
			layer("chest")
		var helmet = q + Vector2(-1, -32)
		if axe:
			cut("foe_helm", Vector2(529, 174), helmet, neckangle + .53*angle, Vector2(-1.15, 1.15))
			cut("foe_axe", Vector2(567, 236), nearhand, cleave, Vector2(-1.03, 1.03))
			cut("steel_glove", Vector2(1177, 686), hand, cleave, Vector2.ONE, tint)
		else:
			cut("helm", Vector2(1058, 586), helmet, neckangle + .53 * angle, Vector2.ONE, tint)
		if anchors != null:
			layer("head")
			layer("pre_near_arm")
		metal(bones[0], bones[1], nearhand, tint)
		cut("pauldron", Vector2(972, 562), q + Vector2(-51, -17 - 23 * hit), angle - .25 * hit, Vector2.ONE, tint)

	func swing_value():
		return move * sin(phase * TAU)

	func metal(top, mid, bottom, col):
		var f = (mid - top).angle() - 2.1
		cut("steel_arm", Vector2(951, 606), top, f, Vector2(.96, 1.1), col)
		cut("steel_cuff", Vector2(917, 646), mid, (bottom - mid).angle() - .68, Vector2(.87, .93), col)
		cut("steel_glove", Vector2(1177, 686), bottom, 0., Vector2(1.17, 1.14), col)

	const SPIDER_HIPS := [Vector2(-39,10), Vector2(-19,13), Vector2(23,22), Vector2(43,1),
		Vector2(-40,14), Vector2(-28,23), Vector2(-6,23), Vector2(13,27)]
	const SPIDER_TOES := [Vector2(-73,-16), Vector2(-45,-10), Vector2(49,-12), Vector2(78,-25),
		Vector2(-63,-4), Vector2(-43,-1), Vector2(-12,-1), Vector2(20,-5)]
	const HOUND_STANCE := [-105,-57,62,110]
	const HOUND_ORDER := [0,2,1,3]

	func arachnid():
		var hard = sin(phase * TAU) * move
		var b = Vector2(14 * hit - wind * 9 - 7 * recoil, -66 + absf(hard) * 3 + 14 * wind - 9 * hit + 6 * recoil)
		var tilt = .032 * hard + hit * .17 - .19 * wind
		var tuck = Vector2(1. + .13*wind - .05*hit, 1. - .28*wind + .12*hit)
		var face = b + (Vector2(31, 14)*tuck).rotated(tilt)
		if anchors != null:
			sockets(b + (Vector2(-33,-5)*tuck).rotated(tilt), b, tilt, face, tilt, Vector2(1,-1)*tuck, Vector2(7,15)*tuck, b, face)
			anchors.back = world * Transform2D(tilt, b + (Vector2(-17,-32)*tuck).rotated(tilt))
			layer("back")
		for side in 2:
			for i in 4:
				var k = i + side * 4
				var start = b + SPIDER_HIPS[k]
				var phase1 = fposmod(phase + i * .5 + side * .22 + .07 * i, 1.)
				# These eight legs end at the toe. No ankle roll or knee
				# pivot from the biped foot solver is consumed here.
				var sole := sole_at(phase1,pitch,12.,-4.) if move > 0. else Vector2.ZERO
				var end: Vector2 = SPIDER_TOES[k] + sole * move
				end += Vector2(travel_dir.x - 1., travel_dir.y) * sole.x * move * cross_weight
				var knee = (
					start.lerp(end, .28) + Vector2(5 * signf(end.x - start.x), -17 + sin(phase1 * TAU) * 3 * move)
				)
				var d = end - knee
				if k == 7 and anchors != null:
					anchors.near_arm = world * Transform2D(d.angle(), end)
					layer("pre_near_arm")
				# Short coxa runs directly into the painted, curved leg segment.
				line(start, knee, Color("10141f"), 14)
				line(start, knee, Color("45424e"), 10)
				var sgn = 1 if end.x > knee.x else -1
				var col = Color.WHITE if side == 1 else Color("c8c5d2")
				var rot = Vector2(14 * sgn, 38).angle_to(d)
				var z = d.length() / 40.5
				cut("spider_leg", Vector2(316, 134), knee, rot, Vector2(sgn * clampf(z, .91, 1.1), z), col)
			if side == 0:
				if enemy:
					cut("foe_spider", Vector2(524, 518), b, tilt, Vector2(-.57,.56)*tuck)
				else:
					cut("spider", Vector2(304, 109), b, tilt, tuck)
				if anchors != null:
					layer("chest")
					layer("head")
		for i in 2:
			var offset = Vector2(18+15*i, 12-i*2) if enemy else Vector2(31+17*i, 17-i*6)
			var p = b + (offset*tuck).rotated(tilt)
			spot(p, 11, 11, Color(1,.15,.04,.54) if enemy else Color(.50,.88,1,.24))

	func hound():
		# Separate back assembly, paws and head. Paw heights follow offset phases.
		var q = TAU * phase
		var flight := smoothstep(.36, .90, hit)
		var lean = sin(q + .6) * move * .08 + .23 * wind - .18 * flight + .13*landing
		var height = -94 + move * 10 * cos(q) + 22 * wind - 39 * flight + 10 * recoil + 16*landing
		var center = Vector2(-6 + hit * 46 - 23 * wind - 21 * recoil, height)
		var pelvis = center + Vector2(-58, 10).rotated(lean)
		var chest2 = center + Vector2(69, 12).rotated(lean)
		var lead := -10. + 6.*hit if enemy else 23. + 17.*hit
		var h = chest2 + Vector2(lead - wind * 5, -31 + sin(q) * 7 * move - 9 * recoil)
		var look = lean * .6 + hit * .31 - .16 * wind
		if anchors != null:
			sockets(pelvis, chest2, lean, h, look, Vector2(55, 4), Vector2(79, 34), chest2, chest2)
			anchors.back = world * Transform2D(lean, center + Vector2(-15,-54).rotated(lean))
			layer("back")
		cut(
			"foe_wolf_tail" if enemy else "wolf_tail",
			Vector2(933,181) if enemy else Vector2(155, 608),
			pelvis + Vector2(16, -26),
			lean + .20 * sin(q - .54) * move - .22,
			Vector2(-1.28,1.02) if enemy else Vector2(1.04, 1.04)
		)
		for j in HOUND_ORDER:
			if j == 1:
				if enemy:
					cut("foe_wolf_body", Vector2(858,203), center, lean, Vector2(-1.04,.93))
				else:
					cut("wolf_body", Vector2(181, 622), center, lean, Vector2(1.07, 1.04))
				if anchors != null:
					layer("chest")
			var front = j >= 2
			var near1 = j % 2 == 1
			var f = fposmod(phase + (.5 if front else 0) + (.12 if near1 else 0), 1)
			var rt = (chest2 if front else pelvis) + Vector2(10 if near1 else -8, 4)
			var arc = clampf((f - .31) / .69, 0., 1.)
			var x = (
				HOUND_STANCE[j] * (1 - move)
				+ (
					(
						(-91 if !front else 79)
						+ pitch * (.31 - 2 * f + 2 * smoothstep(0., 1., arc))
						+ (8 if near1 else -8)
					)
					* move
				)
			)
			var toe = Vector2(x + hit * (71 if front else 7),
				-11 - 36 * move * pow(maxf(0, sin(arc * PI)), 1.2)
				- flight * (56 if front else 31) - (7 if !near1 else 0))
			toe += (travel_dir-Vector2.RIGHT) * (x - (79 if front else -91)) * move * cross_weight
			var joint = hinge(rt, toe, 49, 61, 1 if front else -1)
			if anchors != null and j == 3:
				anchors.near_arm = world * Transform2D((toe-joint).angle(), toe)
				layer("pre_near_arm")
			var col = Color.WHITE if near1 else DEEP
			if enemy:
				# Brown flank, shoulder and paws overlap at the joint.
				var upper = Vector2(3,46) if front else Vector2(-16,49)
				var limb_scale = clampf(rt.distance_to(joint)/upper.length(),.75,1.38)
				cut("foe_wolf_shoulder" if front else "foe_wolf_thigh",
					Vector2(842,202) if front else Vector2(914,201), rt,
					upper.angle_to(joint-rt), Vector2(-.97,limb_scale), col)
				var stride = Vector2(43, 61) if front else Vector2(-20, 53)
				var s = clampf(toe.distance_to(joint)/stride.length(),.72,1.65)
				cut("foe_wolf_front" if front else "foe_wolf_rear",
					Vector2(804,305) if front else Vector2(950,296), toe,
					stride.angle_to(toe-joint), Vector2(-s,s), col)
				continue
			fur_limb(rt, joint, front, col)
			var ref0 = Vector2(269, 648) if front else Vector2(113, 654)
			var ref1 = Vector2(334, 687) if front else Vector2(64, 689)
			var poly = "front_paw" if front else "rear_paw"
			var limb = ref1 - ref0
			var d = toe - joint
			var angle1 = limb.angle_to(d)
			var factor = clampf(d.length() / limb.length(), .77, 1.28)
			cut(poly, ref1, toe, angle1, Vector2(factor, factor), col)
		if enemy:
			cut("foe_wolf_head", Vector2(804,177), h, look, Vector2(-1.18,1.15))
			dot(h + Vector2(49,-14).rotated(look), 5, Color("ff6346"))
		else:
			cut("wolf_head", Vector2(280, 588), h, look)
		if anchors != null:
			layer("head")

	func giant_pose():
		var q = TAU * phase
		var thump = sin(2 * q - .44) * move
		var settle = sin(2.7 * t)
		hip = Vector2(
			-8. + 8 * move * cos(q) - 32. * pound + 10. * wind - 13. * hit,
			-197. + thump * 9. + settle * 3. + 51. * pound - 13. * rise + 94. * broken + 34. * recoil
			+ 18. * landing * float(pound > 0)
		)
		bend = (
			.026 * settle
			+ .046 * move * sin(q)
			+ .13 * wind
			- .22 * hit
			+ .092 * recoil
			+ .22 * rise
			- .42 * pound
			- .64 * broken
		)
		for k in 2:
			var f = foot_at(k == 0, phase, pitch, 31., 1., feet[k])
			var dx = -69 if k == 0 else 68
			var toe = Vector2(dx - f.sole.x * move, f.sole.y * move + (-7 if k == 0 else 0))
			var start = hip + Vector2(-52 if k == 0 else 59, 20)
			var ankle = toe + Vector2(0, -32)
			var knee = hinge(start, ankle, 87., 87., 1)
			f.sole = toe
			f.plant = f.plant or move < .05
			f.tilt *= .51 * move
			joint_l[k][0] = start
			joint_l[k][1] = knee
			joint_l[k][2] = ankle

	func link(points, b, e, p, q, tint = Color.WHITE, width = 1.):
		var h = e - b
		var end = q - p
		var length = clampf(end.length() / h.length(), .78, 1.24)
		cut(points, b, p, h.angle_to(end), Vector2(width, length), tint)

	func socket(p, r):
		dot(p, r, Color("201e22"))
		dot(p, r - 4, Color("484242"))

	func boot(k):
		var j = joint_l[k]
		var c = Color(.83, .87, .94) if k == 0 else Color.WHITE
		socket(j[0], 35)
		link("giant_thigh", Vector2(217, 304), Vector2(175, 371), j[0], j[1], c, 1.10)
		link("giant_shin", Vector2(172, 371), Vector2(180, 449), j[1], j[2], c)
		cut("giant_knee", Vector2(174, 371), j[1], 0, Vector2.ONE, c)
		cut("giant_foot", Vector2(170, 451), j[2], feet[k].tilt, Vector2.ONE, c)

	func fist(start, near):
		var c = Color.WHITE if near else Color(.71, .77, .83)
		var stride = sin(phase * TAU + .7) * move * (1 if near else -1)
		var point = start + Vector2(-25 + 53 * stride, 218 - 13 * absf(stride))
		if !near:
			point = start + Vector2(-56 + 43 * stride + 22 * rise, 187 - 32 * rise)
			point += Vector2(-38 * hit, -20 * hit)
		else:
			point = point.lerp(start + Vector2(98, -61), wind)
			point = point.lerp(start + Vector2(-206, -7), hit)
			point = point.lerp(start + Vector2(120, -140), rise)
			point.x += 97. * sin(rise * PI) * (1. - smoothstep(-.04, .48, pound))
			point = point.lerp(Vector2(-181, -51), pound)
		point = point.lerp(Vector2(-160 if near else -236, -56), broken)
		var joint = hinge(start, point, 111., 141., -1 if near else 1)
		if near and anchors != null:
			anchors.near_arm = world * Transform2D((point-joint).angle(), point)
			layer("pre_near_arm")
		socket(start, 36)
		socket(joint, 39)
		link("giant_arm", Vector2(367, 136), Vector2(408, 224), start, joint, c, 1.10)
		var cuff = point.lerp(joint, .12)
		var turn = Vector2(-39, 103).angle_to(point - joint)
		cut("giant_fist", Vector2(365, 342), point, turn * .72, Vector2(1.06, 1.07), c)
		link("giant_cuff", Vector2(406, 231), Vector2(381, 320), joint, cuff, c, 1.15)
		if near:
			cut("giant_near", Vector2(346, 127), start, bend - .37 * rise - .13 * wind, Vector2(1.05, 1.05))
		else:
			cut("giant_far", Vector2(136, 142), start, bend, Vector2.ONE, c)

	func draw_giant():
		var far = hip + Vector2(-98, -146).rotated(bend)
		var near = hip + Vector2(91, -145).rotated(bend)
		var furnace = hip + Vector2(-28, -63).rotated(bend)
		var look = hip + Vector2(-31, -184).rotated(bend)
		var face = bend * .46 + sin(t * 2.7) * .026 + .08 * rise - .25 * pound - .22 * broken
		if anchors != null:
			sockets(hip, furnace, bend, look, face, Vector2(-12,-14), Vector2(-12,18), near, near)
			anchors.back = world * Transform2D(bend, near)
			layer("back")
		boot(0)
		fist(far, false)
		boot(1)
		cut("giant_hip", Vector2(247, 280), hip, bend * .45)
		cut("giant_chest", Vector2(245, 278), hip, bend, Vector2(1.06, 1.04))
		var a1 = (.36 + .06 * sin(t * 9) + heat * .58) * (1. - broken)
		spot(furnace, 123, 96, Color(1, .26, .012, a1))
		spot(furnace, 65, 50, Color(1, .61, .09, a1 * .68))
		if anchors != null:
			layer("chest")
		cut("giant_head", Vector2(212, 96), look, face, Vector2(1.03, 1.03))
		for v in [Vector2(-24, -12), Vector2(5, -14)]:
			spot(look + v.rotated(face), 24, 19, Color(1, .24, .02, .60 + .38 * heat))
		if anchors != null:
			layer("head")
		fist(near, true)
