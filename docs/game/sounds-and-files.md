# Sounds and your own files

## Sounds

Sound effects play on the **`SFX`** bus, which the game's sound volume slider
controls.

- **Your own sound:** an `AudioStreamPlayer3D` with
  `bus = "SFX"`, added to the race scene at a position, or as a child of a
  moving node so the sound travels with it.
  Free the player to cut the sound off.
- **A game sound:** `GameAudio.play_world(key, position)` with one of the
  game's sound keys (`"ofuda_hit"`, `"mimi_launch"`, `"body"`, `"arm"`, ...).
  Unknown keys play nothing, silently.
- **Replacing a game sound or picture:** see [below](#replacing-the-games-files).
- **Loudness:** keep effects around -14 LUFS so they match the game.
  `tools/normalize_audio.py --lufs -14 <file>` evens a file out.

## Your own files: icons, sounds, models

Files in your mod's folder are read with plain file access at runtime;
they are not imported like in a Godot project. `loader.load_texture`,
`load_audio` and `load_model` do this for you ([API](../api.md#your-files));
underneath they use:

| File | How to load it |
|---|---|
| PNG icon | `ImageTexture.create_from_image(Image.load_from_file(path))` |
| OGG / MP3 / WAV | `AudioStreamOggVorbis.load_from_file(path)`, `AudioStreamMP3...`, `AudioStreamWAV...`; set `loop` yourself |
| GLB / glTF model | `GLTFDocument.append_from_file(path, state)`, then `generate_scene(state)` (untested in this game) |

`mod_dir` is your folder; build paths with `mod_dir.path_join("assets/...")`.

**Let players use their own files.** If your mod should play the
player's own sounds or music, keep those in a folder the installer never
overwrites (`sounds/`, `music/` or `icons/` inside the mod), and fall back to
your defaults when a file is missing.

The game's item icons are about 256×256 PNGs with a transparent background.

## Replacing the game's files

Game 4.7.1; replacing sounds is untested.

- **Not loaded yet** (almost every picture when mods start): make your
  resource and call `take_over_path("res://path/of/the/game/file.png")`.
  Godot's resource cache then hands yours to every later `load()` and scene.
  Keep a reference to it: the cache only keeps weak ones.
- **Already loaded** (`ResourceLoader.has_cached(path)`: 29 pictures at
  start, such as the menu button art, plants and the coin; most sound
  effects): the game holds the old object. For a picture, swap the image
  behind it: `RenderingServer.texture_replace(old.get_rid(),
  RenderingServer.texture_2d_create(image))`, with the image resized to the
  old size (layouts use it). Keep `old` loaded. For a sound of the same
  type, copy its data into the old stream (`data` for MP3,
  `packet_sequence` for Ogg).
- Music is played its own way, not through these resources: replacing a
  song takes more than swapping its file.
- `ResourceLoader.list_directory("res://ui/art/")` lists the game's files
  (as `name.png.import`); drop `.import` / `.remap`.

