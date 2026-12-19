extends Sprite2D
## Keep the painted camp row at actual display resolution. Counts, progress,
## warnings and hit regions still come directly from each gameplay snapshot.
const Art = preload("res://army/view/army_theme.gd")
const Actors = preload("res://army/view/army_actors.gd")
const AREA := Vector2(692,94)
var cache := SubViewport.new()
var canvas := Node2D.new()
var rows := []
var combat := false
var command := false
var switch_on := false
var strip := {}
const COMMAND_WIDTH := 94
const COMMAND_X := 112
var requested := false
# Six visible selection faces and at most two per saved squad.
const TILE := 72
const COLUMNS := 7
var faces := SubViewport.new()
var portraits := Node2D.new()
var stamps := []
var cursor := 0


func _init() -> void:
	hide()
	show_behind_parent = true
	centered = false
	position = Vector2(14,614)
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = blend
	cache.disable_3d = true
	cache.transparent_bg = true
	cache.gui_disable_input = true
	cache.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(cache)
	cache.add_child(canvas)
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	canvas.draw.connect(_paint)
	texture = cache.get_texture()
	faces.disable_3d = true
	faces.transparent_bg = true
	faces.gui_disable_input = true
	faces.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(faces)
	faces.add_child(portraits)
	portraits.texture_filter = canvas.texture_filter
	portraits.draw.connect(_paint_faces)


func sync(u, in_battle: bool) -> void:
	var data: Array = u.view.city.barracks if in_battle else u.prep.barracks
	var next := []
	for b in data:
		var c: Dictionary = b.card if in_battle else (u.workshop._resolved(u.prep,b.card_id) if b.card_id else {})
		var kind: String = c.get("kind","")
		var organs: Array = c.get("organs",[])
		next.append([kind,organs,u.creation_variants(kind,organs) if kind else {},b.policy,b.behavior])
	var density := maxf(1.,float(u.get_viewport().size.y)/u.get_viewport_rect().size.y)
	var live: bool = u.command_rules() and in_battle
	var enabled: bool = live and u.field.command_mode
	var selection: Dictionary = u.hud.field_ui.command_selection(u) if live else {}
	var area := Vector2(u.width,AREA.y) if live else AREA
	var pixels := Vector2i((area*density).ceil())
	if command!=u.command_rules() or combat!=in_battle or next!=rows or cache.size!=pixels or enabled!=switch_on or strip!=selection:
		strip = selection.duplicate(true)
		switch_on = enabled
		command = u.command_rules()
		combat = in_battle
		rows = next.duplicate(true)
		cache.size = pixels
		canvas.scale = Vector2(pixels)/area
		scale = Vector2.ONE/canvas.scale
		cache.render_target_update_mode = SubViewport.UPDATE_ONCE
		canvas.queue_redraw()
	cursor = 0
	requested = true


# Batch only the art. Counts, orders and selection rings stay live.
func face(u,row: Dictionary,r: Rect2) -> void:
	if not is_inside_tree() or cursor>=COLUMNS*2 or u.actors_script!=Actors:
		u.portrait(row,r)
		return
	var tile := ceili(TILE*canvas.scale.y)
	if faces.size!=Vector2i(tile*COLUMNS,tile*2):
		faces.size = Vector2i(tile*COLUMNS,tile*2)
		portraits.scale = Vector2.ONE*tile/TILE
		stamps.clear()
	var organs: Array = row.get("organs",[])
	var signature := [row.kind,organs,u.creation_variants(row.kind,organs),r.size]
	var source := Rect2(Vector2(cursor%COLUMNS,floori(float(cursor)/COLUMNS))*TILE+Vector2.ONE*4,r.size)
	if cursor==stamps.size() or stamps[cursor][0]!=signature:
		stamps.resize(cursor+1)
		stamps[cursor] = [signature.duplicate(true),source]
		portraits.queue_redraw()
		faces.render_target_update_mode = SubViewport.UPDATE_ONCE
	u.draw_texture_rect_region(faces.get_texture(),r,portraits.transform*source)
	cursor += 1


func _paint_faces() -> void:
	for stamp in stamps:
		var data: Array = stamp[0]
		Actors.draw_portrait(portraits,data[0],data[1],stamp[1],false,false,data[2])


func card_width() -> int:
	return 103 if combat and rows.size()>4 else 129


func card_split() -> int:
	return 54 if combat and rows.size()>4 else 72


func _command_card(u,r: Array,index: int) -> void:
	var x := (COMMAND_X-14 if combat else 4)+(COMMAND_WIDTH+7)*index
	var box := Rect2(x,4,COMMAND_WIDTH,86)
	Art.thin_plate(canvas,box,Art.SLATE_GLASS,Art.HAIRLINE)
	if r[0]:
		Actors.draw_portrait(canvas,r[0],r[1],Rect2(x+5,9,65,69),false,false,r[2])
	else:
		Art.action_icon(canvas,"plus",Rect2(x+27,28,34,34),u.MUTED)
	if r[3]=="stop":
		canvas.draw_rect(box.grow(-3),Color("0912227d"))
		Art.action_icon(canvas,"stop",Rect2(x+5,53,25,25),u.GOLD)
	var tip := Vector2(x+67,36)
	canvas.draw_circle(tip+Vector2(7,-11),16,Color("08131be8"))
	canvas.draw_line(tip,tip-Vector2(0,23),u.CREAM,2.3,true)
	canvas.draw_colored_polygon([tip+Vector2(0,-23),tip+Vector2(18,-20),tip+Vector2(14,-15),
		tip+Vector2(18,-10),tip+Vector2(0,-12)],u.GOLD)
	if combat:
		canvas.draw_circle(Vector2(x+74,64),15,u.INK)
		canvas.draw_rect(Rect2(x+7,82,80,3),u.EDGE)


func _paint_command(u) -> void:
	var tint: Color = u.ICE if switch_on else u.GOLD
	u.hud._plate(canvas,Rect2(4,4,86,86),Color("17445b") if switch_on else u.INK,tint)
	Art.action_icon(canvas,"focus",Rect2(25.5,12.5,43,43),tint)
	u.draw_label_on(canvas,"指挥",47,70,19,tint,true)
	if not strip:
		return
	for face_data in strip.faces:
		var p := Vector2(face_data[0]+32,661)-position
		canvas.draw_circle(p,32,u.INK)
		canvas.draw_arc(p,32,0,TAU,40,u.ICE,2,true)
		Actors.draw_portrait(canvas,face_data[1],face_data[2],Rect2(p-Vector2(28,29),Vector2(56,56)),false,false,face_data[3])
		canvas.draw_circle(p+Vector2(21,21),14,u.INK)
		u.draw_label_on(canvas,str(face_data[4]),p.x+21,p.y+21,18,u.ICE)
	var x: float = strip.x-position.x
	if strip.more:
		u.hud._plate(canvas,Rect2(x-58,17,51,60),u.INK,u.EDGE)
		Art.action_icon(canvas,"next",Rect2(x-51,29,36,36),u.CREAM)
	u.hud._plate(canvas,Rect2(x,16,103,62),u.INK,u.EDGE)
	Art.action_icon(canvas,"retreat",Rect2(x+12,32,30,30),u.ICE)
	canvas.draw_line(Vector2(x+36,33),Vector2(x+36,61),u.ICE,2)
	u.draw_label_on(canvas,"撤回",x+70,47,18,u.CREAM)
	u.hud._plate(canvas,Rect2(x+111,16,58,62),u.INK,u.EDGE)
	Art.action_icon(canvas,"close",Rect2(x+122,29,36,36),u.CREAM)


func _paint() -> void:
	var u = get_parent()
	if command and combat:
		_paint_command(u)
	var width := card_width()
	var split := card_split()
	var compact := width==103
	for i in rows.size():
		var r: Array = rows[i]
		if command:
			_command_card(u,r,i)
			continue
		var x := 4+(width+8)*i
		Art.thin_plate(canvas,Rect2(x,4,width,86),Art.SLATE_GLASS,Art.HAIRLINE)
		if r[0]:
			Actors.draw_portrait(canvas,r[0],r[1],Rect2(x+(2 if combat else 4),10,50 if compact else 66,68),false,false,r[2])
		else:
			Art.action_icon(canvas,"plus",Rect2(x+20,31,32,32),u.MUTED)
		if combat or r[0]:
			Art.action_icon(canvas,r[3],Rect2(x+split+9,12,32,32),u.RED if r[3]=="stop" else u.ICE)
			Art.action_icon(canvas,r[4],Rect2(x+split+9,49,32,32),u.CREAM)
		if combat:
			canvas.draw_line(Vector2(x+split,13),Vector2(x+split,81),u.EDGE)
			canvas.draw_circle(Vector2(x+split-19,67),16,u.INK)
