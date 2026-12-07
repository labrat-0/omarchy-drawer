<div align="center">

<a href="https://ratlabs.tech"><img src="https://raw.githubusercontent.com/labrat-0/omarchy-drawer/main/.github/ratlabs-banner.svg?v=202611290858" alt="RatLabs · Plugin Drawer" width="100%"></a>

![qml](https://img.shields.io/badge/qml-quickshell-24283b?style=for-the-badge&labelColor=1a1b26&color=24283b&logo=qt&logoColor=7aa2f7)
![omarchy](https://img.shields.io/badge/omarchy-bar_plugin-24283b?style=for-the-badge&labelColor=1a1b26&color=24283b)
[![ratlabs](https://img.shields.io/badge/ratlabs-lab-24283b?style=for-the-badge&labelColor=1a1b26&color=24283b)](https://ratlabs.tech)

</div>

# Plugin drawer (`labrat.drawer`)

An Omarchy bar widget: one icon (a dresser made of dots) that opens a menu of your bar plugins,
organized into sections. Picking one opens that plugin's own panel.

<p align="center"><img src="preview.png" alt="The drawer open: a four-across grid of bar plugins in sections over a dot field" width="575"></p>

The menu is a compact four-across icon grid over a fine monochrome dot field
in the look of the mickdonahue.io background: a still, straight grid of soft
dots that brighten and move aside around the mouse, then settle back.

- Every non-Omarchy bar widget joins the drawer automatically, so new installs
  land in the menu. Their bar icons stay hidden but keep running.
- Picking a plugin briefly reveals its icon next to the drawer so its panel has
  something to anchor to, then hides it again once the panel closes.
- Arrow keys, Enter and Esc work inside the menu.

## Settings (on the `labrat.drawer` entry in `~/.config/omarchy/shell.json`)

| Key | Meaning |
|---|---|
| `auto` | `true` (default): include every non-first-party widget. |
| `exclude` | Widget ids to keep on the bar. |
| `items` | Extra ids to include, e.g. first-party `omarchy.weather`. |
| `groups` | `[{ "title": "Tools", "items": [ids] }]`. Anything left over is sectioned by its manifest category. |
| `icons` | `{ "<id>": "<glyph>" }` overrides for menu tile icons. |

## IPC

```
omarchy-shell labrat.drawer toggle|open|close
omarchy-shell labrat-drawer launch <widget-id>
omarchy-shell labrat-drawer health      # {"ok":true,"missing":[],"slots":..,"inDrawer":..,"hidden":..}
```

## Surviving Omarchy updates

Omarchy gives plugins no API over other bar slots, so the drawer finds them
through the QML item tree (`activeItem`, `region`, `moduleName`,
`registryMetadata`, `firstParty`, `registered`). Nothing guarantees those
survive a release, so the drawer is built to break safely and loudly:

- **Fail-safe.** On every sync it checks that its own slot is findable and every
  slot still has those properties. If not, it hides nothing, puts every widget
  back on the bar, turns its icon into a red warning, and the menu names what
  changed.
- **`bin/drawer-check`** checks Omarchy's shell source (`--static`), the running
  drawer (`--runtime`), or both, and sends a desktop notification on a problem.
- **Hooks** in `hooks/`, installed with `omarchy hook install`, are thin wrappers
  that call the checker in this repo: `post-update` runs the source check during
  `omarchy update`, and `post-boot` runs both once the new shell is up.

Install: symlink this checkout to `~/.config/omarchy/plugins/labrat.drawer`.
Edits through the symlink don't hot-reload; run `omarchy restart shell`.

## Credits

The dot field (`Aurora.qml`, `shaders/aurora.frag`) is a port of the
[mickdonahue.io](https://mickdonahue.io) background (its `js/fx.js` dot grid).
`shaders/aurora.frag.qsb` is compiled from it with
`/usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12`.

---

<div align="center">

<a href="https://github.com/labrat-0"><img src="https://raw.githubusercontent.com/labrat-0/omarchy-drawer/main/.github/ratlabs-footer.svg?v=202611290858" alt="Very little is needed to make a happy life. Marcus Aurelius" width="100%"></a>

<sub>Built by <a href="https://github.com/labrat-0">Mick Donahue</a> at <a href="https://ratlabs.tech">RatLabs</a> · <a href="https://mickdonahue.io">write-ups</a></sub>

</div>
