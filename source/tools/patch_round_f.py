"""Fix round F (found reviewing the gameplay video): a wisp up close no longer crushes the auto exposure
(its glow fades as you near it), door and teapot sounds no longer clip, a limiter guards the master bus,
and the tour walks out through the middle of the doorway."""
import os

ROOT = r"C:\Users\badfo\Documents\WispHollow"


def patch(rel, pairs):
    p = os.path.join(ROOT, rel)
    s = open(p, encoding="utf-8").read()
    for a, b in pairs:
        assert a in s, (rel, a[:100])
        s = s.replace(a, b, 1)
    open(p, "w", encoding="utf-8", newline="\n").write(s)


# ---------------------------------------------------------------- wisps: glow fades up close
patch("game/scripts/life.gd", [
    ("\t\tcore.draw_pass_1 = _blob(true, Color(0.75, 1.0, 0.96) * 6.0, 0.45)\n",
     "\t\tcore.draw_pass_1 = _blob(true, Color(0.75, 1.0, 0.96) * 6.0, 0.45)\n"
     "\t\t# up close the glow would fill the screen and drag the auto exposure down, so it fades as you near it\n"
     "\t\t_near_fade(core.draw_pass_1, 0.5, 2.4)\n"),
    ("\t\thalo.draw_pass_1 = _blob(true, Color(0.3, 0.95, 0.85) * 1.2, 1.8)\n",
     "\t\thalo.draw_pass_1 = _blob(true, Color(0.3, 0.95, 0.85) * 1.2, 1.8)\n"
     "\t\t_near_fade(halo.draw_pass_1, 1.6, 7.5)\n"),
    ("\t\ttrail.draw_pass_1 = _blob(true, Color(0.55, 1.0, 0.92) * 3.0, 0.12)\n",
     "\t\ttrail.draw_pass_1 = _blob(true, Color(0.55, 1.0, 0.92) * 3.0, 0.12)\n"
     "\t\t_near_fade(trail.draw_pass_1, 0.3, 1.6)\n"),
    ("\t\t(w[\"light\"] as OmniLight3D).light_energy = 1.4 + sin(t * 3.0 + s) * 0.3\n",
     "\t\tvar wl := w[\"light\"] as OmniLight3D\n"
     "\t\twl.light_energy = 1.4 + sin(t * 3.0 + s) * 0.3\n"
     "\t\tif Game.player:\n"
     "\t\t\t# its glow in the mist thins out when you stand inside it\n"
     "\t\t\tvar dcam: float = (w[\"node\"] as Node3D).global_position.distance_to(Game.player.camera.global_position)\n"
     "\t\t\twl.light_volumetric_fog_energy = 3.0 * smoothstep(1.5, 8.0, dcam)\n"),
    ("func _ring_tex() -> GradientTexture2D:",
     "## Fade a glow quad's material out as the camera gets closer than `far` (gone at `near`).\n"
     "func _near_fade(q: QuadMesh, near: float, far: float) -> void:\n"
     "\tvar m := q.material as StandardMaterial3D\n"
     "\tm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA\n"
     "\tm.distance_fade_min_distance = near\n"
     "\tm.distance_fade_max_distance = far\n"
     "\n"
     "\n"
     "func _ring_tex() -> GradientTexture2D:"),
])

# ---------------------------------------------------------------- sounds: no clipping
patch("game/scripts/props.gd", [
    ("\t\tp.stream = snd\n\t\tp.volume_db = -4.0\n\t\tdoor_node.add_child(p)\n",
     "\t\tp.stream = snd\n\t\tp.volume_db = -12.0\n\t\tp.unit_size = 3.0\n\t\tdoor_node.add_child(p)\n"),
    ("\t\tp.stream = snd\n\t\tp.position = Vector3(2.2, 1.0, 2.0)\n",
     "\t\tp.stream = snd\n\t\tp.volume_db = -15.0\n\t\tp.unit_size = 3.0\n\t\tp.position = Vector3(2.2, 1.0, 2.0)\n"),
])
patch("game/scripts/game.gd", [
    ("func _ready() -> void:\n\tprocess_mode = Node.PROCESS_MODE_ALWAYS\n",
     "func _ready() -> void:\n\tprocess_mode = Node.PROCESS_MODE_ALWAYS\n"
     "\t# a gentle ceiling on the master bus so a door slam right by your ear never clips\n"
     "\tvar lim := AudioEffectHardLimiter.new()\n"
     "\tlim.ceiling_db = -1.0\n"
     "\tAudioServer.add_bus_effect(0, lim)\n"),
])

# ---------------------------------------------------------------- tour: out through the middle of the doorway
patch("game/scripts/tour.gd", [
    ("\t# --- out of the door and along the dock\n"
     "\tawait _walk([Vector2(12.3, 17.3), Vector2(12.15, 18.9), Vector2(12.05, 20.8), Vector2(12.0, 24.0), Vector2(12.0, 30.2)], 0.88)\n",
     "\t# --- out through the middle of the doorway into the evening light, and along the dock\n"
     "\t_look_at(Vector3(12.0, 2.9, 34.0), 2.4)\n"
     "\tawait _walk([Vector2(12.05, 16.75), Vector2(12.0, 18.9), Vector2(12.0, 21.0)], 0.85, false)\n"
     "\tawait _walk([Vector2(12.0, 24.0), Vector2(12.0, 30.2)], 0.88)\n"),
])
print("round F patched")
