# Plugin drawer (`labrat.drawer`)

An Omarchy bar widget: one grid icon that opens a menu of your bar plugins,
organized into sections. Picking one opens that plugin's own panel.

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
