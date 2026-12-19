# SukuLoader documentation

How to write mods for Touhou Sukusuku Racing with SukuLoader: from a first
"hello" to new items, bots that use them and online play.

**How sure is this?** Everything here comes from reading the game's scripts
and from mods that run in the game. The game pages mark
what is **untested** (it follows from the game's code, but no mod has tried
it yet); everything else a mod does. A game update can change any
of it: see [Staying compatible](compatibility.md).

## Start here

1. [Getting started](getting-started.md): what you need, your first mod, when your code runs
2. [mod.json](mod-json.md): every field
3. [Settings and buttons](settings.md): the Mods page
4. [API reference](api.md): what the loader gives your mod, and since which version
5. [Tools](tools.md): new mod, check, install, package
6. [Testing and debugging](testing.md)
7. [Releasing](releasing.md)
8. [Staying compatible](compatibility.md)

## The game

What you can use in the game, and how:

- [Races](game/races.md): finding the race, karts and HUD; signals; laps
- [Karts](game/karts.md): members, boosts, inputs, moving a kart
- [Items](game/items.md): kinds, the draw, new kinds, hits, effects
- [Bots](game/bots.md): how they work, making them use a new item
- [Menus and the HUD](game/menus-and-hud.md)
- [Sounds and your own files](game/sounds-and-files.md): playing sounds, loading icons, sounds and models
- [Online play](game/online.md)

## About the loader itself

- [API roadmap](api-roadmap.md): what is planned
- [The Mods page and the game menu](internals/mods-page.md)
- [Mod rows on the Custom Rules screen](internals/rules-rows.md)
- [Mod item kinds](internals/items.md)
- [Online messages](internals/net.md)
- [Race modes](internals/race-modes.md)
- [HUD panels that fit their content](internals/hud-panels.md)
