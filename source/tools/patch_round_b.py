"""Fix round B: floor z-fight, thicker roof, indoor fog off, crystal light beam, plunge pool rim,
exposure, forest haze, rainy water, wisp glare, ground/rock tints."""
import os

ROOT = r"C:\Users\badfo\Documents\WispHollow"


def patch(rel, pairs):
    p = os.path.join(ROOT, rel)
    s = open(p, encoding="utf-8").read()
    for a, b in pairs:
        assert a in s, (rel, a[:90])
        s = s.replace(a, b)
    open(p, "w", encoding="utf-8", newline="\n").write(s)


# 1) house model: foundation top below the floorboards, thicker roof (less light leaking into the loft)
patch("source/tools/blender_house.py", [
    ('    mb.box((-hx - 0.15, -hy - 0.15, -0.02), (hx + 0.15, hy + 0.15, 0.0), M["found"], 2.2, faces=("+z",))',
     '    mb.box((-hx - 0.15, -hy - 0.15, -0.05), (hx + 0.15, hy + 0.15, -0.03), M["found"], 2.2, faces=("+z",))'),
    ("    run_ = D / 2 + OVER\n    drop = OVER * math.tan(PITCH) - 0.12\n    th = 0.16",
     "    run_ = D / 2 + OVER\n    drop = OVER * math.tan(PITCH) - 0.12\n    th = 0.32"),
])

# 2) environment: no volumetric fog indoors, calmer exposure, thinner daytime haze
patch("game/scripts/environment.gd", [
    ("\tenv.tonemap_exposure = 0.92", "\tenv.tonemap_exposure = 0.82"),
    ("\tcam_attr.auto_exposure_scale = 0.33", "\tcam_attr.auto_exposure_scale = 0.28"),
    ("\tenv.volumetric_fog_density = lerpf(0.0011, 0.018, mist) + rain * 0.005 + sunset * 0.002 + (1.0 - day) * 0.0025",
     "\tvar indoor := 0.0\n"
     "\tif Game.world and Game.world.has_node(\"Props\"):\n"
     "\t\tindoor = Game.world.get_node(\"Props\").indoor_amount\n"
     "\tenv.volumetric_fog_density = (lerpf(0.0005, 0.018, mist) + rain * 0.005 + sunset * 0.002 + (1.0 - day) * 0.0025) * (1.0 - indoor)\n"
     "\tenv.tonemap_exposure = lerpf(0.82, 0.68, overcast)"),
])
patch("game/scripts/props.gd", [
    ("var tea_steam: GPUParticles3D", "var tea_steam: GPUParticles3D\nvar indoor_amount := 0.0"),
    ("\t# rain on the roof\n\tif Game.player and Game.weather == \"rain\":\n\t\tvar lp: Vector3 = house.to_local(Game.player.global_position)\n\t\tif absf(lp.x) < 4.6 and absf(lp.z) < 3.4 and lp.y > -0.5 and lp.y < 8.0:\n\t\t\tGame.discover(\"rain\")",
     "\t# indoors?  (fog off inside, rain-on-the-roof discovery)\n\tvar inside := false\n\tif Game.player:\n"
     "\t\tvar lp: Vector3 = house.to_local(Game.player.global_position)\n"
     "\t\tinside = absf(lp.x) < 4.6 and absf(lp.z) < 3.45 and lp.y > -0.5 and lp.y < 8.0\n"
     "\t\tif inside and Game.weather == \"rain\":\n\t\t\tGame.discover(\"rain\")\n"
     "\tindoor_amount = move_toward(indoor_amount, 1.0 if inside else 0.0, delta * 1.5)"),
])

# 3) crystal: a real volumetric spotlight beam instead of the additive cone
patch("game/scripts/life.gd", [
    ("\t# light beam down to the altar\n\tvar beam := MeshInstance3D.new()",
     "\t# light beam down to the altar (volumetric spotlight)\n"
     "\tvar spot := SpotLight3D.new()\n"
     "\tspot.light_color = Color(0.5, 1.0, 0.92)\n"
     "\tspot.light_energy = 3.0\n"
     "\tspot.spot_range = 18.0\n"
     "\tspot.spot_angle = 11.0\n"
     "\tspot.spot_attenuation = 0.6\n"
     "\tspot.light_volumetric_fog_energy = 14.0\n"
     "\tspot.shadow_enabled = false\n"
     "\tspot.rotation_degrees = Vector3(-90, 0, 0)\n"
     "\tspot.position = Vector3(0, 11.0, 0)\n"
     "\troot.add_child(spot)\n"
     "\tbeam_spot = spot\n"
     "\tvar fogcol := FogVolume.new()\n"
     "\tfogcol.size = Vector3(5.0, 13.0, 5.0)\n"
     "\tfogcol.shape = RenderingServer.FOG_VOLUME_SHAPE_CYLINDER\n"
     "\tvar fmat := FogMaterial.new()\n"
     "\tfmat.density = 0.05\n"
     "\tfmat.albedo = Color(0.85, 1.0, 0.97)\n"
     "\tfogcol.material = fmat\n"
     "\tfogcol.position = Vector3(0, 6.5, 0)\n"
     "\troot.add_child(fogcol)\n"
     "\tvar beam := MeshInstance3D.new()"),
    ("\tbeam.mesh = cm\n", "\tbeam.mesh = cm\n\tbeam.visible = false\n"),
    ("var beam_mat: ShaderMaterial", "var beam_mat: ShaderMaterial\nvar beam_spot: SpotLight3D"),
    ('\tbeam_mat.set_shader_parameter("strength", 0.03 + home * 0.012 + aw * 0.06 + crystal_pulse * 0.08)',
     '\tbeam_mat.set_shader_parameter("strength", 0.0)\n'
     '\tif beam_spot:\n\t\tbeam_spot.light_energy = 2.0 + home * 0.6 + aw * 3.0 + crystal_pulse * 4.0'),
    ("\t\tlight.light_volumetric_fog_energy = 3.0\n\t\twisp.add_child(light)",
     "\t\tlight.light_volumetric_fog_energy = 3.0\n\t\tlight.light_specular = 0.15\n\t\twisp.add_child(light)"),
])

# 4) plunge pool: no artificial dike, a gentle natural rim; water only inside the pool
patch("source/tools/world_gen.py", [
    ("rim_zone = (pool >= 0.97) & (pool < 1.7) & (d_riv > w_riv * 0.5 + 0.5) & (Z > -171)\nh = np.where(rim_zone, np.maximum(h, 10.22 + (pool - 0.97) * 1.5), h)",
     "rim_zone = (pool >= 0.98) & (pool < 1.45) & (d_riv > w_riv * 0.5 + 0.3) & (Z > -171)\n"
     "h = np.where(rim_zone, np.maximum(h, 10.12 - (pool - 0.98) * 1.6), h)"),
    ("wmap = np.where(pool < 1.15, np.maximum(wmap, 10.0), wmap)", "wmap = np.where(pool < 1.0, np.maximum(wmap, 10.0), wmap)"),
])

# 5) terrain tints: greener forest floor on the hills, greyer rock
patch("game/shaders/terrain.gdshader", [
    ("uniform vec3 forest_tint : source_color = vec3(0.72, 0.7, 0.62);", "uniform vec3 forest_tint : source_color = vec3(0.6, 0.63, 0.48);\nuniform vec3 rock_tint : source_color = vec3(0.72, 0.7, 0.66);"),
    ("\talb += ah[4].rgb * k4 + ah[5].rgb * k5;", "\talb += ah[4].rgb * rock_tint * k4 + ah[5].rgb * k5;"),
])

# 6) water darker and greyer while it rains
patch("game/shaders/water.gdshader", [
    ("\tEMISSION = water_body * (1.0 - fres) * (1.0 - foam);",
     "\tEMISSION = water_body * (1.0 - fres) * (1.0 - foam) * (1.0 - rain * 0.4);"),
])
print("round B patched")
