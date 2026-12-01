# Wisp Hollow

A cosy first-person open world built with **Godot 4.7** and **Blender**: a stone water mill on a misty pond, a redwood river climbing to a waterfall, and a floating rune crystal whose wisps have wandered off into the forest.

![Wisp Hollow](docs/tour.png)

**Videos:** 90 s of gameplay and a 65 s scenery tour, both 1440p60, are on the [Releases page](../../releases).

## What you can do
- Open the mill, light the stove, make tea, rock by the fire, climb to the loft and sleep until morning
- Feed the fish from the dock, or row the boat out on the pond
- Follow the river through the redwoods up to the waterfall
- Catch the glowing wisps and send them home to the crystal (bring all seven back)
- Ring the musical toadstools, light the campfire, use the swing in the meadow
- Day and night cycle (36 minutes a day) with clear, misty and rainy weather, and a journal with 16 discoveries

## Run it (Windows)
1. Download **Godot 4.7.2** (`Godot_v4.7.2-stable_win64.exe`) from the [Godot download archive](https://godotengine.org/download/archive/) and put it in a folder called `engine` next to this README.
2. Double-click **`Play Wisp Hollow.bat`**. The first run imports the assets, which takes a few minutes. After that it loads in about 15 seconds.

You can also open the `game` folder as a project in the Godot 4.7 editor. It needs a Vulkan GPU, and an RTX-class card is recommended. It uses SDFGI, volumetric fog, SSR and FSR 2.

**Controls:** mouse to look, WASD to move, Shift to run, Space to jump, Ctrl to crouch, E or click to interact, F for the lantern, J for the journal, Esc for the menu, F11 for fullscreen, F12 for a photo. See [HOW TO PLAY.txt](HOW%20TO%20PLAY.txt).

## Repo layout
- `game/`: the Godot project (scripts, shaders, assets, generated terrain and placement data)
- `source/tools/`: the Python and Blender generators for the terrain, vegetation scatter, trees, house and props
- `source/DESIGN.md`: the world layout spec

![Pond at golden hour](docs/pond.png)
![The mill at night](docs/night.png)

## Credits
Models and textures from [Poly Haven](https://polyhaven.com) (CC0). Sounds from OpenGameArt (CC0 and CC-BY 3.0) and Kenney (CC0). Fonts are under the SIL OFL. Full list in [CREDITS.txt](CREDITS.txt).
