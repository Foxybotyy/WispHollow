# Wisp Hollow — open-world design notes

Native Godot 4.7 game (Forward+), assets prepared in Blender 5.2 from CC0 sources.
Mix of two references: (1) redwood forest river with clear pebble water, mossy rocks,
red toadstools, ferns, wisps, floating rune crystal, light shafts; (2) "Stillwater"-style
stone water-mill cottage on a pond with dock, rowboat, bridge, fish, fog, rain, cosy interior.

## Coordinates
Godot units = metres. +X east, +Y up, +Z south. Map 1024 x 1024 m centred on origin.
Heightmap `game/data/heights.r32`: 1025 x 1025 float32 LE, 1 m spacing, sample (i, j) at
x = i - 512, z = j - 512. Splat `game/data/control.png` 1024 x 1024 RGBA:
R grass meadow, G forest floor, B dirt path, A riverbed pebbles (rock is slope-driven in shader).

## Landmarks (x, z)
- Pond: centre (8, 42), ellipse rx 30, rz 20, water y = 2.0
- Mill cottage: centre (12, 14), 10 x 8 m footprint, front (door, dock) faces +Z/pond, floor y = 2.7
- Water wheel on east wall (x ~ 18.5, z 14); wooden flume from river at (34, -10); tailrace to pond
- River (north): waterfall cliff z ~ -172 (top y 24 -> plunge pool y 10), centreline in world.json,
  surface descends to 2.05 at pond inlet (30, 26)
- Outflow river: pond SW (-14, 56) -> gorge SW, surface 2.0 -> -4; footbridge at (-32, 72)
- Crystal glade: hill top (-100, -10), stone circle r 9, crystal hovers ~16 m above
- Campfire: (46, 36) on the east shore; meadow east (95, 30); lone tree + swing (110, 15)
- Player start: (-42, 90) looking NE across the bridge to the pond and mill

## Look
Golden-hour start, slow day cycle, SDFGI, volumetric fog (sun shafts), SSR/SSAO/SSIL, glow,
filmic tonemap, warm cosy interior lighting (stove, oil lamp, candles).
