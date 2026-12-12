<div align="center">

<a href="https://ratlabs.tech"><img src="https://raw.githubusercontent.com/labrat-0/omarchy-dot-drawer/main/.github/ratlabs-banner.png?v=202612111200" alt="RatLabs · Dot Drawer" width="100%"></a>

![qml](https://img.shields.io/badge/qml-quickshell-24283b?style=for-the-badge&labelColor=1a1b26&color=24283b&logo=qt&logoColor=7aa2f7)
![omarchy](https://img.shields.io/badge/omarchy-bar_plugin-24283b?style=for-the-badge&labelColor=1a1b26&color=24283b)
[![ratlabs](https://img.shields.io/badge/ratlabs-lab-24283b?style=for-the-badge&labelColor=1a1b26&color=24283b)](https://ratlabs.tech)

</div>

# Dot Drawer

**One bar icon for all your other bar plugins.**

Every plugin you install adds another icon to the Omarchy bar. The drawer puts them behind one
icon (a dresser made of dots, in the same dot-matrix style as the rest of the RatLabs plugins) and opens them as a four-column grid you sort by dragging. Each tile
is that plugin's own icon, and picking one opens its own panel.

<p align="center"><img src="assets/demo.gif" alt="Opening the drawer, dragging a tile to the front, installing a plugin, choosing Put in drawer, and sorting it" width="640"></p>

<p align="center"><img src="assets/bar-before-after.png" alt="The bar with 15 plugin icons, then the same bar with one drawer icon" width="760"></p>

- **Drag to sort.** The other tiles slide aside to make room, and the order is saved. Ctrl+arrows
  move the selected tile from the keyboard.
- **It asks about new plugins.** Install or write a plugin and the drawer opens with
  **Put in drawer** or **Keep on bar**. Until you answer, the plugin stays on the bar. You are
  asked once per plugin.
- **Every tile has its own icon.** No generic puzzle piece. See [Tile icons](#tile-icons).
- **Dot-matrix lettering.** Names, buttons and headings are drawn as dots in a small built-in
  alphabet (`DotFont.js`, `DotText.qml`), the same style as the rest of the RatLabs plugins. A name
  with a character the alphabet lacks falls back to the normal font, so nothing comes out garbled.
- **Always compact.** One flat grid, no category headings, four columns.
- **Easy to undo.** Right-click a tile to move it back to the bar. Plugins kept on the bar are
  listed at the bottom of the menu; click one to move it in.
- **Plugins keep running.** A plugin in the drawer only has its bar icon hidden.
- **Opens the way the plugin expects.** The drawer calls the plugin's own `open()`, its popup flag,
  or `toggle()`, and for a plugin that only reacts to a click it presses the plugin's bar button.

<p align="center"><img src="assets/new-plugin-card.png" alt="The drawer asking whether the new plugin Hello World goes in the drawer or stays on the bar" width="420"></p>

Needs Omarchy 4.5 or later. No other dependencies.

## Install

```bash
omarchy plugin add https://github.com/labrat-0/omarchy-dot-drawer.git --enable
```

The drawer takes the first free spot on the right of the bar. Drag it wherever you like with the
bar editor. On first run it waits a few seconds for the bar to finish loading, then treats every
plugin you already have as answered and moves them into the drawer, in their current order. Only
plugins installed after that are asked about.

Optional: install the two hooks that warn you after an Omarchy update if it changed something the
drawer relies on (see [Surviving Omarchy updates](#surviving-omarchy-updates)):

```bash
cd ~/.config/omarchy/plugins/io.github.labrat-0.dot-drawer
omarchy hook install post-update hooks/dot-drawer-post-update.hook
omarchy hook install post-boot hooks/dot-drawer-post-boot.hook
```

## Remove

```bash
omarchy plugin remove io.github.labrat-0.dot-drawer
rm -f ~/.config/omarchy/hooks/post-update.d/dot-drawer-post-update.hook \
      ~/.config/omarchy/hooks/post-boot.d/dot-drawer-post-boot.hook
```

Every plugin icon comes back to the bar as soon as the drawer is disabled or removed. Nothing else
is left behind: the drawer's settings live on its own entry in `shell.json` and go with it.

## Tile icons

No setup is needed. Each tile uses the first of these it finds:

1. your `icons` override in `shell.json`;
2. **the icon the plugin draws on the bar** (a glyph or a custom drawing), copied live;
3. an `icon.svg` in the plugin's folder;
4. the plugin's initial, drawn in dots.

**Plugin authors:** if your bar widget draws an icon with Omarchy's standard `BarIconButton`, the
drawer shows it as is. If your widget shows text instead of an icon (a timer, a label), ship an
`icon.svg` in the plugin folder so it gets a proper tile.

Override one yourself with a glyph, or a dot picture (`"dots:"` plus 25 or 49 digits, 0 for no dot
to 9 for a full one):

```json
"icons": { "labrat.tray": "󰱬", "some.plugin": "dots:0444046764479744676404440" }
```

## Settings

On the `io.github.labrat-0.dot-drawer` entry in `~/.config/omarchy/shell.json`. The drawer writes `known` and
`order` itself; the rest are yours.

| Key | Meaning |
|---|---|
| `auto` | `true` (default): offer every non-Omarchy plugin to the drawer. `false`: only `items`. |
| `exclude` | Plugin ids that always stay on the bar. |
| `items` | Extra ids to include, such as Omarchy's own `omarchy.weather`. |
| `icons` | `{ "<id>": "<glyph or dots:...>" }` overrides for tile icons. |
| `order` | Tile order. Written when you drag. |
| `known` | Ids you have already answered for. Written by the drawer. |

Hotkey: the drawer has none by default. Bind one to `omarchy-shell dot-drawer toggle` in
`~/.config/hypr/bindings.lua`.

## IPC

```
omarchy-shell dot-drawer toggle|open|close
omarchy-shell dot-drawer launch <plugin-id>
omarchy-shell dot-drawer toDrawer|toBar <plugin-id>
omarchy-shell dot-drawer move <plugin-id> <position>
omarchy-shell dot-drawer health      # {"ok":true,"missing":[],"slots":..,"inDrawer":..,"hidden":..}
```

## What it touches

Plugins run unsandboxed, so here is everything this one does:

- **Writes:** only its own entry in `shell.json` (`known`, `order`, `exclude`, `items`), through
  Omarchy's `updateEntryInline`. It does not write files by path.
- **Reads:** the bar's widgets (to hide, reveal and copy icons), plugin folders under
  `~/.config/omarchy/plugins` for `icon.svg` files (one `find` with a 5 second deadline), and
  optionally `$XDG_RUNTIME_DIR/dot-matrice-color` to tint its dot backdrop to match the Dot Matrice
  theme.
- **Runs:** `/usr/bin/find` through `/usr/bin/timeout`, and the optional update check below
  (`notify-send`). Nothing is passed through a shell, and no values are pasted into commands.
- **Network:** none. It needs no elevated privileges, runs no services, installs nothing, and
  ships no compiled programs.
- **Hides other plugins' icons by design.** That is what a drawer does, so it happens when you
  install it. Remove it and they return.

## Surviving Omarchy updates

Omarchy gives plugins no API over other bar slots, so the drawer finds them through the QML item
tree (`activeItem`, `region`, `moduleName`, `registryMetadata`, `firstParty`, `registered`).
Nothing guarantees those survive a release, so the drawer is built to break safely and loudly:

- **Fail-safe.** On every sync it checks that its own slot is findable and every slot still has
  those properties. If not, it hides nothing, puts every plugin back on the bar, turns its icon into
  a red warning, and the menu names what changed.
- **`bin/drawer-check`** checks Omarchy's shell source (`--static`), the running drawer
  (`--runtime`), or both, and sends a desktop notification on a problem.
- **Hooks** in `hooks/` are thin wrappers around that checker: `post-update` runs the source check
  during `omarchy update`, and `post-boot` runs both once the new shell is up.

Edits to a checkout don't hot-reload; run `omarchy restart shell`.

## Tested

On Omarchy 4.6.1: all 16 plugins here open from their tiles; the new-plugin card and its two
buttons, right-click, and the "On the bar" list by real mouse clicks; dragging across 39 tiles;
Ctrl+arrow reordering; the order surviving a restart; a fresh install with no settings; disabling
the drawer returning every icon to the bar; the bar at the top, left and bottom; and the update
checker. Cost: the drawer polls the bar every 0.4 s at about 1 ms, nothing animates while it is
closed, and 60 open and close cycles left the shell's memory flat. Known limits: dragging does not
auto-scroll, so a very long list needs the tile moved in steps, and I have not tried it with more
than one monitor.

## Credits

The dot field (`Aurora.qml`, `shaders/aurora.frag`) is a port of the
[mickdonahue.io](https://mickdonahue.io) background (its `js/fx.js` dot grid), by the same author.
`shaders/aurora.frag.qsb` is compiled from it; see [`shaders/BUILD.md`](shaders/BUILD.md) for the
exact command, and run `tools/check-shader.sh` to rebuild and compare it byte for byte.

The dot-matrix alphabet in `DotFont.js` is original work for this plugin, under the same MIT license.

## License

[MIT](LICENSE)

---

<div align="center">

<a href="https://github.com/labrat-0"><img src="https://raw.githubusercontent.com/labrat-0/omarchy-dot-drawer/main/.github/ratlabs-footer.svg?v=202611290858" alt="Very little is needed to make a happy life. Marcus Aurelius" width="100%"></a>

<sub>Built by <a href="https://github.com/labrat-0">Mick Donahue</a> at <a href="https://ratlabs.tech">RatLabs</a> · <a href="https://mickdonahue.io">write-ups</a></sub>

</div>
