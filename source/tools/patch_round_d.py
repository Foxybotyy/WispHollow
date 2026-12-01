"""Fix round D: smooth plunge-pool surface, river level held through the pool outlet, streakier falls curtain,
wet streaks on the gorge walls, olive mill-pond water, greener meadow ground, bushes along the cliff top."""
import os

ROOT = r"C:\Users\badfo\Documents\WispHollow"


def patch(rel, pairs):
    p = os.path.join(ROOT, rel)
    s = open(p, encoding="utf-8").read()
    for a, b in pairs:
        assert a in s, (rel, a[:100])
        s = s.replace(a, b, 1)
    open(p, "w", encoding="utf-8", newline="\n").write(s)


# ---------------------------------------------------------------- water.gd
p = os.path.join(ROOT, "game/scripts/water.gd")
s = open(p, encoding="utf-8").read()
a = s.index("func _build_pool() -> void:")
b = s.index("\tvar mat := water_mat_still.duplicate() as ShaderMaterial", a)
s = s[:a] + '''func _build_pool() -> void:
	# a smooth ellipse over world_gen's basin (centre -20,-164, radii 13 x 10), a touch larger so the rim hides its edge
	var y := 10.0
	var c := Vector2(-20.0, -164.0)
	var rad := Vector2(13.0, 10.0) * 1.04
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 72
	var rings := 8
	for ri in rings:
		var r0 := float(ri) / rings
		var r1 := float(ri + 1) / rings
		for si in seg:
			var a0 := TAU * si / seg
			var a1 := TAU * (si + 1) / seg
			var d0 := Vector2(cos(a0) * rad.x, sin(a0) * rad.y)
			var d1 := Vector2(cos(a1) * rad.x, sin(a1) * rad.y)
			for q in [c + d0 * r0, c + d0 * r1, c + d1 * r1, c + d0 * r0, c + d1 * r1, c + d1 * r0]:
				st.set_normal(Vector3.UP)
				st.set_uv(q)
				st.add_vertex(Vector3(q.x, y, q.y))
	st.index()
''' + s[b:]
old = ("\t\t\tfor i in hs.size():\n"
       "\t\t\t\ths[i] = minf(float(hs[i]), 9.97)\n")
assert old in s
s = s.replace(old, "\t\t\tfor i in hs.size():\n"
                   "\t\t\t\tvar pr := Vector2((float(pts[i][0]) + 20.0) / 13.0, (float(pts[i][1]) + 164.0) / 10.0).length()\n"
                   "\t\t\t\ths[i] = 9.97 if pr < 1.1 else minf(float(hs[i]), 9.97)\n")
old = ('\twater_mat_still.set_shader_parameter("absorb", Vector3(0.62, 0.24, 0.2))\n'
       '\twater_mat_still.set_shader_parameter("scatter_color", Color(0.035, 0.085, 0.07))\n')
assert old in s
s = s.replace(old, '\twater_mat_still.set_shader_parameter("absorb", Vector3(0.55, 0.32, 0.42))\n'
                   '\twater_mat_still.set_shader_parameter("scatter_color", Color(0.04, 0.07, 0.04))\n'
                   '\twater_mat_still.set_shader_parameter("body_tint", Color(0.8, 0.86, 0.62))\n')
old = "\tmat.set_shader_parameter(\"scatter_color\", Color(0.05, 0.16, 0.14))\n"
assert old in s
s = s.replace(old, old + "\tmat.set_shader_parameter(\"body_tint\", Color(0.7, 0.85, 0.82))\n")
open(p, "w", encoding="utf-8", newline="\n").write(s)

patch("game/shaders/water.gdshader", [
    ("uniform vec3 scatter_color : source_color = vec3(0.05, 0.16, 0.14);",
     "uniform vec3 scatter_color : source_color = vec3(0.05, 0.16, 0.14);\n"
     "uniform vec3 body_tint : source_color = vec3(0.7, 0.85, 0.82);      // colour of deeper water"),
    ("mix(vec3(1.0), vec3(0.7, 0.85, 0.82), clamp(depth_v * 1.5, 0.0, 0.6))",
     "mix(vec3(1.0), body_tint, clamp(depth_v * 1.5, 0.0, 0.6))"),
])

# ---------------------------------------------------------------- waterfall: streaks of water, not a grey sheet
patch("game/shaders/waterfall.gdshader", [
    ("\tfloat edge = smoothstep(0.0, 0.12, uv.x) * smoothstep(1.0, 0.88, uv.x);",
     "\tfloat edge = smoothstep(0.0, 0.2, uv.x) * smoothstep(1.0, 0.8, uv.x);"),
    ("\tALPHA = clamp((0.32 + white * 0.55) * edge, 0.0, 1.0);",
     "\tALPHA = clamp((0.1 + white * 0.85) * edge, 0.0, 1.0);"),
])

# ---------------------------------------------------------------- terrain: darker wet gorge with streaks, greener meadow
patch("game/shaders/terrain.gdshader", [
    ("* rock_tint * mix(1.0, 0.7, gorge);", "* rock_tint * mix(1.0, 0.6, gorge);"),
    ("\talb *= mix(vec3(1.0), grass_tint, (bw[0] / tot) * 0.6);", "\talb *= mix(vec3(1.0), grass_tint, (bw[0] / tot) * 0.85);"),
    ("\talb *= mix(0.86, 1.12, macro);",
     "\talb *= mix(0.86, 1.12, macro);\n"
     "\t// wet streaks running down the gorge walls\n"
     "\tfloat streak = texture(macro_noise, vec2((p.x + p.z) * 0.22, p.y * 0.015)).r;\n"
     "\talb *= mix(1.0, 0.55, gorge * kp * smoothstep(0.42, 0.72, streak));"),
])
patch("game/scripts/world.gd", [
    ('m.set_shader_parameter("grass_tint", Color(0.66, 0.84, 0.5))', 'm.set_shader_parameter("grass_tint", Color(0.6, 0.78, 0.44))'),
])

# ---------------------------------------------------------------- place_gen: bushes on the cliff top, boulders at its foot
patch("source/tools/place_gen.py", [
    ("# boulders through the forest and on the hills\n",
     "# bushes along the top of the falls cliff (hide its jagged lip) and boulders at its foot; own RNG so the\n"
     "# rest of the layout stays put\n"
     "crng = np.random.default_rng(4242)\n"
     "def cliff_line(x):\n"
     "    return -172.5 + 3.0 * math.sin(x * 0.11) + 1.5 * math.sin(x * 0.37 + 1)\n"
     "for x in np.arange(-47.0, 9.0, 2.3):\n"
     "    if abs(x + 19) < 5.5:\n"
     "        continue\n"
     "    xx = float(x + crng.uniform(-0.6, 0.6))\n"
     "    zz = cliff_line(xx) - crng.uniform(2.9, 4.2)\n"
     "    put(\"trees\", [\"bush_a\", \"bush_b\"][int(crng.integers(2))], xx, zz, rot=float(crng.uniform(0, math.tau)),\n"
     "        scale=float(crng.uniform(0.8, 1.35)), sink=0.1)\n"
     "for x in list(np.arange(-46.0, -33.0, 3.4)) + list(np.arange(-5.0, 8.0, 3.4)):\n"
     "    xx = float(x + crng.uniform(-0.8, 0.8))\n"
     "    zz = cliff_line(xx) + crng.uniform(2.6, 4.0)\n"
     "    s = float(crng.uniform(0.9, 1.6))\n"
     "    put(\"rocks\", \"moss_\" + rocks_big[int(crng.integers(6))], xx, zz, rot=float(crng.uniform(0, math.tau)), scale=s, sink=0.35 * s)\n"
     "# boulders through the forest and on the hills\n"),
])
print("round D patched")
