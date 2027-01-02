# Feed Your Volcano

A Roblox game. Stoke your volcano until it erupts, grab the gems before they cool, upgrade, evolve.

- **Play or publish it:** open `build/FeedYourVolcano.rbxl` in Roblox Studio. Steps are in [docs/GUIDE.md](docs/GUIDE.md).
- **Change numbers, prices and gems:** `src/shared/Config.luau`

## For developers

Built with [Rojo](https://rojo.space) 7.5 and tested with [Lune](https://github.com/lune-org/lune) 0.10. The `.rbxl` is generated: edit `src/`, never the built file.

```bash
rojo build default.project.json -o build/FeedYourVolcano.rbxl
```

```bash
lune run tests/economy && lune run tests/server && lune run tests/client && lune run tests/abuse && lune run tests/outage
```
