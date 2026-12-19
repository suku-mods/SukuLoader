# Getting started

Write your first mod for Touhou Sukusuku Racing. The game is built with Godot 4.7.1; mods are GDScript files that SukuLoader loads when the game starts, from `<game>/mods/<id>/`. The game's own files are never changed.

## What you need

- The game, and SukuLoader installed (it comes with every release zip).
- A text editor. GDScript is Python-like; the
  [Godot 4 docs](https://docs.godotengine.org/en/4.4/tutorials/scripting/gdscript/)
  cover the language and every engine class used here.
- Optional: a Godot 4 editor binary, to compile-check scripts without
  starting the game (`tools/check.sh`, see [Testing](testing.md)).

You never need the game's source. This guide names the game's nodes,
members and signals you can use, and what they do.

## Your first mod

The quick way, from a SukuLoader checkout: `tools/new-mod.sh hello_world "Hello World"` creates the folder below from a template next to SukuLoader ([tools.md](tools.md)). By hand:

A mod is a folder with two files:

```
<game>/mods/hello_world/
├── mod.json
└── main.gd
```

`mod.json`:

```json
{
  "id": "hello_world",
  "name": "Hello World",
  "version": "0.1.0",
  "author": "you",
  "description": "Says hello when a race starts.",
  "loader": "0.1.0"
}
```

The folder name must equal `id`: lower case, digits and `_`.

`main.gd`:

```gdscript
extends Node

const ID := "hello_world"

var mod_dir: String  # set by the loader: this mod's folder
var loader: Node     # set by the loader: the SukuLoader API

var race: Node

func _ready() -> void:
	loader.log_info("%s: loaded from %s" % [ID, mod_dir])

func _physics_process(_delta: float) -> void:
	var found := get_tree().get_first_node_in_group("race_manager")
	if found == race:
		return
	race = found
	if race != null:
		race.race_started.connect(func(): loader.log_info("%s: hello, %d racers!" % [ID, race.karts.size()]))
```

Start the game, start a race, and look in the game's log
(`user://logs/godot.log`; under Windows
`%APPDATA%\Godot\app_userdata\TouhouSukusukuRacing\logs\godot.log`):

```
[ModLoader] hello_world 0.1.0: loaded
[ModLoader] hello_world: loaded from ...
[ModLoader] hello_world: hello, 8 racers!
```

The mod also shows up on the **Mods** page of the main menu, where players
can turn it off.

The loader's full API, every `mod.json` field and the Mods page settings
are in [mod-json.md](mod-json.md), [settings.md](settings.md) and [api.md](api.md). Next: the pages under [game/](README.md#the-game) on races, karts, items and more.

## How and when your code runs

- **`_mod_init()`** runs very early, before the first scene loads. Use it
  only to replace game resources (`take_over_path`, below).
- **`_ready()`** runs once the game's autoloads are ready, before the
  title screen.
- Your mod node is a child of the loader's autoload, which sits after the
  game's own autoloads in the tree. It is never freed, it keeps running
  through menus, races and restarts, and it doesn't pause with the pause
  menu.
- **Your `_physics_process` runs before the race's in the same frame**:
  you see the race state just before the game acts on it (for example,
  just before it draws an item). The karts, the race manager and items run
  after you.

What this means in practice:

- **Find the race again and again.** A race is a new scene every time, and
  a **restart replaces** the race manager, all karts and the HUD with new
  ones. Keep references, but check them each frame (as above) or with
  `is_instance_valid()`, and drop everything that belongs to the old race.
- **Nodes you add to a race scene are freed** with it, including on a
  restart. That is usually what you want for effects and props.
- The results screen sets the race scene to `PROCESS_MODE_DISABLED`: nodes
  you added under it stop. Your mod node itself keeps running.
- In **online races on a guest**, the race is only a copy of the host's,
  see [Online play](game/online.md). Most mods check `race.network_replica`
  and do nothing when it is true.
