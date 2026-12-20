# Releasing

1. Raise `version` in `mod.json`; write what changed in the release notes
   (GitHub's "Generate release notes" button helps).
   Versions are `MAJOR.MINOR.PATCH`; the first release is `0.1.0`.
2. Set `loader` to the oldest SukuLoader version with every API you use (the
   "Since" column in [api.md](api.md#reference)).
3. Keep the README written for players: what the mod does, its settings,
   which of their own files it reads, and a `## Credits` section for any art,
   sounds or models by other people (copied into the zip's README-<id>.txt).
4. Build the zips with `tools/package.sh <id>` ([tools.md](tools.md)). It
   never ships the player's own `sounds/`, `music/`, `icons/` or settings, nor
   the mod's `tools/`, `CLAUDE.md` or git files, nor anything in the mod's
   `.gitignore`: list files you may not share there, and the zip holds only
   what the repository holds.

A released zip is never rebuilt: `package.sh` keeps an existing
`<id>-<version>.zip`, so a change always needs a new version.

Don't ship the game's own files (extracted models, sounds, textures,
scripts) or art you don't have the rights to.

Changing a mod's `id` makes it a different mod to the loader: the player's
settings and files stay under the old id. Pick the id carefully before the
first release.
