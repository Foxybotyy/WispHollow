extends Node3D
## Trees, rocks, logs, ground plants and grass from data/placements.json and data/grass.bin.
## Trees and plants are MultiMesh cells with LOD visibility ranges; rocks and logs are
## individual meshes (engine auto-LOD) with collision.

const TREE_CELL := 48.0
const TREE_LOD_RANGES := [[0.0, 54.0], [48.0, 190.0], [180.0, 0.0]]
const PLANT_CELL := 32.0
const TREE_INFO := {
	"redwood": {"bark": "redwood", "leaf": "fir", "height": 40.0, "trunk": 1.05, "tint": Color(0.74, 0.93, 0.5), "tint_b": Color(0.66, 0.84, 0.46)},
	"fir": {"bark": "fir", "leaf": "fir", "height": 16.0, "trunk": 0.38, "tint": Color(0.7, 0.88, 0.52), "tint_b": Color(0.62, 0.8, 0.5)},
	"broad": {"bark": "birch", "leaf": "broad", "height": 12.0, "trunk": 0.28, "bark_tint": Color(0.82, 0.82, 0.8), "tint": Color(0.92, 1.0, 0.8), "tint_b": Color(1.05, 1.0, 0.72)},
	"bush": {"bark": "birch", "leaf": "broad", "height": 2.2, "trunk": 0.0, "tint": Color(0.86, 0.98, 0.76), "tint_b": Color(0.98, 1.0, 0.72)},
}

var world: Node3D
var mats := {}
var rng := RandomNumberGenerator.new()
var mesh_cache := {}
var shape_cache := {}
var static_body: StaticBody3D


func build(w: Node3D) -> void:
	world = w
	rng.seed = 77
	static_body = StaticBody3D.new()
	static_body.name = "NatureBodies"
	static_body.set_meta("surface", "rock")
	add_child(static_body)
	var P: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/placements.json"))
	_make_materials()
	await _build_trees(P["trees"])
	world.hud.set_loading("Rolling in the boulders…")
	await get_tree().process_frame
	_build_rocks(P["rocks"], P["props"])
	world.hud.set_loading("Unfurling the ferns…")
	await get_tree().process_frame
	_build_plants(P["plants"])
	world.hud.set_loading("Growing the grass…")
	await get_tree().process_frame
	_build_grass()


# ---------------------------------------------------------------- materials
func _tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _leaf_mat(albedo: String, normal: String, tint: Color, tint_b: Color, height: float, bend: float, flutter: float, backlight: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("albedo_tex", _tex(albedo))
	m.set_shader_parameter("normal_tex", _tex(normal))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tint_b", tint_b)
	m.set_shader_parameter("tree_height", height)
	m.set_shader_parameter("bend", bend)
	m.set_shader_parameter("flutter", flutter)
	m.set_shader_parameter("backlight_color", backlight)
	return m


func _bark_mat(name_: String, height: float, moss: float, alpha_cut := 0.0, albedo_override := "") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/bark.gdshader")
	var base := "res://assets/trees/tex/bark_%s_" % name_
	m.set_shader_parameter("albedo_tex", _tex(albedo_override if albedo_override != "" else base + "albedo.jpg"))
	m.set_shader_parameter("normal_tex", _tex(base + "normal.jpg"))
	m.set_shader_parameter("orm_tex", _tex(base + "orm.jpg"))
	m.set_shader_parameter("tree_height", height)
	m.set_shader_parameter("moss", moss)
	m.set_shader_parameter("alpha_cut", alpha_cut)
	return m


func _make_materials() -> void:
	for kind in TREE_INFO:
		var info: Dictionary = TREE_INFO[kind]
		var leaf: String = info["leaf"]
		var h: float = info["height"]
		mats[kind + ":leaf"] = _leaf_mat("res://assets/trees/tex/leaf_%s_albedo.png" % leaf, "res://assets/trees/tex/leaf_%s_normal.jpg" % leaf,
			info["tint"], info["tint_b"], h, 1.0 if kind != "bush" else 0.4, 1.0, Color(0.42, 0.55, 0.16) if leaf == "fir" else Color(0.5, 0.62, 0.2))
		mats[kind + ":bark"] = _bark_mat(info["bark"], h, 0.6 if kind == "redwood" else 0.25)
		if info.has("bark_tint") or kind == "bush":
			mats[kind + ":bark"].set_shader_parameter("tint", info.get("bark_tint", Color(0.82, 0.82, 0.8)))
		var br := _bark_mat(info["bark"], h, 0.0, 0.0, "res://assets/trees/tex/leaf_fir_albedo.png")
		mats[kind + ":branch"] = br
	for p in ["fern_02", "shrub_02", "shrub_03", "celandine_01", "dandelion_01", "nettle_plant"]:
		var t := Color(0.95, 1.0, 0.9)
		mats["plant:" + p] = _leaf_mat("res://assets/nature/tex/%s_albedo.png" % p, "res://assets/nature/tex/%s_normal.jpg" % p,
			t, t * Color(1.05, 1.0, 0.85), 1.2, 0.5, 0.7, Color(0.36, 0.48, 0.14))


func _kind_of(variant: String) -> String:
	return variant.split("_")[0]


## Meshes of an imported glb keyed by node name (cached), with tree/plant materials swapped in.
func _glb_meshes(path: String, kind: String) -> Dictionary:
	if mesh_cache.has(path):
		return mesh_cache[path]
	var out := {}
	var scene: PackedScene = load(path)
	var root := scene.instantiate()
	var stack := [root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mesh: Mesh = (n as MeshInstance3D).mesh
			if kind != "":
				mesh = mesh.duplicate()
				for s in mesh.get_surface_count():
					var mname := ""
					var sm := mesh.surface_get_material(s)
					if sm:
						mname = sm.resource_name
					var key := ""
					if kind.begins_with("plant:"):
						key = kind
					elif mname.begins_with("leaf"):
						key = kind + ":leaf"
					elif mname == "bark_branch":
						key = kind + ":branch"
					else:
						key = kind + ":bark"
					mesh.surface_set_material(s, mats.get(key))
			out[String(n.name)] = mesh
	root.queue_free()
	mesh_cache[path] = out
	return out


# ---------------------------------------------------------------- trees
func _build_trees(T: Dictionary) -> void:
	# cell -> variant -> lod -> transforms
	var cells := {}
	var lod2_shared := {"redwood": "redwood_a", "fir": "fir_a", "broad": "broad_a", "bush": "bush_a"}
	var n := 0
	for variant in T:
		var kind := _kind_of(variant)
		var info: Dictionary = TREE_INFO[kind]
		for row in T[variant]:
			var pos := Vector3(row[0], row[1], row[2])
			var s: float = row[4]
			var xf := Transform3D(Basis(Vector3.UP, row[3]).scaled(Vector3(s, s * rng.randf_range(0.92, 1.08), s)), pos)
			var key := Vector2i(int(floor(pos.x / TREE_CELL)), int(floor(pos.z / TREE_CELL)))
			if not cells.has(key):
				cells[key] = {}
			for lod in 3:
				var v: String = variant if lod < 2 else lod2_shared[kind]
				var k2 := "%s|%d" % [v, lod]
				if not cells[key].has(k2):
					cells[key][k2] = []
				cells[key][k2].append([xf, rng.randf()])
			var trunk: float = info["trunk"] * s
			if trunk > 0.0 and Vector2(pos.x / 235.0, (pos.z + 20.0) / 262.0).length() < 1.3:
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = trunk
				cyl.height = 6.0
				cs.shape = cyl
				cs.position = pos + Vector3(0, 3.0, 0)
				static_body.add_child(cs)
			n += 1
	var done := 0
	for key in cells:
		var center := Vector3((key.x + 0.5) * TREE_CELL, 0, (key.y + 0.5) * TREE_CELL)
		center.y = world.terrain.height(center.x, center.z)
		for k2 in cells[key]:
			var parts: PackedStringArray = k2.split("|")
			var variant := parts[0]
			var lod := int(parts[1])
			var kind := _kind_of(variant)
			var meshes := _glb_meshes("res://assets/trees/%s.glb" % variant, kind)
			var mesh: Mesh = meshes.get("%s_LOD%d" % [variant, lod])
			if mesh == null:
				continue
			var items: Array = cells[key][k2]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = mesh
			mm.instance_count = items.size()
			for i in items.size():
				var xf: Transform3D = items[i][0]
				mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - center))
				mm.set_instance_custom_data(i, Color(items[i][1], 0, 0, 0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = center
			mmi.visibility_range_begin = TREE_LOD_RANGES[lod][0]
			mmi.visibility_range_end = TREE_LOD_RANGES[lod][1]
			# shadows: near trees cast from LOD1, mid-distance trees from the sparse LOD2, far trees none
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if lod == 2 else GeometryInstance3D.GI_MODE_DYNAMIC
			add_child(mmi)
			if lod == 1 or lod == 2:
				var sh := MultiMeshInstance3D.new()
				sh.multimesh = mm
				sh.position = center
				sh.visibility_range_begin = 0.0 if lod == 1 else TREE_LOD_RANGES[1][0]
				sh.visibility_range_end = TREE_LOD_RANGES[1][0] + 4.0 if lod == 1 else 200.0
				sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				sh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				add_child(sh)
		done += 1
		if done % 40 == 0:
			await get_tree().process_frame


# ---------------------------------------------------------------- rocks, logs, roots
func _rock_mesh(name_: String) -> Dictionary:
	if name_.begins_with("moss_rock"):
		var num := int(name_.substr(9))
		var set_path := "res://assets/nature/rock_moss_set_01.glb" if num <= 6 else "res://assets/nature/rock_moss_set_02.glb"
		var m := _glb_meshes(set_path, "")
		var want := "rock_moss_set_0%d_rock%02d" % [1 if num <= 6 else 2, num]
		return {"mesh": m.get(want, m.values()[0]), "collide": true}
	var path := "res://assets/nature/%s.glb" % name_
	var m2 := _glb_meshes(path, "")
	return {"mesh": m2.values()[0] if m2.size() > 0 else null, "collide": name_ != "dry_branches_medium_01"}


func _add_static(name_: String, rows: Array, collide: bool, vis_end: float) -> void:
	var info := _rock_mesh(name_)
	var mesh: Mesh = info["mesh"]
	if mesh == null:
		return
	if name_ == "dry_branches_medium_01":
		var meshes := _glb_meshes("res://assets/nature/dry_branches_medium_01.glb", "")
		mesh = meshes.values()[rng.randi() % meshes.size()]
	var shape: Shape3D = null
	if collide and info["collide"]:
		if not shape_cache.has(mesh):
			shape_cache[mesh] = mesh.create_convex_shape(true, true)
		shape = shape_cache[mesh]
	for row in rows:
		var s: float = row[4]
		var xf := Transform3D(Basis(Vector3.UP, row[3]).scaled(Vector3(s, s, s)), Vector3(row[0], row[1], row[2]))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = xf
		mi.visibility_range_end = vis_end
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		add_child(mi)
		if shape:
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = xf
			static_body.add_child(cs)


func _build_rocks(R: Dictionary, props: Dictionary) -> void:
	for name_ in R:
		_add_static(name_, R[name_], true, 600.0)
	for name_ in props:
		_add_static(name_, props[name_], name_ == "dead_tree_trunk" or name_ == "tree_stump_01", 300.0)


# ---------------------------------------------------------------- ground plants
func _build_plants(Pl: Dictionary) -> void:
	var sets := {"fern": ["fern_02", 120.0], "shrub": ["shrub_02", 170.0], "dandelion": ["dandelion_01", 70.0],
		"celandine": ["celandine_01", 60.0], "nettle": ["nettle_plant", 60.0]}
	for kind in Pl:
		if not sets.has(kind):
			continue
		var glb: String = sets[kind][0]
		var meshes := _glb_meshes("res://assets/nature/%s.glb" % glb, "plant:" + glb)
		var variants: Array = meshes.values()
		var cells := {}
		for row in Pl[kind]:
			var key := Vector2i(int(floor(row[0] / PLANT_CELL)), int(floor(row[2] / PLANT_CELL)))
			var vi := rng.randi() % variants.size()
			var ck := Vector3i(key.x, key.y, vi)
			if not cells.has(ck):
				cells[ck] = []
			cells[ck].append(row)
		for ck in cells:
			var center := Vector3((ck.x + 0.5) * PLANT_CELL, 0, (ck.y + 0.5) * PLANT_CELL)
			center.y = world.terrain.height(center.x, center.z)
			var rows: Array = cells[ck]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = variants[ck.z]
			mm.instance_count = rows.size()
			for i in rows.size():
				var r: Array = rows[i]
				var s: float = r[4]
				var tilt := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.12))
				var b := tilt * Basis(Vector3.UP, r[3]).scaled(Vector3(s, s, s))
				mm.set_instance_transform(i, Transform3D(b, Vector3(r[0], r[1], r[2]) - center))
				mm.set_instance_custom_data(i, Color(rng.randf(), 0, 0, 0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = center
			mmi.name = "Plant_%s_%d" % [kind, get_child_count()]
			mmi.visibility_range_end = sets[kind][1]
			mmi.visibility_range_end_margin = 8.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == "shrub" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(mmi)


# ---------------------------------------------------------------- grass
func _grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := k * PI / 3.0
		var d := Vector3(cos(a), 0, sin(a)) * 0.5
		var n := Vector3(-sin(a), 0, cos(a))
		var p0 := -d
		var p1 := d
		var p2 := d + Vector3.UP
		var p3 := -d + Vector3.UP
		for v in [[p0, Vector2(0, 1)], [p1, Vector2(1, 1)], [p2, Vector2(1, 0)], [p0, Vector2(0, 1)], [p2, Vector2(1, 0)], [p3, Vector2(0, 0)]]:
			st.set_normal(n)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	return st.commit()


func _build_grass() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/grass.json"))
	var data := FileAccess.get_file_as_bytes("res://data/grass.bin").to_float32_array()
	var stride: int = meta["stride"]
	var ch: float = meta["chunk"]
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader")
	mat.set_shader_parameter("albedo_tex", load("res://assets/grass/grass_albedo.png"))
	mat.set_shader_parameter("normal_tex", load("res://assets/grass/grass_normal.jpg"))
	# clump regions in the atlas (u0, v0, u1, v1) and their width/height aspect
	var regions := [Vector4(0.20, 0.756, 0.49, 0.885), Vector4(0.59, 0.752, 0.82, 0.86), Vector4(0.02, 0.87, 0.20, 1.0),
		Vector4(0.24, 0.893, 0.49, 1.0), Vector4(0.575, 0.869, 0.80, 1.0)]
	mat.set_shader_parameter("regions", regions)
	var aspects := []
	for r in regions:
		aspects.append((r.z - r.x) / (r.w - r.y))
	var mesh := _grass_mesh()
	for c in meta["chunks"]:
		var start: int = c[2]
		var count: int = c[3]
		var center := Vector3((c[0] + 0.5) * ch - 512.0, float(c[4]), (c[1] + 0.5) * ch - 512.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = count
		mm.buffer = data.slice(start * stride, (start + count) * stride)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.position = center
		mmi.name = "Grass_%d" % get_child_count()
		mmi.visibility_range_end = 88.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.extra_cull_margin = 2.0
		add_child(mmi)
