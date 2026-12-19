# Staying compatible

- Members that start with `_` are private to the game: they work, but an
  update may rename them. Before you use one, check it exists
  (`"_item_weights" in race`) and log an error when it doesn't, instead of
  crashing.
- Prefer signals and public calls over private state, and multipliers over
  replacing values (the game and custom rules have already scaled them).
- Never call the game's own `setup()`-style functions twice, and don't
  free or reparent the game's nodes.
- When the game updates, start it with your mod and read the log first.

## The loader's promise

SukuLoader never removes or changes API that mods use; new API is only
added, with a new minor version and a row in [api.md](api.md#reference).
A mod that sets `"loader"` correctly keeps working on every newer loader.
