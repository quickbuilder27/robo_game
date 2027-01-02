# Tickle the Dragon

A Roblox game. Tickle your dragon until it sneezes out the treasure it swallowed, grab it, and grow your hatchling into a legend.

- **Play or publish it:** open `build/TickleTheDragon.rbxl` in Roblox Studio and follow [docs/GUIDE.md](docs/GUIDE.md).
- **Store page:** icon, thumbnails and text are in `store/`.
- **What was checked, and what wasn't:** [docs/REVIEW.md](docs/REVIEW.md)
- **Change numbers, prices, treasure, music and sounds:** `src/shared/Config.luau`

## For developers

Built with [Rojo](https://rojo.space) 7.5, tested with [Lune](https://github.com/lune-org/lune) 0.10. `assets/World.rbxm` and the `.rbxl` are generated: edit `tools/build_map.luau` and `src/`.

```bash
lune run tools/build_map && rojo build default.project.json -o build/TickleTheDragon.rbxl
```

Run each of `economy`, `server`, `abuse`, `outage` and `client`:

```bash
lune run tests/server
```
