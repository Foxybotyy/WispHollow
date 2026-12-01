extends Node3D
## Chunked heightmap terrain: 16x16 chunks of 64 m, four LODs with skirts,
## HeightMapShape3D collision and the splat shader. Also answers height queries.

const N := 1025
const HALF := 512.0
const CHUNK := 64
const LOD_STEPS := [1, 2, 4, 8]
const LOD_RANGES := [[0.0, 210.0], [195.0, 470.0], [455.0, 950.0], [935.0, 0.0]]

var heights := PackedFloat32Array()
var water := PackedFloat32Array()          # 1024 x 1024 water surface heights (-100 = dry)
var material: ShaderMaterial
var water_texture: ImageTexture


func load_data(dir: String) -> void:
	heights = FileAccess.get_file_as_bytes(dir + "/heights.r32").to_float32_array()
	water = FileAccess.get_file_as_bytes(dir + "/water.r32").to_float32_array()
	var img := Image.create_from_data(1024, 1024, false, Image.FORMAT_RF, water.to_byte_array())
	water_texture = ImageTexture.create_from_image(img)


func h_at(i: int, j: int) -> float:
	return heights[clampi(j, 0, N - 1) * N + clampi(i, 0, N - 1)]


## Bilinear terrain height at world x, z.
func height(x: float, z: float) -> float:
	var fx := x + HALF
	var fz := z + HALF
	var i := int(floor(fx))
	var j := int(floor(fz))
	var tx := fx - i
	var tz := fz - j
	var a := h_at(i, j)
	var b := h_at(i + 1, j)
	var c := h_at(i, j + 1)
	var d := h_at(i + 1, j + 1)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


func normal(x: float, z: float) -> Vector3:
	var e := 1.0
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


## Water surface height at world x, z, or -100 where there is no water.
func water_height(x: float, z: float) -> float:
	var i := clampi(int(x + 512.0), 0, 1023)
	var j := clampi(int(z + 512.0), 0, 1023)
	return water[j * 1024 + i]


func _normal_ij(i: int, j: int) -> Vector3:
	return Vector3(h_at(i - 1, j) - h_at(i + 1, j), 2.0, h_at(i, j - 1) - h_at(i, j + 1)).normalized()


func build(mat: ShaderMaterial) -> void:
	material = mat
	material.set_shader_parameter("water_map", water_texture)
	var chunks := N / CHUNK
	for cz in chunks:
		for cx in chunks:
			for l in LOD_STEPS.size():
				var mi := MeshInstance3D.new()
				mi.mesh = _chunk_mesh(cx, cz, LOD_STEPS[l], 0.6 + l * 1.4)
				mi.material_override = material
				mi.visibility_range_begin = LOD_RANGES[l][0]
				mi.visibility_range_end = LOD_RANGES[l][1]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
				mi.name = "T_%d_%d_L%d" % [cx, cz, l]
				add_child(mi)
	_build_collision()


func _chunk_mesh(cx: int, cz: int, step: int, skirt: float) -> ArrayMesh:
	var n := CHUNK / step + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize(n * n)
	norms.resize(n * n)
	uvs.resize(n * n)
	var i0 := cx * CHUNK
	var j0 := cz * CHUNK
	for b in n:
		for a in n:
			var i := i0 + a * step
			var j := j0 + b * step
			var k := b * n + a
			verts[k] = Vector3(i - HALF, h_at(i, j), j - HALF)
			norms[k] = _normal_ij(i, j)
			uvs[k] = Vector2(i, j) / 1024.0
	for b in n - 1:
		for a in n - 1:
			var q := b * n + a
			idx.append_array([q, q + 1, q + n, q + 1, q + n + 1, q + n])
	# skirts along the four edges, emitted double sided
	var edges := []
	for a in n:
		edges.append([a, 0])
	for b in n:
		edges.append([n - 1, b])
	for a in range(n - 1, -1, -1):
		edges.append([a, n - 1])
	for b in range(n - 1, -1, -1):
		edges.append([0, b])
	var prev_top := -1
	var prev_bot := -1
	for e in edges:
		var top: int = e[1] * n + e[0]
		var bot := verts.size()
		verts.append(verts[top] - Vector3(0, skirt, 0))
		norms.append(norms[top])
		uvs.append(uvs[top])
		if prev_top >= 0 and prev_top != top:
			idx.append_array([prev_top, top, prev_bot, top, bot, prev_bot])
			idx.append_array([prev_top, prev_bot, top, top, prev_bot, bot])
		prev_top = top
		prev_bot = bot
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.set_meta("surface", "terrain")
	var shape := HeightMapShape3D.new()
	shape.map_width = N
	shape.map_depth = N
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


## Which ground layer dominates at a point (for footsteps): grass, forest, path, pebble, rock.
func surface_at(x: float, z: float, control: Image) -> String:
	if control == null:
		return "grass"
	var px := clampi(int(x + 512.0), 0, 1023)
	var pz := clampi(int(z + 512.0), 0, 1023)
	var c := control.get_pixel(px, pz)
	var nrm := normal(x, z)
	if 1.0 - nrm.y > 0.42:
		return "rock"
	var best := "grass"
	var bv := c.r
	if c.g > bv:
		best = "forest"
		bv = c.g
	if c.b > bv:
		best = "path"
		bv = c.b
	if c.a > bv:
		best = "pebble"
	return best
