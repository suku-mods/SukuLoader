# SukuLoader

Mod loader for Touhou Sukusuku Racing!

## Installation

Extract the release zip into the game folder, then run `install-windows.bat` (Windows) or `./install-linux.sh` (Linux, Proton). 

Put mods in `<game>/mods/<mod>/`. To turn mods off, run `uninstall-windows.bat` or delete `override.cfg`.

## Creating your own mods

Start with [docs/](docs/README.md): a first mod, `mod.json`, settings, the API, and how the game's races, karts, items, bots and menus work.

```sh
tools/new-mod.sh my_mod "My Mod"   # a new mod next to SukuLoader
tools/check.sh my_mod              # compile-check without the game
tools/install.sh my_mod            # loader + mod into the game
tools/package.sh my_mod            # release zips into ../dist/
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## AI disclosure

Most of the code and docs here were written with an AI assistant. The ideas, design decisions and playtesting are human. 

Contributions are welcome whether you use AI tools or not; either way, test your change in the game and say how you checked it.

## License

MIT, see [LICENSE](LICENSE).

Touhou Project is by Team Shanghai Alice; Touhou Sukusuku Racing belongs to
its developers. This is an unofficial fan project, not affiliated with
either, and contains none of the game's files.
