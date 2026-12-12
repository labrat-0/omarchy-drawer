import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One bar icon that opens a grid of your bar widgets, in the order you drag
// them into. The widgets stay mounted in the bar (hidden) so they keep running; picking one
// reveals its slot next to this icon and opens that widget's own panel, which
// anchors to the real slot. The slot hides again once the panel closes.
//
// The bar hands third-party widgets a sandboxed API with no view of other
// slots, so slots are found through the item tree: every ModuleSlot has
// `moduleName`, `region` and `activeItem`, and a `host` (the WidgetHost it
// borrows from its surface's pool) with `registryMetadata`, `firstParty` and
// `registered`. A slot's host is null while its widget is between slots.
Panel {
  id: root
  moduleName: "io.github.labrat-0.dot-drawer"
  ipcTarget: "dot-drawer"
  // The one handler below answers the whole target.
  manageIpc: false

  readonly property var items: listSetting("items")
  // With `auto` on (the default), every non-Omarchy widget joins the drawer
  // too, so a newly installed plugin lands in the menu. `exclude` keeps ids
  // on the bar.
  readonly property bool auto: setting("auto", true) !== false
  readonly property var exclude: listSetting("exclude").map(String)
  // Tile order, written by the drawer. `groups` is the older sectioned layout,
  // read only to seed the first order.
  readonly property bool ordered: setting("order", null) !== null
  readonly property var order: listSetting("order").map(String)
  readonly property var groups: listSetting("groups")

  // Ids the user has already answered "drawer or bar?" for. A widget that is
  // not here (and not named in `items`) is new: it stays on the bar
  // until the user picks. No `known` key yet means first run: see seedTimer.
  readonly property bool seeded: setting("known", null) !== null
  readonly property var known: listSetting("known").map(String)

  property string rowsKey: ""
  property var slotMap: ({})
  property var hiddenSlots: []
  property var allSlots: ({})
  property var pending: []
  property var onBar: []
  property var announced: ({})
  property var svgIcons: ({})
  property var slotOrder: []
  property var rows: []
  // The tile being dragged and where it would land; -1 when nothing is.
  property int dragFrom: -1
  property int dragTo: -1
  property string revealedId: ""
  property bool revealedWasOpen: false
  // Ticks a revealed widget has sat there without opening anything.
  property int revealedIdle: 0
  property int cursor: -1
  // Fail-safe. The drawer leans on bar internals Omarchy never promised to
  // plugins; if they change, hide nothing and say so instead of stranding
  // widgets out of reach.
  readonly property var requiredSlotProps: ["activeItem", "region", "moduleName", "host"]
  readonly property var requiredHostProps: ["registryMetadata", "firstParty", "registered"]
  property bool healthy: true
  // Whether this widget can save its choices to shell.json at all.
  readonly property bool canSave: !!bar && !!bar.shell && typeof bar.shell.updateEntryInline === "function"
  property var missing: []
  property int slotCount: 0

  // The drawer's own look: JetBrains Mono Nerd Font, whatever the theme font is.
  // Falls back to the theme font where it is not installed.
  readonly property string face: Qt.fontFamilies().indexOf("JetBrainsMono Nerd Font") !== -1
    ? "JetBrainsMono Nerd Font" : Style.font.family
  readonly property int gridColumns: 4

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // shell.json arrays arrive as list-like objects, not JS Arrays.
  function listSetting(name) {
    var list = setting(name, [])
    var out = []
    for (var i = 0; list && i < list.length; i++) out.push(list[i])
    return out
  }

  function isSlot(item) {
    return item && "activeItem" in item && "region" in item && typeof item.moduleName === "string"
  }

  function collectSlots(item, out, depth) {
    if (!item || depth > 40) return
    if (isSlot(item)) { out.push(item); return }
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) collectSlots(kids[i], out, depth + 1)
  }

  Component {
    id: slotVisibilityOverride
    Binding {
      // Release the slot back to the shell's own value or binding.
      property bool hiding: true
      property: "visible"
      value: false
      when: hiding && target !== null
      restoreMode: Binding.RestoreBindingOrValue
    }
  }

  function hideSlots(slots) {
    var active = []
    for (var i = 0; i < hiddenSlots.length; i++) {
      var override = hiddenSlots[i]
      if (slots.indexOf(override.target) !== -1) {
        active.push(override)
      } else {
        override.hiding = false
        override.destroy()
      }
    }
    var targets = active.map(function(override) { return override.target })
    for (var j = 0; j < slots.length; j++) {
      if (targets.indexOf(slots[j]) === -1)
        active.push(slotVisibilityOverride.createObject(root, { target: slots[j] }))
    }
    hiddenSlots = active
  }

  function sync() {
    var top = root
    while (top && top.parent) top = top.parent
    var found = []
    collectSlots(top, found, 0)
    slotCount = found.length
    if (!checkHealth(found)) {
      hideSlots([])
      allSlots = ({})
      slotMap = ({})
      slotOrder = []
      rows = []
      pending = []
      onBar = []
      return
    }
    var map = {}
    var all = {}
    var order = []
    var fresh = []
    var kept = []
    var hide = []
    for (var i = 0; i < found.length; i++) {
      var slot = found[i]
      var id = slot.moduleName
      if (!id) continue
      all[id] = slot
      if (exclude.indexOf(id) !== -1) { if (kept.indexOf(id) === -1) kept.push(id) }
      else if (candidate(slot) && isNew(id) && fresh.indexOf(id) === -1) fresh.push(id)
      if (!belongs(slot)) continue
      map[id] = slot
      order.push(id)
      if (id !== revealedId) hide.push(slot)
    }
    hideSlots(hide)
    // Assigning these fires change signals, so only do it when something moved.
    var moved = !sameSlots(all, allSlots) || order.join() !== slotOrder.join()
    if (moved) {
      allSlots = all
      slotMap = map
      slotOrder = order
    }
    // Icons and names only matter while the menu is open, so when it is closed
    // rebuild them just when the set of plugins or a setting changed.
    var key = [order, kept, fresh, root.order, exclude, items, known].map(function(a) { return a.join() }).join("|")
      + "|" + Object.keys(svgIcons).length + "|" + JSON.stringify(setting("icons", {}))
    if (!opened && !moved && key === rowsKey) return
    rowsKey = key
    if (JSON.stringify(fresh) !== JSON.stringify(pending)) pending = fresh
    var barRows = kept.map(function(k) { return { id: k, name: metaFor(k).name } })
    if (JSON.stringify(barRows) !== JSON.stringify(onBar)) onBar = barRows
    buildRows()
  }

  function sameSlots(a, b) {
    var count = 0
    for (var id in a) { if (a[id] !== b[id]) return false; count++ }
    for (var other in b) count--
    return count === 0
  }

  // Healthy means this bar surface still exposes slots the way the drawer
  // expects: our own slot is findable and every slot carries the properties
  // used below.
  function checkHealth(found) {
    var gone = []
    var self = false
    for (var i = 0; i < found.length; i++) {
      if (found[i].moduleName === root.moduleName) self = true
      noteMissing(found[i], requiredSlotProps, gone)
      if (found[i].host) noteMissing(found[i].host, requiredHostProps, gone)
    }
    if (!self && gone.length === 0) gone.push("ModuleSlot")
    if (JSON.stringify(gone) !== JSON.stringify(missing)) missing = gone
    healthy = gone.length === 0
    return healthy
  }

  function noteMissing(target, names, gone) {
    for (var i = 0; i < names.length; i++) {
      if (!(names[i] in target) && gone.indexOf(names[i]) === -1) gone.push(names[i])
    }
  }

  function healthReport() {
    var hidden = 0
    for (var id in slotMap) if (slotMap[id] && !slotMap[id].visible) hidden++
    return JSON.stringify({
      ok: healthy,
      canSave: canSave,
      missing: missing,
      slots: slotCount,
      inDrawer: slotOrder.length,
      hidden: hidden,
      pending: pending,
      onBar: onBar.map(function(r) { return r.id })
    })
  }

  function belongs(slot) {
    var id = String(slot.moduleName)
    if (id === root.moduleName || exclude.indexOf(id) !== -1) return false
    if (items.indexOf(id) !== -1) return true
    return candidate(slot) && !isNew(id)
  }

  // A widget `auto` would pull in. Custom command/qml modules have no registry
  // entry; leave them alone.
  function candidate(slot) {
    return auto && String(slot.moduleName) !== root.moduleName
      && !!slot.host && slot.host.registered === true && slot.host.firstParty !== true
  }

  function isNew(id) {
    return seeded && known.indexOf(id) === -1 && items.indexOf(id) === -1
  }

  // shell.json values as real JS arrays and objects, safe to write back.
  function plain(value) {
    if (value === null || typeof value !== "object") return value
    var i, out
    if (typeof value.length === "number") {
      out = []
      for (i = 0; i < value.length; i++) out.push(plain(value[i]))
      return out
    }
    out = {}
    for (var key in value) out[key] = plain(value[key])
    return out
  }

  // Merge `values` into this widget's shell.json entry.
  function persist(values) {
    if (!bar || !bar.shell || typeof bar.shell.updateEntryInline !== "function") return
    var entry = plain(settings || {})
    entry.id = moduleName
    for (var key in values) entry[key] = values[key]
    settings = entry
    bar.shell.updateEntryInline(moduleName, entry)
    Qt.callLater(sync)
  }

  function without(list, id) { return list.filter(function(x) { return x !== id }) }
  function including(list, id) { return without(list, id).concat([id]) }

  function moveToDrawer(id) {
    if (!allSlots[id] || id === moduleName) return
    var values = { known: including(known, id), exclude: without(exclude, id) }
    // Newcomers go to the end, so the arrangement never shuffles.
    if (ordered) values.order = including(order, id)
    // Omarchy's own widgets only join when listed.
    var host = allSlots[id].host
    if (host && host.firstParty === true) values.items = including(items.map(String), id)
    persist(values)
  }

  function moveToBar(id) {
    if (!allSlots[id] || id === moduleName) return
    if (revealedId === id) revealedId = ""
    persist({ known: including(known, id), exclude: including(exclude, id), items: without(items.map(String), id) })
  }

  // ------------------------------------------------------------------ icons

  // The bar button a widget draws itself with: a BarIconButton (iconComponent
  // or glyph) or a plain WidgetButton (glyph).
  function findButton(item, depth) {
    if (!item || depth > 8) return null
    if (("iconComponent" in item && "slotSize" in item) || ("hasVisualContent" in item && "labelVisible" in item)) return item
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) {
      var hit = findButton(kids[i], depth + 1)
      if (hit) return hit
    }
    return null
  }

  function buttonFor(id) {
    var slot = allSlots[id]
    return slot ? findButton(slot.activeItem, 0) : null
  }

  // One non-ASCII character: an icon-font glyph or symbol, not a text label.
  function isGlyph(value) {
    var text = String(value || "").trim()
    if (!text) return false
    var code = text.codePointAt(0)
    return code > 0x7f && text.length === (code > 0xffff ? 2 : 1)
  }

  // In order: the user's `icons` override, the icon the widget shows on the
  // bar, an icon.svg in its folder, its initial in dots.
  function iconFor(id, name) {
    var icons = setting("icons", {}) || {}
    if (icons[id]) return picked(String(icons[id]))
    var button = buttonFor(id)
    if (button && button.iconComponent) return { kind: "live", icon: "" }
    if (button && isGlyph(button.text)) return { kind: "glyph", icon: String(button.text).trim() }
    if (svgIcons[id]) return { kind: "svg", icon: svgIcons[id] }
    return picked(monogram(name))
  }

  function picked(icon) {
    return { kind: icon.indexOf("dots:") === 0 ? "dots" : "glyph", icon: icon }
  }

  // 5x5 letters and digits, a row per group.
  readonly property var dotFont: ({
    A: "01110 10001 11111 10001 10001", B: "11110 10001 11110 10001 11110", C: "01111 10000 10000 10000 01111",
    D: "11110 10001 10001 10001 11110", E: "11111 10000 11110 10000 11111", F: "11111 10000 11110 10000 10000",
    G: "01111 10000 10011 10001 01111", H: "10001 10001 11111 10001 10001", I: "11111 00100 00100 00100 11111",
    J: "00111 00010 00010 10010 01100", K: "10010 10100 11000 10100 10010", L: "10000 10000 10000 10000 11111",
    M: "10001 11011 10101 10001 10001", N: "10001 11001 10101 10011 10001", O: "01110 10001 10001 10001 01110",
    P: "11110 10001 11110 10000 10000", Q: "01110 10001 10101 10010 01101", R: "11110 10001 11110 10010 10001",
    S: "01111 10000 01110 00001 11110", T: "11111 00100 00100 00100 00100", U: "10001 10001 10001 10001 01110",
    V: "10001 10001 10001 01010 00100", W: "10001 10001 10101 11011 10001", X: "10001 01010 00100 01010 10001",
    Y: "10001 01010 00100 00100 00100", Z: "11111 00010 00100 01000 11111",
    "0": "01110 10011 10101 11001 01110", "1": "00100 01100 00100 00100 01110", "2": "11110 00001 01110 10000 11111",
    "3": "11110 00001 01110 00001 11110", "4": "10010 10010 11111 00010 00010", "5": "11111 10000 11110 00001 11110",
    "6": "01110 10000 11110 10001 01110", "7": "11111 00010 00100 01000 01000", "8": "01110 10001 01110 10001 01110",
    "9": "01110 10001 01111 00001 01110"
  })

  function monogram(name) {
    var match = String(name).toUpperCase().match(/[A-Z0-9]/)
    var rows = dotFont[match ? match[0] : "P"].replace(/ /g, "")
    return "dots:" + rows.replace(/1/g, "9").replace(/0/g, "2")
  }

  function metaFor(id) {
    var slot = allSlots[id] || slotMap[id]
    var meta = slot && slot.host && slot.host.registryMetadata ? slot.host.registryMetadata : {}
    var name = meta.displayName || id
    var icon = iconFor(id, name)
    return {
      id: id,
      name: name,
      description: meta.description || "",
      category: meta.category || "Plugins",
      iconKind: icon.kind,
      icon: icon.icon,
      present: !!slotMap[id]
    }
  }

  // Saved order first; anything not in it follows. Before there is a saved
  // order, keep what the sectioned drawer showed: `groups`, then by category.
  function sortedIds() {
    var wanted = order.slice()
    var i, j
    if (!ordered) {
      for (i = 0; i < groups.length; i++) {
        var ids = groups[i].items
        for (j = 0; ids && j < ids.length; j++) wanted.push(String(ids[j]))
      }
    }
    var out = []
    for (i = 0; i < wanted.length; i++)
      if (slotMap[wanted[i]] && out.indexOf(wanted[i]) === -1) out.push(wanted[i])
    var rest = slotOrder.filter(function(id, n) { return out.indexOf(id) === -1 && slotOrder.indexOf(id) === n })
    if (!ordered) {
      var category = function(id) { return metaFor(id).category }
      rest.sort(function(a, b) { return category(a).localeCompare(category(b)) })
    }
    return out.concat(rest)
  }

  function buildRows() {
    // Rebuilding would destroy the tile under the mouse.
    if (dragFrom >= 0) return
    var out = sortedIds().map(function(id) { return metaFor(id) })
    if (JSON.stringify(out) !== JSON.stringify(rows)) rows = out
  }

  // Move the tile at `from` to `to` and save. Ids in the saved order that are
  // not loaded right now keep their places.
  function moveTile(from, to) {
    if (from < 0 || to < 0 || from >= rows.length || to >= rows.length || from === to) return
    var next = rows.slice()
    next.splice(to, 0, next.splice(from, 1)[0])
    var queue = next.map(function(r) { return r.id })
    var shown = queue.slice()
    var saved = order.map(function(id) { return shown.indexOf(id) === -1 ? id : queue.shift() })
    rows = next
    persist({ order: saved.concat(queue) })
  }

  // Where tile `index` sits while another is being dragged: the others shift to
  // open a gap at the drop point.
  function shownIndex(index) {
    if (dragFrom < 0) return index
    if (index === dragFrom) return dragTo
    if (dragFrom < dragTo && index > dragFrom && index <= dragTo) return index - 1
    if (dragFrom > dragTo && index >= dragTo && index < dragFrom) return index + 1
    return index
  }

  function widgetOpen(item) {
    return !!item && (item.opened === true || item.popupOpen === true)
  }

  function launch(id) {
    var slot = slotMap[id]
    if (!slot || !slot.activeItem) return
    var item = slot.activeItem
    close()

    // OmaSift opens a fullscreen browser, not an anchored panel.
    if (typeof item.openBrowser === "function") { item.openBrowser(); return }

    revealedId = id
    revealedWasOpen = false
    revealedIdle = 0
    sync()
    // Whatever the plugin offers, in order: open(), a popup flag, toggle(), and
    // last a press on its bar button, the same as clicking its icon.
    Qt.callLater(function() {
      if (typeof item.open === "function") item.open()
      else if ("popupOpen" in item) item.popupOpen = true
      else if (typeof item.toggle === "function") item.toggle()
      else {
        var button = findButton(item, 0)
        if (button && typeof button.triggerPress === "function") button.triggerPress(Qt.LeftButton)
      }
    })
  }

  function moveCursor(dx, dy) {
    var count = rows.length
    if (count === 0) return
    var step = dy !== 0 ? dy * root.gridColumns : dx
    cursor = cursor < 0 ? 0 : Math.max(0, Math.min(count - 1, cursor + step))
  }

  // Plugins that ship an icon.svg beside their manifest.
  Process {
    id: svgScan
    running: true
    // Absolute paths and a deadline: a stuck filesystem must not leave it running.
    command: ["/usr/bin/timeout", "--kill-after=2", "5", "/usr/bin/find", "-L", Quickshell.env("HOME") + "/.config/omarchy/plugins",
      "-mindepth", "2", "-maxdepth", "2", "-name", "icon.svg", "-type", "f"]
    stdout: StdioCollector {
      onStreamFinished: {
        var found = {}
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
          var parts = lines[i].split("/")
          if (parts.length > 1) found[parts[parts.length - 2]] = "file://" + lines[i].split("/").map(encodeURIComponent).join("/")
        }
        root.svgIcons = found
      }
    }
  }

  // First run: everything already installed counts as answered, and today's
  // layout becomes the saved order. Waits for the bar to finish loading so a
  // slow plugin is not mistaken for a new one.
  Timer {
    id: seedTimer
    interval: 8000
    running: !root.seeded || !root.ordered
    onTriggered: {
      root.sync()
      if (!root.healthy) return
      var values = {}
      if (!root.seeded) {
        var ids = []
        for (var id in root.allSlots) if (root.candidate(root.allSlots[id]) || root.exclude.indexOf(id) !== -1) ids.push(id)
        values.known = ids.sort()
      }
      if (!root.ordered) values.order = root.sortedIds()
      if (Object.keys(values).length) root.persist(values)
    }
  }

  // A new plugin opens the drawer once, on the focused monitor, to ask where it
  // should live. The short wait lets the bar settle after an install.
  onPendingChanged: if (pending.length) askTimer.restart()
  Timer {
    id: askTimer
    interval: 1500
    onTriggered: {
      var monitor = Hyprland.focusedMonitor
      if (monitor && root.Screen.name !== monitor.name) return
      var unasked = root.pending.filter(function(id) { return !root.announced[id] })
      if (!unasked.length) return
      for (var i = 0; i < unasked.length; i++) root.announced[unasked[i]] = true
      root.open()
    }
  }

  function carry(step) {
    var to = cursor + step
    if (cursor < 0 || to < 0 || to >= rows.length) return
    moveTile(cursor, to)
    cursor = to
  }

  // `omarchy-shell dot-drawer launch <id>` opens one widget's panel directly.
  // ShellIpc, so with a drawer on every monitor only one of them answers.
  ShellIpc {
    target: "dot-drawer"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function launch(id: string): void { root.launch(id) }
    function toDrawer(id: string): void { root.sync(); root.moveToDrawer(id) }
    function toBar(id: string): void { root.sync(); root.moveToBar(id) }
    // Positions count from 1.
    function move(id: string, position: int): void {
      root.sync()
      var from = root.rows.map(function(r) { return r.id }).indexOf(id)
      root.moveTile(from, Math.max(0, Math.min(root.rows.length - 1, position - 1)))
    }
    function health(): string { root.sync(); return root.healthReport() }
  }

  onItemsChanged: Qt.callLater(sync)
  onGroupsChanged: Qt.callLater(sync)
  onOrderChanged: Qt.callLater(sync)
  onAutoChanged: Qt.callLater(sync)
  onExcludeChanged: Qt.callLater(sync)
  onKnownChanged: Qt.callLater(sync)
  onOpenedChanged: if (!opened) { dragFrom = -1; dragTo = -1 } else { cursor = -1; svgScan.running = true; sync() }
  Component.onCompleted: Qt.callLater(sync)
  Component.onDestruction: hideSlots([])

  // Slots are rebuilt whenever the layout changes or a plugin reloads.
  // The same tick hides a revealed widget again after its panel closes.
  Timer {
    interval: 400
    running: true
    repeat: true
    onTriggered: {
      if (root.revealedId) {
        var slot = root.slotMap[root.revealedId]
        var isOpen = slot && root.widgetOpen(slot.activeItem)
        if (isOpen) root.revealedWasOpen = true
        else if (root.revealedWasOpen || !slot) root.revealedId = ""
        // Some widgets have no panel (a record button, say). Leave the icon
        // out long enough to click, then tuck it back in.
        else if (!slot.hovered && ++root.revealedIdle >= 20) root.revealedId = ""
      }
      root.sync()
    }
  }

  // A dresser made of dots: three drawer fronts, each a row of small dots with a
  // bigger handle dot in the middle. Used for the bar button and the panel header.
  component DotDresser: Item {
    id: dresser
    property color ink: "white"
    property real size: Style.space(17)
    implicitWidth: size; implicitHeight: size
    Canvas {
      anchors.centerIn: parent
      // Painted at the screen's real resolution, then shown at logical size, so it stays sharp.
      readonly property real ratio: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
      width: Math.round(dresser.size * ratio); height: width
      scale: 1 / ratio
      readonly property color ink: dresser.ink
      onInkChanged: requestPaint()
      onWidthChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d"), s = width
        ctx.reset()
        ctx.fillStyle = ink
        var rows = [0.2, 0.5, 0.8], small = s * 0.05, handle = s * 0.095
        for (var r = 0; r < rows.length; r++) {
          for (var i = 0; i < 7; i++) {
            ctx.beginPath()
            ctx.arc(s * (0.1 + i * 0.8 / 6), s * rows[r], i === 3 ? handle : small, 0, 2 * Math.PI)
            ctx.fill()
          }
        }
      }
    }
  }
  Component {
    id: dotDrawerIcon
    DotDresser { ink: button.active ? button.activeColor : button.foreground }
  }

  component Pill: Rectangle {
    id: pill
    property string label: ""
    signal clicked()
    implicitWidth: pillText.implicitWidth + Style.space(16)
    implicitHeight: Math.max(pillText.implicitHeight, Style.font.caption) + Style.space(8)
    radius: Style.cornerRadius
    color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, 0.3)
    border.width: 1
    border.color: pillMouse.containsMouse ? Commons.Color.accent
      : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.25)
    DotText {
      id: pillText
      anchors.centerIn: parent
      text: pill.label
      ink: pillMouse.containsMouse ? Commons.Color.accent : Commons.Color.popups.text
      cell: 3
      fallbackFamily: root.face
    }
    MouseArea {
      id: pillMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: pill.clicked()
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // A dresser made of dots: three drawer fronts, each a row of small dots with
    // a bigger handle dot in the middle. (A warning glyph if the drawer is off.)
    text: root.healthy ? "" : "\u{f0026}"
    iconComponent: root.healthy ? dotDrawerIcon : null
    active: root.opened || !root.healthy
    slotSize: Style.bar.statusSlot
    fontSize: Style.font.caption
    tooltipText: !root.healthy ? "Drawer needs an update: Omarchy changed " + root.missing.join(", ")
      : (root.opened ? "" : "Plugins")
    onPressed: root.toggle()
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(470))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(560))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { root.moveCursor(dx, dy) }
      // Ctrl+arrows carry the selected tile with them.
      reorderable: true
      reorderableSideways: true
      onReorderRequested: function(dy) { root.carry(dy * root.gridColumns) }
      onReorderSidewaysRequested: function(dx) { root.carry(dx) }
      onActivateRequested: {
        if (root.cursor >= 0 && root.cursor < root.rows.length) root.launch(root.rows[root.cursor].id)
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      // Curtains of light behind the grid. The shader only runs while the
      // drawer is open; closed, it costs nothing.
      Aurora {
        anchors.fill: parent
        anchors.margins: -Style.space(6)
        running: root.opened
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(6)

          Row {
            spacing: Style.space(10)
            DotDresser {
              ink: Commons.Color.accent
              size: Math.round(Style.font.body * 1.3)
              anchors.verticalCenter: parent.verticalCenter
              layer.enabled: true
              layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: Commons.Color.accent
                shadowBlur: 0.8; shadowHorizontalOffset: 0; shadowVerticalOffset: 0
              }
            }
            DotText {
              text: "Plugins"
              ink: Commons.Color.popups.text
              cell: 4
              fallbackFamily: root.face
              fallbackSize: Style.font.body * 1.2
              anchors.verticalCenter: parent.verticalCenter
            }
            DotText {
              text: String(root.rows.length)
              cell: 3
              ink: Commons.Color.muted
              fallbackFamily: root.face
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Text {
            visible: !root.healthy
            width: column.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: "The drawer is switched off because Omarchy changed the bar internals it relies on ("
              + root.missing.join(", ") + "). Your plugins are back on the bar. Update the drawer to fix it."
            color: Commons.Color.urgent
            font.family: root.face
            font.pixelSize: Style.font.body
          }

          // New plugins waiting for an answer.
          Repeater {
            model: root.pending

            Rectangle {
              id: card
              required property var modelData
              width: column.width
              height: ask.implicitHeight + Style.space(16)
              radius: Style.cornerRadius
              color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, 0.35)
              border.width: 1
              border.color: Commons.Color.accent

              Column {
                id: ask
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.space(8)
                spacing: Style.space(6)
                DotText {
                  text: "New plugin: " + root.metaFor(card.modelData).name
                  maxWidth: parent.width
                  ink: Commons.Color.popups.text
                  cell: 3
                  fallbackFamily: root.face
                  fallbackSize: Style.font.body
                }
                Row {
                  spacing: Style.space(6)
                  Pill { label: "Put in drawer"; onClicked: root.moveToDrawer(card.modelData) }
                  Pill { label: "Keep on bar"; onClicked: root.moveToBar(card.modelData) }
                }
              }
            }
          }

          Item {
            id: grid
            width: column.width
            readonly property real gap: Style.space(3)
            readonly property real tileWidth: Math.floor((width - gap * (root.gridColumns - 1)) / root.gridColumns)
            readonly property real tileHeight: Math.round(tileWidth * 0.62)
            readonly property int rowCount: Math.ceil(root.rows.length / root.gridColumns)
            implicitHeight: rowCount > 0 ? rowCount * (tileHeight + gap) - gap : 0

            function cellX(i) { return (i % root.gridColumns) * (tileWidth + gap) }
            function cellY(i) { return Math.floor(i / root.gridColumns) * (tileHeight + gap) }
            // The cell under a point, clamped to the tiles that exist.
            function cellAt(x, y) {
              var col = Math.max(0, Math.min(root.gridColumns - 1, Math.floor(x / (tileWidth + gap))))
              var row = Math.max(0, Math.min(rowCount - 1, Math.floor(y / (tileHeight + gap))))
              return Math.min(root.rows.length - 1, row * root.gridColumns + col)
            }

            Repeater {
              model: root.rows

                  Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool dragged: root.dragFrom === index
                    readonly property bool selected: root.cursor === index
                    readonly property bool hot: dragged || (root.dragFrom < 0 && (selected || tileMouse.containsMouse))
                    property real dragX: 0
                    property real dragY: 0
                    x: dragged ? dragX : grid.cellX(root.shownIndex(index))
                    y: dragged ? dragY : grid.cellY(root.shownIndex(index))
                    z: dragged ? 1 : 0
                    width: grid.tileWidth
                    height: grid.tileHeight
                    Behavior on x { enabled: root.dragFrom >= 0 && !tile.dragged; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: root.dragFrom >= 0 && !tile.dragged; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    Rectangle {
                      id: face
                      anchors.fill: parent
                      radius: Style.cornerRadius
                      color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, tile.dragged ? 0.85 : (tile.hot ? 0.10 : 0.16))
                      border.width: 1
                      // The outline stays faint; on hover the running dots are the highlight.
                      border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.10)
                      clip: true

                    }

                    // While a tile is hovered (or picked with the keys), three comets of lit dots
                    // race around its edge, a lap in 1 s. It only draws, and only ticks, while hot.
                    Canvas {
                      id: runner
                      visible: tile.hot
                      readonly property real ratio: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
                      x: 0; y: 0
                      width: Math.round(tile.width * ratio); height: Math.round(tile.height * ratio)
                      scale: 1 / ratio
                      transformOrigin: Item.TopLeft
                      property real phase: 0
                      Timer {
                        interval: 33; repeat: true; running: tile.hot && runner.visible
                        onRunningChanged: if (!running) runner.phase = 0
                        onTriggered: { runner.phase = (runner.phase + 0.033 / 1.0) % 1; runner.requestPaint() }
                      }
                      onPaint: {
                        var ctx = getContext("2d"), r = ratio, w = width, h = height
                        ctx.reset()
                        var inset = 1 * r, pitch = 5 * r, dot = 1.9 * r
                        var W = w - 2 * inset, H = h - 2 * inset, per = 2 * (W + H)
                        var n = Math.max(8, Math.floor(per / pitch))
                        var c = Commons.Color.accent
                        for (var k = 0; k < n; k++) {
                          var u = k / n, d = u * per, px, py
                          if (d < W) { px = inset + d; py = inset }
                          else if (d < W + H) { px = inset + W; py = inset + d - W }
                          else if (d < 2 * W + H) { px = inset + W - (d - W - H); py = inset + H }
                          else { px = inset; py = inset + H - (d - 2 * W - H) }
                          var a = 0
                          for (var head = 0; head < 3; head++) {
                            var lag = ((runner.phase + head / 3) - u + 1) % 1   // how far behind this comet's head
                            if (lag < 0.16) a = Math.max(a, 1 - lag / 0.16)
                          }
                          if (a <= 0.02) continue
                          // The head runs white-hot, the tail fades into the accent color.
                          var wmix = a * a * 0.85
                          ctx.fillStyle = Qt.rgba(c.r + (1 - c.r) * wmix, c.g + (1 - c.g) * wmix, c.b + (1 - c.b) * wmix, Math.min(1, a * 1.15))
                          ctx.beginPath()
                          ctx.arc(px, py, dot * (0.7 + 0.6 * a), 0, 2 * Math.PI)
                          ctx.fill()
                        }
                      }
                    }

                    readonly property real iconBox: Math.round(Style.font.body * 1.35)
                    readonly property real iconTop: Math.round(height * 0.14)

                    // The widget's own bar icon, drawn again here. Only loaded
                    // while the drawer is open.
                    BarIconContent {
                      visible: tile.modelData.iconKind === "live"
                      anchors.horizontalCenter: parent.horizontalCenter
                      y: tile.iconTop + (tile.iconBox - height) / 2
                      width: Style.bar.iconCanvas; height: width
                      scale: tile.iconBox / Style.bar.iconCanvas
                      readonly property var source: visible && root.opened ? root.buttonFor(tile.modelData.id) : null
                      sourceComponent: source && source.iconComponent ? source.iconComponent : null
                    }

                    Image {
                      visible: tile.modelData.iconKind === "svg"
                      anchors.horizontalCenter: parent.horizontalCenter
                      y: tile.iconTop
                      width: tile.iconBox; height: width
                      source: visible ? tile.modelData.icon : ""
                      sourceSize: Qt.size(width * 2, height * 2)
                      fillMode: Image.PreserveAspectFit
                    }

                    // An icon of "dots:" and a square number of digits (25 for 5x5,
                    // 49 for 7x7) is a dot picture, each digit a dot's size from 0
                    // (none) to 9 (full).
                    readonly property bool dotIcon: tile.modelData.iconKind === "dots"
                    readonly property int dotSide: dotIcon ? Math.round(Math.sqrt(String(tile.modelData.icon).length - 5)) : 0
                    Canvas {
                      visible: parent.dotIcon
                      anchors.horizontalCenter: parent.horizontalCenter
                      anchors.top: parent.top
                      anchors.topMargin: Math.round(parent.height * 0.14)
                      // Painted at the screen's real resolution, then shown at logical size.
                      readonly property real ratio: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
                      width: Math.round(Style.font.body * 1.35 * ratio); height: width
                      scale: 1 / ratio
                      transformOrigin: Item.Top
                      readonly property int side: parent.dotSide
                      readonly property string icon: String(tile.modelData.icon)
                      readonly property color ink: tile.hot ? Commons.Color.accent : Commons.Color.popups.text
                      onInkChanged: requestPaint()
                      onIconChanged: requestPaint()
                      onPaint: {
                        var ctx = getContext("2d"), n = Math.max(1, side), cell = width / n
                        ctx.reset()
                        ctx.fillStyle = ink
                        for (var i = 0; i < n * n; i++) {
                          var r = cell * 0.5 * Number(icon.charAt(5 + i) || 0) / 9
                          if (r <= 0) continue
                          ctx.beginPath()
                          ctx.arc((i % n + 0.5) * cell, (Math.floor(i / n) + 0.5) * cell, r, 0, 2 * Math.PI)
                          ctx.fill()
                        }
                      }
                    }

                    Text {
                      id: glyph
                      visible: tile.modelData.iconKind === "glyph"
                      anchors.horizontalCenter: parent.horizontalCenter
                      anchors.top: parent.top
                      anchors.topMargin: Math.round(parent.height * 0.14)
                      textFormat: Text.PlainText
                      text: tile.modelData.icon
                      color: tile.hot ? Commons.Color.accent : Commons.Color.popups.text
                      font.family: root.face
                      font.pixelSize: Math.round(Style.font.body * 1.35)
                      layer.enabled: tile.hot
                      layer.effect: MultiEffect {
                        shadowEnabled: true; shadowColor: Commons.Color.accent
                        shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0
                      }
                    }

                    DotText {
                      anchors.horizontalCenter: parent.horizontalCenter
                      anchors.bottom: parent.bottom
                      anchors.bottomMargin: Math.round(parent.height * 0.14)
                      text: tile.modelData.name
                      cell: 3
                      maxWidth: parent.width - Style.space(6)
                      ink: tile.hot ? Commons.Color.popups.text
                        : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 1.0)
                      fallbackFamily: root.face
                    }

                    MouseArea {
                      id: tileMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: root.dragFrom >= 0 ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                      acceptedButtons: Qt.LeftButton | Qt.RightButton
                      // Or the scroll area takes the drag for itself.
                      preventStealing: true
                      property point grab
                      property bool moved: false
                      onPressed: function(mouse) { grab = Qt.point(mouse.x, mouse.y); moved = false }
                      onPositionChanged: function(mouse) {
                        if (!(pressedButtons & Qt.LeftButton)) return
                        // A few pixels of slack, so a shaky click still launches.
                        if (!moved && Math.abs(mouse.x - grab.x) + Math.abs(mouse.y - grab.y) < Style.space(8)) return
                        var at = mapToItem(grid, mouse.x, mouse.y)
                        tile.dragX = at.x - grab.x
                        tile.dragY = at.y - grab.y
                        if (!moved) { moved = true; root.cursor = -1; root.dragTo = tile.index; root.dragFrom = tile.index }
                        root.dragTo = grid.cellAt(tile.dragX + tile.width / 2, tile.dragY + tile.height / 2)
                      }
                      onReleased: {
                        if (root.dragFrom < 0) return
                        var from = root.dragFrom, to = root.dragTo
                        root.dragFrom = -1
                        root.dragTo = -1
                        // Later, because saving rebuilds the tiles, this one included.
                        Qt.callLater(root.moveTile, from, to)
                      }
                      onCanceled: { root.dragFrom = -1; root.dragTo = -1 }
                      onClicked: function(mouse) {
                        if (moved) return
                        if (mouse.button === Qt.RightButton) root.moveToBar(tile.modelData.id)
                        else root.launch(tile.modelData.id)
                      }
                    }

                    PanelToolTip {
                      fontFamily: root.face
                      // Just under the tile, as wide as it needs but not wider than the panel.
                      x: Math.max(-tile.x, Math.min(0, grid.width - tile.x - implicitWidth))
                      y: tile.height + Style.space(3)
                      width: Math.min(implicitWidth, grid.width)
                      visible: tileMouse.containsMouse && root.dragFrom < 0
                      text: (String(tile.modelData.description).replace(/[<>&]/g, "") + "\nDrag to sort · right-click: move to bar").trim()
                    }
                  }
            }
          }

          Column {
            visible: root.onBar.length > 0
            width: column.width
            spacing: Style.space(3)
            DotText {
              text: "On the bar \u00b7 click to move in"
              cell: 3
              ink: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.6)
              fallbackFamily: root.face
            }
            Flow {
              width: parent.width
              spacing: Style.space(4)
              Repeater {
                model: root.onBar
                Pill {
                  required property var modelData
                  label: modelData.name
                  onClicked: root.moveToDrawer(modelData.id)
                }
              }
            }
          }
        }
      }
    }
  }
}
