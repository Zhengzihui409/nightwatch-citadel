extends Node2D
## Retain the large static field and its brushwork separately from moving rigs.
## No roads or tactical geometry in a backdrop. Every solid starts as a sim rect.
const Landscape = preload("res://army/view/army_landscape.gd")
const Citadel = preload("res://army/view/army_citadel.gd")
const Ink = preload("res://army/view/army_ink.gd")
const Art = preload("res://army/view/army_theme.gd")
const PAINT := preload("res://army/view/army_field_floor.gdshader")
const YARD := preload("res://army/art/v11/citadel_courtyard.webp")
const CUTS := preload("res://army/art/v11/battle_valley.webp")
const HALO := preload("res://art/halo.svg")
const SCALE := Vector2(1.68,1.04)
const FROST := Color("8af5ff")
const FIRE := Color("ff745e")
const GOLD := Color("ffd697")
const DARK := Color("172333")
# Individual stones and plant silhouettes on the 650 x 365 reference proof.
const CLIPS := [
	[25,340,33,324,42,314,55,312,70,317,78,329,83,335,73,344,58,348,39,347],
	[65,348,77,335,94,331,104,335,119,341,130,357,116,362,89,362,73,356],
	[369,331,375,323,391,320,399,315,407,315,419,325,425,331,408,335,384,336],
	[92,322,100,313,113,312,115,317,129,311,141,320,147,327,137,330,115,327,107,330],
	[564,359,570,335,584,321,591,318,588,337,603,318,617,311,628,306,621,322,610,337,636,330,623,345,615,358],
	[179,359,172,341,186,350,185,339,194,350,202,331,212,327,211,340,227,331,214,350,230,347,220,360],
	[35,210,29,201,39,206,36,196,46,202,47,192,54,203,66,198,58,207,71,202,63,212],
]
var wall := preload("res://army/view/army_rampart.gd").new()
var xf: Transform2D
var land: Rect2
var solids: Array = []
var _key := []
var overview := {}
var _brush := Node2D.new()
var _detail := Node2D.new()
var _deck := Node2D.new()
var _scatter := Scatter.new()
var _streams := []
var _layout := {}
var _margin := Vector2.ZERO
var _random := RandomNumberGenerator.new()
var _deck_random := RandomNumberGenerator.new()
var _rings := {}


func _init() -> void:
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("pigment",YARD)
	_brush.material = paint
	add_child(_brush)
	add_child(_detail)
	# The deck's many brush marks should be culled as one when fighting
	# at the far wall. Keep legacy ordering inside the original shore layer.
	add_child(_deck)
	_deck.draw.connect(func():
		if wall.visible and _streams.size()==2:
			_bridge(_deck,_streams[0],_streams[1]))
	# Separate retained canvases let the renderer cull each flank independently.
	add_child(wall.north_pines)
	add_child(wall.south_brook)
	add_child(wall)
	_brush.draw.connect(_floor)
	_detail.draw.connect(_shore)


func configure(layout: Dictionary, city: Transform2D, width: float, theme: String) -> void:
	var spur: Vector2 = layout.posts[0].pos if layout.posts else layout.gate
	var key := [layout.bounds,layout.gate,layout.camp,layout.obstacles,width,theme,spur]
	if layout.has("wall_x"):
		key.append_array([layout.wall_x,layout.yard,layout.home_obstacles,layout.exits])
	if key == _key:
		return
	_key = key.duplicate(true)
	_layout = layout
	xf = Transform2D(Vector2.RIGHT*SCALE.x,Vector2.DOWN*SCALE.y,city*Citadel.ARCH-layout.gate*SCALE)
	land = xf*layout.bounds
	# Legacy streets use the painted plate. Continuous fields use the
	# simulator's actual yard and the same inverse on either side.
	var to_world := xf.affine_inverse()
	overview = {"bounds":layout.bounds,"gate":layout.gate,"camp":layout.camp,
		"yard":to_world*Rect2(-width,0,width,720),"roads":[],
		"obstacles":layout.obstacles.duplicate(),"water":[]}
	for road in Citadel.road_segments():
		overview.roads.append(PackedVector2Array([to_world*(city*road[0]),to_world*(city*road[1])]))
	var paint := _brush.material as ShaderMaterial
	wall.visible = layout.has("wall_x")
	paint.set_shader_parameter("interior",wall.visible)
	_margin = Vector2(width/SCALE.x+8,300)
	if wall.visible:
		wall.configure(layout,xf)
		overview.yard = layout.yard
		overview.wall_x = layout.wall_x
		overview.home_obstacles = layout.home_obstacles.duplicate()
		overview.exits = layout.exits.duplicate()
		overview.roads.clear()
		for x in [-733,-46]:
			overview.roads.append(PackedVector2Array([Vector2(x,layout.yard.position.y),Vector2(x,layout.yard.end.y)]))
		for y in [265,557,759,1025]:
			overview.roads.append(PackedVector2Array([Vector2(-733,y),Vector2(-46,y)]))
		_margin.x = maxf(_margin.x,absf(layout.yard.position.x)+180.)
		paint.set_shader_parameter("west",layout.yard.position.x)
	paint.set_shader_parameter("pad",_margin)
	paint.set_shader_parameter("bounds",layout.bounds.size)
	paint.set_shader_parameter("gate",layout.gate)
	paint.set_shader_parameter("camp",layout.camp)
	paint.set_shader_parameter("spur",spur)
	overview.wash = paint
	overview.floor_rect = to_world*_floor_rect()
	_streams.clear()
	solids.clear()
	for i in layout.obstacles.size():
		var area: Rect2 = xf*layout.obstacles[i]
		if i in [2,3]:
			_streams.append(area)
			overview.water.append(layout.obstacles[i])
		else:
			solids.append({"box":area,"depth":area.end.y,"stone":i!=0,"rubble":_rubble(area,i!=0)})
	_brush.queue_redraw()
	_detail.queue_redraw()
	_deck.queue_redraw()


func _floor_rect() -> Rect2:
	return land.grow_individual(_margin.x*SCALE.x,_margin.y*SCALE.y,270*SCALE.x,_margin.y*SCALE.y)


func _floor() -> void:
	_brush.draw_texture_rect(YARD,_floor_rect(),false)


func courtyard(c: Node2D, width: float) -> void:
	# Extend the courtyard's north/south edges in shadow beyond the scroll
	# range. Fade the last columns where the arch meets the playable ground.
	var plate := Landscape.plates(width)[0]
	var seam := 128.0
	var src := Rect2(0,0,1.0-seam/width,1)
	var main := plate.grow_side(SIDE_RIGHT,-seam)
	var strip := Rect2(-seam,plate.position.y,seam,plate.size.y)
	var clear := Color(Color.WHITE,0)
	# The same continuous wash runs underneath the whole courtyard.
	# Corner pixels blend back into it even at maximum vertical pan.
	var ghost := Color(Color.WHITE,0.)
	var heights := [0.,.12,.88,1.]
	var paint := [ghost,Color.WHITE,Color.WHITE,ghost]
	for i in 3:
		var t: float = heights[i]
		var span: float = heights[i+1]-t
		var y := main.position.y+t*main.size.y
		var h := span*main.size.y
		Landscape._quad(c,Rect2(main.position.x,y,main.size.x,h),[paint[i],paint[i],paint[i+1],paint[i+1]],
			YARD,Rect2(0,t,src.size.x,span))
		Landscape._quad(c,Rect2(strip.position.x,y,seam,h),[paint[i],clear,clear,paint[i+1]],YARD,
			Rect2(src.end.x,t,seam/width,span))


# Merge irregular brush cutouts once, preserving pigment and winding.
# A draw_polygon per tuft or a texture switch per shadow is costly on GLES.
class Scatter:
	var points := PackedVector2Array()
	var coords := PackedVector2Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()
	var shadows := []
	var retained := []

	func add(index: int, anchor: Vector2, size: float, tint: Color) -> void:
		var stamp: Dictionary = OpenClips.all[index]
		var offset := points.size()
		for i in stamp.indices:
			indices.append(offset+i)
		for p in stamp.points:
			points.append(anchor+p*size)
			colors.append(tint)
		coords.append_array(stamp.uv)

	func flush(c: Node2D) -> void:
		for shade in shadows:
			c.draw_texture_rect(HALO,shade[0],false,Color(DARK,shade[1]))
		shadows.clear()
		if points.is_empty():
			return
		var mesh := bake()
		retained.append(mesh)
		c.draw_mesh(mesh,CUTS)

	func bake() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_TEX_UV] = coords
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		points.clear()
		coords.clear()
		indices.clear()
		colors.clear()
		return mesh


class OpenClips:
	static var all := []

	static func _static_init() -> void:
		for outline in CLIPS:
			var uv := PackedVector2Array()
			var poly := PackedVector2Array()
			for i in range(0,outline.size(),2):
				var p := Vector2(outline[i],outline[i+1])
				uv.append(p/Vector2(650,365))
				poly.append(p)
			var r := Rect2(poly[0],Vector2.ZERO)
			for p in poly:
				r = r.expand(p)
			var origin := Vector2(r.get_center().x,r.end.y)
			for i in poly.size():
				poly[i] = (poly[i]-origin)/r.size.x
			all.append({"points":poly,"uv":uv,"indices":Geometry2D.triangulate_polygon(poly)})


func _stamp(c: Node2D, index: int, anchor: Vector2, size: float, tint := Color.WHITE) -> void:
	if c==_detail:
		_scatter.add(index,anchor,size,tint)
		return
	var stamp: Dictionary = OpenClips.all[index]
	var poly: PackedVector2Array = stamp.points
	var coords: PackedVector2Array = stamp.uv
	var indices: PackedInt32Array = stamp.indices
	for j in range(0,indices.size(),3):
		var a := indices[j]
		var b := indices[j+1]
		var d := indices[j+2]
		var end := anchor+poly[d]*size
		c.draw_primitive([anchor+poly[a]*size,anchor+poly[b]*size,end,end],
			[tint],[coords[a],coords[b],coords[d],coords[d]],CUTS)



func _shade(c: Node2D, p: Vector2, size: Vector2, alpha := 0.9) -> void:
	var r := Rect2(p-size*0.59,size*1.18)
	if c==_detail:
		_scatter.shadows.append([r,alpha])
	else:
		c.draw_texture_rect(HALO,r,false,Color(DARK,alpha))


func _shore() -> void:
	var c := _detail
	_scatter.retained.clear()
	_random.seed = 40188
	var left: float = (xf*_layout.gate).x
	var right: float = (xf*_layout.camp).x
	# The two outer banks are scenery beyond the legal space. Leave the
	# centre completely open except for low-scale trail fragments and tufts.
	for side in [-1,1]:
		var y := land.position.y if side < 0 else land.end.y
		for j in 84:
			var base := Vector2(_random.randf_range((xf*_layout.yard.position).x if wall.visible else left,right+340),y+side*_random.randf_range(28,175))
			var width := _random.randf_range(42,157)
			var variant := _random.randi_range(0,3 if wall.visible else 6)
			if wall.visible and side>0 and absf(base.x-left)<820:
				continue
			_shade(c,base,Vector2(width*1.52,width*0.41))
			_stamp(c,variant,base,width,Color("a5bacd"))
	for j in 134:
		var y := _random.randf_range(land.position.y-90,land.end.y+130)
		var offset := _random.randf_range(38,315)
		if j%3 == 0:
			offset = _random.randf_range(30,66)
		var p := Vector2(right+offset,y)
		_shade(c,p,Vector2(172,60))
		_stamp(c,j%4 if wall.visible else j%7,p,_random.randf_range(37,117),Color("aab8c9cc"))
	for j in 107:
		var p := Vector2(_random.randf_range(left,right),_random.randf_range(land.position.y,land.end.y))
		var scale := _random.randf_range(13,39)
		_shade(c,p,Vector2(scale*1.5,scale*0.39),0.43)
		for k in j%3+1:
			var delta := Vector2(_random.randf_range(-22,22),_random.randf_range(-6,6))
			_stamp(c,(j+k)%7,p+delta,scale,Color("d3d5c7a4"))
	_scatter.flush(c)
	# An interrupted cobblestone apron outside each actual building.
	for end in [_layout.gate,_layout.camp]:
		var dir := 1 if end == _layout.gate else -1
		for row in range(-4,5):
			for col in 11:
				if _random.randf() < 0.055*col+0.035*abs(row):
					continue
				var p: Vector2 = xf*end+Vector2((col*36+(row%2)*18)*dir,row*18)
				if not wall.visible or end!=_layout.gate:
					_slab(c,p,Vector2(35,17),Color("b5a797",0.76-0.05*col))
	for s in solids:
		var area: Rect2 = s.box
		_shade(c,area.get_center()+Vector2(-12,8),area.size*1.65)
		for j in 31:
			var angle := TAU*(j+_random.randf_range(-.4,.4))/31
			var v := Vector2.from_angle(angle)
			var p := area.get_center()+(area.size*0.5)*v/maxf(absf(v.x),absf(v.y))
			_stamp(c,j%7,p+Vector2.DOWN*_random.randf_range(-2,24),_random.randf_range(28,63),Color("c8cad8bd"))
	for r in _streams:
		_water(c,r)
	_scatter.flush(c)
	if not wall.visible and _streams.size()==2:
		_bridge(c,_streams[0],_streams[1])
	var shade: Color = Landscape.AIR.get(Landscape.THEMES.get(_key[5],_key[5]),Landscape.AIR.fog_crossing)[0]
	c.draw_rect(_floor_rect() if wall.visible else land.grow(370),shade)


func _slab(c: Node2D, p: Vector2, s: Vector2, tint: Color, rng := _random) -> void:
	if wall.visible:
		# Whole weathered cobbles taken from the open courtyard. Vary the
		# silhouette and fade to moss where the approach meets the road.
		var q := p+Vector2(rng.randf_range(-3,3),rng.randf_range(-2,2))
		var w := s.x*.52
		var h := s.y*.52
		var r := rng.randf_range(-.17,.17)
		var uv := Rect2(465+rng.randi_range(0,3)*56,611+rng.randi_range(0,1)*26,62,25)
		var down := Vector2(-3,h)
		var side := Vector2(w,r*h)
		var ink := Color(tint,tint.a*.77)
		var edge := Color(ink,tint.a*.29)
		var tex := YARD.get_size()
		c.draw_primitive([q-down-side,q-down+side,q+down+side,q+down-side],[ink,edge,ink,ink],
			[uv.position/tex,Vector2(uv.end.x,uv.position.y)/tex,uv.end/tex,Vector2(uv.position.x,uv.end.y)/tex],YARD)
		return
	var jitter := Vector2(rng.randf_range(-2,2),rng.randf_range(-1,1))
	var a := p-s*0.5+jitter
	var b := a+Vector2(s.x-2,0)
	var d := a+Vector2(-4,s.y-2)
	var e := d+Vector2(s.x-3,0)
	var at := Vector2(rng.randf_range(191,364),rng.randf_range(245,280))
	var uv := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
		uv.append((at+corner*Vector2(24,11))/Vector2(650,365))
	c.draw_primitive([a,b,e,d],[tint],uv,YARD)
	var dark := Color(DARK,tint.a*.87)
	c.draw_primitive([d,e,e+Vector2.DOWN*2,d+Vector2.DOWN*2],[dark],uv,YARD)
	c.draw_primitive([a,b,b+Vector2.DOWN,a+Vector2.DOWN],[Color(Color.WHITE,tint.a)],uv,YARD)
	c.draw_primitive([b,e,e+Vector2.RIGHT,b+Vector2.RIGHT],[dark],uv,YARD)

func _water(c: Node2D, r: Rect2) -> void:
	# The stream can only occupy a blocking rectangle. Small ragged stone
	# lips dress its bounds. Lower the water under the open bridge deck.
	var row := r.size.y/5.0
	if wall.visible:
		# Feather overlapping ripples. Stop UVs short of the bridge on CUTS.
		var clear := Color("84afc2",0.)
		var blue := Color("84afc2")
		for k in 6:
			var x := _random.randf_range(318,485)
			var q := Rect2(r.position+Vector2(0,row*(k-1)),Vector2(r.size.x,row+1))
			if k>0:
				Landscape._quad(c,q,[clear,clear,blue,blue],CUTS,Rect2(x/1600.,528/900.,205/1600.,15/900.))
			if k<5:
				q.position.y += row
				Landscape._quad(c,q,[blue,blue,clear,clear],CUTS,Rect2(x/1600.,543/900.,205/1600.,13/900.))
	else:
		for k in 5:
			var offset := _random.randf_range(139,256)
			var q := Rect2(r.position+Vector2(0,row*k),Vector2(r.size.x,row+1))
			Landscape._quad(c,q,[Color("84bfde")],CUTS,Rect2(offset/650.,216./365.,49./650.,10./365.))
	for j in 42:
		var theta := TAU*(j+_random.randf_range(-.44,.44))/42
		var dir := Vector2.from_angle(theta)
		var p := r.get_center()+r.size*0.495*dir/maxf(absf(dir.x),absf(dir.y))
		_shade(c,p,Vector2(96,49),0.64)
		_stamp(c,6 if j%5 == 0 else j%4,p+Vector2.DOWN*_random.randf_range(5,23),_random.randf_range(37,81),Color("b5cccd"))


func _bridge(c: Node2D, north: Rect2, south: Rect2) -> void:
	var x := maxf(north.position.x,south.position.x)
	var gap := Rect2(x,north.end.y,minf(north.end.x,south.end.x)-x,south.position.y-north.end.y)
	if not gap.has_area():
		return
	gap = gap.grow_individual(24,0,24,0)
	_shade(c,gap.get_center(),gap.size*1.8)
	if not wall.visible:
		_scatter.flush(c)
	_deck_random.seed = 40189
	var slab := gap.size/Vector2(10,5)
	if wall.visible:
		# Unskew the original stone bridge and blend both ends into the
		# scattered approach. All five bands refer to one continuous span.
		var top := gap.position
		var side := Vector2(0,gap.size.y)
		var marks := [0.,.14,.37,.63,.86,1.]
		var clear := Color("c2bebb",0.)
		var tint := Color("cac6bf")
		for j in range(1,marks.size()):
			var a: float = marks[j-1]
			var b: float = marks[j]
			var start := top+Vector2(gap.size.x*a,0)
			var end := top+Vector2(gap.size.x*b,0)
			var left := clear if j==1 else tint
			var right := clear if j==5 else tint
			var u := Vector2(791+27*a,470+126*a)
			var v := Vector2(791+27*b,470+126*b)
			var width := Vector2(74,0)
			var size := CUTS.get_size()
			c.draw_primitive([start,end,end+side,start+side],[left,right,right,left],
				[u/size,v/size,(v+width)/size,(u+width)/size],CUTS)
		for i in 5:
			for j in [0,9]:
				var p := gap.position+slab*Vector2(j+0.5,i+0.5)
				for k in _deck_random.randi_range(2,5):
					var fade := Color("ccc0aa",.86-.2*k)
					_slab(c,p+Vector2(k*slab.x*(-1 if j==0 else 1),0),slab,fade,_deck_random)
	else:
		c.draw_rect(gap,Color("46434a"))
		for i in 5:
			for j in 10:
				var p := gap.position+slab*Vector2(j+0.5,i+0.5)
				_slab(c,p,slab+Vector2.ONE,Color("dfd7d6"),_deck_random)
	var corners: Array[Rect2] = []
	var highlights := PackedVector2Array()
	for y in [gap.position.y,gap.end.y]:
		for j in 10:
			var p := Vector2(gap.position.x+slab.x*(j+0.5),y)
			var h := 22.0 if j in [0,9] else 10.0
			if wall.visible:
				var w := slab.x
				var out := Rect2(p-Vector2(w*.51,h),Vector2(w*1.03,h+6))
				if j in [0,9]:
					corners.append(out)
				else:
					c.draw_texture_rect_region(YARD,out,Rect2(1340+32*(j%4),351,34,21))
					highlights.append_array([out.position,out.position+Vector2(out.size.x,0)])
				continue
			Landscape._quad(c,Rect2(p-Vector2(slab.x*0.5,h),Vector2(slab.x,h+4)),[Color("dde1eb")],YARD,Rect2(.837,.39,.038,.029))
			_slab(c,p-Vector2(0,h),Vector2(slab.x,10),Color("b7b6c0"),_deck_random)
			Landscape._quad(c,Rect2(p.x+slab.x*.5,p.y-h,1.5,h),[DARK],YARD,Rect2(.83,.39,.004,.033))
	for corner in corners:
		c.draw_texture_rect_region(CUTS,corner,Rect2(752,449,26,39))
	for i in range(0,highlights.size(),2):
		Ink.line(c,highlights[i],highlights[i+1],Color("cabda4"),1.4,true)


# Merge the clipped stones once. A character behind them only changes tint.
func _rubble(r: Rect2, stone: bool) -> ArrayMesh:
	var batch := Scatter.new()
	if stone:
		for j in 4:
			var y := r.position.y+r.size.y*(j+1)/4
			for k in 4:
				var w := r.size.x*0.25
				var p := Vector2(r.position.x+w*(k+0.5),y)
				var size := w*(1.25+0.14*sin(j+k*3))
				p += Vector2(10*sin(k+j*8),12*cos(j*3+k*4))
				if k==1 and j==2:
					size *= 1.67
				batch.add((j*3+k)%4,p,size,Color(Color.WHITE,.92))
	else:
		for j in 4:
			batch.add(j,Vector2(r.position.x+r.size.x*(j+.5)/4,r.end.y-14*sin(j)),r.size.x*.3,Color.WHITE)
	return batch.bake()


func scenery(c: Node2D, item: Dictionary) -> void:
	var r: Rect2 = item.box
	var tint := Color.WHITE
	if item.get("obscures",false):
		tint.a = 0.44
	if item.stone:
		c.draw_mesh(item.rubble,CUTS,Transform2D.IDENTITY,tint)
		return
	# Use the lit, broken face from the courtyard wall. Break the diagonal
	# at the battered tower. Keep rubble distributed over the whole collider.
	var half := r.size.y*0.5
	for tier in 2:
		var p := r.position+Vector2(0,tier*half-51)
		var size := Vector2(r.size.x,half+53)
		var src := PackedVector2Array([Vector2(71,202),Vector2(149,168),Vector2(163,168),Vector2(162,192),Vector2(88,226),Vector2(72,224)])
		var poly := PackedVector2Array()
		var uv := PackedVector2Array()
		for pt in src:
			poly.append(p+size*(pt-Vector2(70,168))/Vector2(94,58))
			uv.append(pt/Vector2(650,365))
		c.draw_polygon(poly,[tint],uv,YARD)
		_stamp(c,2,p+size*Vector2(.66,.9),size.x*.6,tint)
	var ruin := Rect2(r.position+Vector2(-8,-74),Vector2(r.size.x+16,r.size.x*.84))
	Art.draw_structure_wc(c,"keep_ruin_stone",ruin,tint)
	c.draw_mesh(item.rubble,CUTS,Transform2D.IDENTITY,tint)


static func ring(c: Node2D, p: Vector2, radius: Vector2, color: Color, fraction := 1., broken := false) -> void:
	var pts := PackedVector2Array()
	var count := maxi(4,ceili(56*fraction))
	for j in count+1:
		pts.append(p+radius*Vector2.from_angle(-PI*.5+TAU*fraction*j/count))
	if broken:
		for j in range(0,count-2,5):
			c.draw_polyline(pts.slice(j,j+4),color,2.6,true)
	else:
		c.draw_polyline(pts,Color(DARK,color.a*.78),5,true)
		c.draw_polyline(pts,color,2.6,true)


# Feather both sides of each ellipse along its normal. The dark backing
# and coloured stroke share a mesh, with live alpha applied at submission.
func _halo(c: Node2D, p: Vector2, radius: Vector2, color: Color, broken: bool) -> void:
	var band := clampi(roundi(c.get_screen_transform().x.length()*4),2,12)
	var key := [radius,Color(color,1),broken,band]
	if not _rings.has(key):
		var mesh := Scatter.new()
		var feather := 4./band
		for stroke in ([1] if broken else [0,1]):
			var tint := Color(color,1) if stroke else Color(DARK,.78)
			var width := (1.3 if stroke else 2.5)-feather*.5
			for j in 57:
				var dir := Vector2.from_angle(-PI*.5+TAU*j/56)
				var center := radius*dir
				var normal := (dir/radius).normalized()
				var first := mesh.points.size()
				for offset: float in [-width-feather,-width,width,width+feather]:
					mesh.points.append(center+normal*offset)
					mesh.coords.append(Vector2.ZERO)
					mesh.colors.append(Color(tint,0.) if absf(offset)>width else tint)
				if j==0 or (broken and ((j-1)%5>=3 or j>53)):
					continue
				for k in range(first,first+3):
					mesh.indices.append_array([k-4,k-3,k,k,k-3,k+1])
		_rings[key] = mesh.bake()
	c.draw_mesh(_rings[key],null,Transform2D(0,p),Color(Color.WHITE,color.a))


func shrine(c: Node2D, post: Dictionary, time: float) -> void:
	var p: Vector2 = xf*post.pos
	var hostile: bool = post.owner=="enemy"
	var lit: bool = post.owner!="neutral"
	var tint := (FIRE if hostile else FROST) if lit else Color("e3cdac")
	var radius: Vector2 = SCALE*post.radius
	var contested: bool = post.contested
	var t := time*5.2
	var pulse := .58+.39*sin(t*2.4) if contested else .91+.07*sin(t)
	_halo(c,p,radius,Color(tint,0.55*pulse),contested)
	if post.progress>0 and post.progress<1:
		var claim := FIRE if post.claim=="enemy" else FROST
		ring(c,p,radius-Vector2(8,5),claim,post.progress)
	_shade(c,p,Vector2(170,65))
	var base := Rect2(p-Vector2(57,46),Vector2(114,66))
	Art.draw_building_wc(c,"empty",base)
	_halo(c,p-Vector2(0,10),Vector2(32,16),Color(tint,.88),contested)
	var q := p-Vector2(0,28)
	if lit:
		c.draw_texture_rect(HALO,Rect2(q-Vector2(58,64),Vector2(116,119)),false,Color(tint,.76*pulse))
		for k in 5:
			var d := fposmod(t*.28+k*.236,1)
			var at := q+Vector2(8*sin(t*.6+k*21),-35*d)
			var h := 23*(1.-d)+9
			Ink.fill(c,[at+Vector2(-7,5),at+Vector2(6,4),at+Vector2(2*sin(t),-h)],Color(tint,pulse*(1-d)))
			Ink.circle(c,at,2.9*(1-d),Color.WHITE)
	if contested:
		for side in [-1,1]:
			var offset := Vector2(10*side,8)
			Ink.line(c,q+Vector2.UP*32-offset,q+Vector2.UP*32+offset,FIRE,3.5,true)


func cues(c: Node2D, overlay: Dictionary, units: Array, time: float) -> void:
	if overlay.get("command",false) and overlay.get("field_mode")!="skill":
		for row in units:
			if row.uid in overlay.field_selected:
				var size := maxf(row.height*.37,21/maxf(c.scale.x,.65))
				_command_ring(c,row.feet,Vector2(size,size*.48),FROST)
		return
	var marker: Vector2 = overlay.get("field_marker",Vector2.INF)
	var color := FROST if overlay.get("field_ok",true) else FIRE
	if overlay.get("field_ok",true) and overlay.get("field_mode","") in ["attack_move","focus"]:
		color = GOLD
	var path = overlay.get("field_path",[])
	for zone in overlay.get("field_zones",[]):
		if zone.pos==_layout.gate:
			var arc := PackedVector2Array()
			for j in 41:
				arc.append(xf*(zone.pos+Vector2.from_angle(-PI*.5+PI*j/40.)*zone.radius))
			for j in range(0,40,5):
				c.draw_polyline(arc.slice(j,j+4),Color(FROST,.78),3,true)
		else:
			ring(c,xf*zone.pos,SCALE*zone.radius,Color(FROST,.73),1.,true)
	var offset := 0.
	for j in range(1,path.size()):
		var start: Vector2 = xf*path[j-1]
		var end: Vector2 = xf*path[j]
		var axis := start.direction_to(end)
		var length := start.distance_to(end)
		var step := 0
		while offset<length:
			var p := start+axis*offset+axis.orthogonal()*(3 if step%2 else -3)
			Ink.line(c,p,p+axis*6,DARK,5,true)
			Ink.line(c,p,p+axis*6,color,3,true)
			offset += 17
			step += 1
		offset -= length
	if marker.is_finite():
		var radius: float = overlay.get("field_radius",0)
		if radius > 0:
			ring(c,xf*marker,SCALE*radius,color)
		ring(c,xf*marker,Vector2(24,14)*(1.+.1*sin(time*6)),color)
	for u in units:
		var target: bool = overlay.get("field_target",-1)==u.uid
		if u.uid in overlay.get("field_selected",[]) or target:
			var r := clampf(u.height*.34,21,46)
			var tint := FIRE if target and u.enemy else FROST
			var p: Vector2 = u.feet
			ring(c,p,Vector2(r,r*.53),tint)
			Ink.fill(c,[p+Vector2(-6,3+r*.53),p+Vector2(6,3+r*.53),p+Vector2(0,10+r*.53)],tint)

# Project from the stage's interpolated feet. One mark per goal even when
# an entire camp shares the same order. Submit strokes in the existing canvas.
func command_targets(c: Node2D,data: Dictionary,by_id: Dictionary,time: float) -> void:
	if not data.field_selected and not data.has("flag_pos") and not data.has("pulse"):
		return
	var scale_hint := clampf(1./c.scale.x,.74,1.75)
	var marks := {}
	var pulse: float = data.get("pulse",0.)
	for uid in data.field_selected:
		if not by_id.has(uid):
			continue
		var row: Dictionary = by_id[uid]
		var goal: Dictionary = row.intent
		if goal.op not in ["move","rush","hold","retreat","focus"]:
			continue
		var dest: Vector2 = xf*goal.pos
		if goal.op=="focus":
			dest = _target(goal.target,by_id)
			if not dest.is_finite():
				continue
			Ink.line(c,row.feet,dest,Color(FIRE,.74+.22*pulse),2*scale_hint,true)
		else:
			Ink.line(c,row.feet,dest,Color(FROST,.54+.33*pulse),1.8*scale_hint,true)
		marks[dest] = goal.op
	for p: Vector2 in marks:
		if marks[p]=="focus":
			_crosshair(c,p,scale_hint*(1.+.065*sin(time*7)))
		elif marks[p]=="rush":
			for side in [-1,1]:
				var tip := p+Vector2(side*5,0)*scale_hint
				Ink.polyline(c,[tip+Vector2(-8,-9)*scale_hint,tip,tip+Vector2(-8,9)*scale_hint],FROST,3*scale_hint,true)
		else:
			var dx := Vector2.RIGHT*9*scale_hint
			var dy := Vector2.DOWN*7*scale_hint
			Ink.fill(c,[p-dy,p+dx,p+dy,p-dx],DARK)
			Ink.polyline(c,[p-dy,p+dx,p+dy,p-dx,p-dy],FROST,2*scale_hint,true)
	if data.has("flag_pos"):
		_flag(c,data,scale_hint)
	if pulse>0:
		var at: Vector2 = xf*data.pulse_pos
		var tint := FIRE if data.pulse_target>=0 else FROST
		if data.pulse_target>=0 and not data.has("flag_pos"):
			at = _target(data.pulse_target,by_id)
		if at.is_finite():
			var radius := (52-37*pulse)*scale_hint
			Ink.arc(c,at,radius,0,TAU,40,Color(tint,pulse*.25),10*scale_hint,true)
			Ink.arc(c,at,radius,0,TAU,40,Color(tint,pulse),3*scale_hint,true)


func _target(uid: int,by_id: Dictionary) -> Vector2:
	if uid==0:
		return xf*_layout.camp+Vector2(46,-74)
	if not by_id.has(uid):
		return Vector2.INF
	var row: Dictionary = by_id[uid]
	return row.feet-Vector2(0,row.height*.5)


func _crosshair(c: Node2D,p: Vector2,k: float) -> void:
	for i in 4:
		var angle := i*PI*.5
		var d := Vector2.from_angle(angle)*k
		Ink.arc(c,p,23*k,angle+.16,angle+1.41,12,DARK,5*k,true)
		Ink.arc(c,p,23*k,angle+.16,angle+1.41,12,FIRE,3*k,true)
		Ink.line(c,p+d*14,p+d*32,DARK,5*k,true)
		Ink.line(c,p+d*14,p+d*32,FIRE,3*k,true)
	Ink.circle(c,p,3*k,FIRE)


func _flag(c: Node2D,data: Dictionary,k: float) -> void:
	var p: Vector2 = xf*data.flag_pos
	var start: Vector2 = xf*data.flag_from
	var tint := FIRE if data.flag_attack or not data.get("flag_ok",true) else FROST
	var path: Array = data.get("flag_path",[])
	if path.size()>2:
		var points := PackedVector2Array()
		for pos in path:
			points.append(xf*pos)
		Ink.polyline(c,points,Color(tint,.54),2*k,true)
	var direction := start.direction_to(p)
	var length := start.distance_to(p)
	for i in ceili(length/(22*k)):
		var a := start+direction*i*22*k
		var b := start+direction*minf(length,(i*22+11)*k)
		Ink.line(c,a,b,Color(DARK,.9),5*k,true)
		Ink.line(c,a,b,tint,2.5*k,true)
	Ink.circle(c,start,5*k,tint)
	var top := p-Vector2(0,54)*k
	Ink.line(c,p,top,DARK,6*k,true)
	Ink.line(c,p,top,Color("ffebc3"),3*k,true)
	var flag := PackedVector2Array([top,top+Vector2(34,6)*k,top+Vector2(24,15)*k,top+Vector2(33,24)*k,top+Vector2(0,20)*k,top])
	Ink.polyline(c,flag,DARK,4*k,true)
	Ink.fill(c,flag.slice(0,5),tint)
	_command_ring(c,p,Vector2(14,6)*k,tint)


# Consecutive primitive quads share a GLES batch even across different feet.
func _command_ring(c: Node2D,p: Vector2,size: Vector2,tint: Color) -> void:
	var outer := size+Vector2.ONE*2.8
	var inner := size-Vector2.ONE*2.8
	var a := Vector2.RIGHT
	for i in 24:
		var b := Vector2.from_angle((i+1)*TAU/24.)
		c.draw_primitive([p+a*inner,p+a*outer,p+b*outer,p+b*inner],[DARK],[])
		var core := Vector2.ONE*1.35
		c.draw_primitive([p+a*(size-core),p+a*(size+core),p+b*(size+core),p+b*(size-core)],[tint],[])
		a = b
