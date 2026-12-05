class_name OfficeWorld
extends Node3D
## Builds the static office from data/office_layout.json: Blender architecture, props,
## cubicles, desk setups, NPC bodies, camera zones, hide spots and the boss waypoint graph.

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_BOSS := 4
const LAYER_NPC := 8
const LAYER_DOOR := 16   # elevator doors: block the player, never the boss

# props that never get collision (small, wall-mounted or sitting on other props)
const NO_COLLIDE := ["poster", "whiteboard", "coffee_machine", "fax", "keyboard", "phone", "paper_stack",
	"coffee_mug", "crt_monitor", "pc_tower", "elevator", "floppy", "id_badge", "trash_can",
	"pack_clock", "pack_blinds", "pack_poster", "pack_whiteboard", "pack_mug", "pack_paper"]

var layout: Dictionary
var zones: Array = []          # [{id, rect: Rect2, cam: Vector3, outdoor, music}]
var waypoints: PackedVector3Array = []
var adjacency: Array = []      # index -> [neighbour indices]
var hide_spots: Array = []     # [{id, pos: Vector3, kind, label, face: Vector3}]
var pickup_spots := {}         # name -> Vector3
var npc_bodies := {}           # id -> {node: CharModel, pos, data}
var player_desk := {}          # sit_pos, sit_face, crt, screen_mesh, screen_center, screen_normal
var desk_phone: Node3D
var elevator := {}             # node, door_l, door_r, door_body, car, front, button
var erp := {}                  # node, interact_pos (server closet ERP console)
var walls_2d: Array = []       # [[Vector2 a, Vector2 b]] for the minimap
var rng := RandomNumberGenerator.new()


func build(screen_material: Material) -> void:
	rng.seed = 1996
	layout = Game.load_json("res://data/office_layout.json")
	var arch := PS1.model("office")
	add_child(arch)
	for w in layout.walls:
		walls_2d.append([Vector2(w[0], w[1]), Vector2(w[2], w[3])])
	for c in layout.cubicles:
		_build_cubicle(c, screen_material)
	for d in layout.desk_setups:
		var xf := _xf(d.pos, d.rot)
		_desk_setup(self, xf, false, null)
	for p in layout.props:
		var y: float = p.get("y", 0.0)
		var n := place(p.type, Vector3(p.pos[0], y, p.pos[1]), p.rot, self, not (p.type in NO_COLLIDE))
		if p.type == "elevator":
			_setup_elevator(n)
	for z in layout.zones:
		var r: Array = z.rect
		zones.append({"id": z.id, "rect": Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]),
			"cam": Vector3(z.cam[0], z.cam[1], z.cam[2]), "outdoor": z.get("outdoor", false),
			"music": z.get("music", "normal"),
			"rail": Vector3(z.rail[0], z.rail[1], z.rail[2]) if z.has("rail") else null,
			"clamp": Rect2(z.clamp[0], z.clamp[1], z.clamp[2] - z.clamp[0], z.clamp[3] - z.clamp[1]) if z.has("clamp") else null})
	for w in layout.waypoints:
		waypoints.append(Vector3(w[0], 0, w[1]))
	adjacency.resize(waypoints.size())
	for i in waypoints.size():
		adjacency[i] = []
	for e in layout.edges:
		adjacency[e[0]].append(int(e[1]))
		adjacency[e[1]].append(int(e[0]))
	for h in layout.hide_spots:
		hide_spots.append({"id": h.id, "pos": Vector3(h.pos[0], 0, h.pos[1]), "kind": h.kind, "label": h.label})
	for k in layout.pickup_spots:
		var v: Array = layout.pickup_spots[k]
		pickup_spots[k] = Vector3(v[0], v[1], v[2])
	for n in layout.npcs:
		_spawn_npc(n)
	if layout.has("erp_terminal"):
		_build_erp(layout.erp_terminal)


## The ERP console: an old terminal on a side table, its screen a green-phosphor ledger.
func _build_erp(d: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "ERPTerminal"
	root.transform = _xf(d.pos, d.rot)
	add_child(root)
	place("small_table", Vector3.ZERO, 0, root)
	var img := Image.create(32, 24, false, Image.FORMAT_RGB8)
	img.fill(Color(0.02, 0.07, 0.03))
	var r := RandomNumberGenerator.new()
	r.seed = 214
	for row in range(2, 22, 3):
		var w := r.randi_range(8, 28)
		for x in range(2, mini(2 + w, 30)):
			if r.randf() < 0.8:
				img.set_pixel(x, row, Color(0.25, 1.0, 0.4))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var crt := PS1.model("crt_monitor", {"screen": mat})
	crt.position = Vector3(0, 0.72, -0.05)
	root.add_child(crt)
	place("keyboard", Vector3(0, 0.72, 0.28), 0, root, false)
	erp.node = root
	erp.interact_pos = root.transform * Vector3(0, 0, 0.85)


func _xf(pos: Array, rot: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(rot)), Vector3(pos[0], 0, pos[1]))


func place(model_name: String, pos: Vector3, rot_deg: float, parent: Node3D, collide := true) -> Node3D:
	var n := PS1.model(model_name)
	n.position = pos
	n.rotation.y = deg_to_rad(rot_deg)
	parent.add_child(n)
	if collide:
		add_box_collider(n)
	return n


func add_box_collider(n: Node3D, shrink := 0.0) -> StaticBody3D:
	var box := PS1.local_aabb(n)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = (box.size - Vector3(shrink, 0, shrink)).max(Vector3(0.05, 0.05, 0.05))
	cs.shape = shape
	cs.position = box.get_center()
	body.add_child(cs)
	n.add_child(body)
	return body


func _build_cubicle(c: Dictionary, screen_material: Material) -> void:
	var root := Node3D.new()
	root.name = "Cubicle_" + c.id
	root.transform = _xf(c.pos, c.rot)
	add_child(root)
	place("panel_long", Vector3(0, 0, -1.25), 0, root)
	place("panel_short", Vector3(-1.5, 0, -0.25), 90, root)
	place("panel_short", Vector3(1.5, 0, -0.25), 90, root)
	var is_player: bool = c.owner == "player"
	var desk_xf := Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.85))
	_desk_setup(root, desk_xf, is_player, screen_material if is_player else null)
	if c.owner == "empty" or c.owner == "steve":
		var hp: Vector3 = root.transform * Vector3(0, 0, -0.78)
		hide_spots.append({"id": "desk_" + c.id, "pos": hp, "kind": "desk", "label": "Hide under the desk",
			"face": root.transform.basis * Vector3(0, 0, 1)})
	if c.owner == "player":
		var cxf: Transform3D = root.transform
		player_desk.sit_pos = cxf * Vector3(0, 0, -0.32)
		player_desk.sit_face = cxf.basis * Vector3(0, 0, -1)
		player_desk.interact_pos = cxf * Vector3(0, 0, 0.2)
	if c.owner == "steve":
		place("paper_stack", Vector3(0.3, 0.75, -0.95), 12, root, false)


func _desk_setup(parent: Node3D, xf: Transform3D, is_player: bool, screen_material) -> void:
	var desk_root := Node3D.new()
	desk_root.transform = xf
	parent.add_child(desk_root)
	place("desk", Vector3.ZERO, 0, desk_root)
	var overrides := {}
	if screen_material:
		overrides = {"screen": screen_material}
	var crt := PS1.model("crt_monitor", overrides)
	crt.position = Vector3(0, 0.75, -0.12)
	desk_root.add_child(crt)
	place("keyboard", Vector3(0, 0.75, 0.18), 0, desk_root, false)
	place("pc_tower", Vector3(-0.66, 0.75, -0.08), 0, desk_root, false)
	var phone := place("phone", Vector3(0.6, 0.75, -0.12), -15, desk_root, false)
	place("office_chair", Vector3(0, 0, 0.6), 180, desk_root)
	if is_player or rng.randf() < 0.6:
		place("coffee_mug", Vector3(-0.35 + rng.randf() * 0.2, 0.75, 0.1), rng.randf() * 360, desk_root, false)
	if is_player:
		desk_phone = phone
		player_desk.crt = crt
		var sc: Vector3 = crt.global_transform * Vector3(0, 0.27, 0.172) if crt.is_inside_tree() else Vector3.ZERO
		player_desk.screen_center = sc
		player_desk.screen_normal = (crt.global_transform.basis * Vector3(0, 0, 1)).normalized()
		place("floppy", Vector3(0.32, 0.75, 0.05), 25, desk_root, false)
		place("id_badge", Vector3(-0.3, 0.75, 0.2), 80, desk_root, false).rotation.x = -PI / 2


func _setup_elevator(n: Node3D) -> void:
	elevator.node = n
	elevator.door_l = n.find_child("DoorL", true, false)
	elevator.door_r = n.find_child("DoorR", true, false)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_DOOR
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 2.2, 0.15)
	cs.shape = shape
	cs.position = Vector3(0, 1.1, 0)
	body.add_child(cs)
	n.add_child(body)
	elevator.door_body = body
	elevator.door_shape = cs
	var e: Dictionary = layout.elevator
	elevator.car = Vector3(e.car[0], 0, e.car[1])
	elevator.front = Vector3(e.front[0], 0, e.front[1])
	elevator.button = Vector3(e.button[0], e.button[1], e.button[2])


func _spawn_npc(n: Dictionary) -> void:
	var pos := Vector3(n.pos[0], 0, n.pos[1])
	var face := Vector3(sin(deg_to_rad(n.face)), 0, cos(deg_to_rad(n.face)))
	var entry := {"id": n.id, "pos": pos, "face": face, "data": n, "node": null}
	if not n.get("invisible", false):
		var cm := CharModel.new().setup("char_" + n.id)
		cm.position = pos
		cm.face_instant(face)
		add_child(cm)
		cm.play("Type" if n.id == "linda" else "Idle")
		entry.node = cm
		if n.id != "linda":
			var body := StaticBody3D.new()
			body.collision_layer = LAYER_NPC
			var cs := CollisionShape3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.25
			cap.height = 1.7
			cs.shape = cap
			cs.position.y = 0.85
			body.add_child(cs)
			cm.add_child(body)
	npc_bodies[n.id] = entry


func zone_at(p: Vector3) -> Dictionary:
	for z in zones:
		if z.rect.has_point(Vector2(p.x, p.z)):
			return z
	return {}


func nearest_waypoint(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in waypoints.size():
		var d := waypoints[i].distance_squared_to(Vector3(p.x, 0, p.z))
		if d < bd:
			bd = d
			best = i
	return best


## A* over the waypoint graph. Returns world positions (excluding start).
func path_between(from: Vector3, to: Vector3) -> PackedVector3Array:
	var s := nearest_waypoint(from)
	var g := nearest_waypoint(to)
	var open := [s]
	var came := {}
	var cost := {s: 0.0}
	while open.size() > 0:
		var cur: int = open[0]
		var best_f := INF
		for o in open:
			var f: float = cost[o] + waypoints[o].distance_to(waypoints[g])
			if f < best_f:
				best_f = f
				cur = o
		if cur == g:
			break
		open.erase(cur)
		for nb in adjacency[cur]:
			var c: float = cost[cur] + waypoints[cur].distance_to(waypoints[nb])
			if not cost.has(nb) or c < cost[nb]:
				cost[nb] = c
				came[nb] = cur
				if not open.has(nb):
					open.append(nb)
	var path := PackedVector3Array()
	var n := g
	path.append(waypoints[n])
	while came.has(n):
		n = came[n]
		path.insert(0, waypoints[n])
	return path
