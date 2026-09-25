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
```

## Caveat

Omarchy gives plugins no API over other bar slots, so the drawer finds them
through the QML item tree (`activeItem`, `region`, `moduleName`,
`registryMetadata`, `firstParty`). An Omarchy release that renames those will
make hidden widgets reappear or the menu come up empty.

Install: symlink this checkout to `~/.config/omarchy/plugins/labrat.drawer`.
Edits through the symlink don't hot-reload; run `omarchy restart shell`.
