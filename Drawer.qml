import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One bar icon that opens a menu of the widgets listed in `items`. The listed
// widgets stay mounted in the bar (hidden) so they keep running; picking one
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
  moduleName: "labrat.drawer"
  ipcTarget: "labrat.drawer"

  readonly property var items: listSetting("items")
  // With `auto` on (the default), every non-Omarchy widget joins the drawer
  // too, so a newly installed plugin lands in the menu. `exclude` keeps ids
  // on the bar.
  readonly property bool auto: setting("auto", true) !== false
  readonly property var exclude: listSetting("exclude").map(String)
  // Optional [{ "title": "...", "items": [ids] }]; otherwise sections come
  // from each widget's manifest category.
  readonly property var groups: listSetting("groups")

  property var slotMap: ({})
  property var slotOrder: []
  property var sections: []
  property string revealedId: ""
  property bool revealedWasOpen: false
  property int cursor: -1
  // Fail-safe. The drawer leans on bar internals Omarchy never promised to
  // plugins; if they change, hide nothing and say so instead of stranding
  // widgets out of reach.
  readonly property var requiredSlotProps: ["activeItem", "region", "moduleName", "host"]
  readonly property var requiredHostProps: ["registryMetadata", "firstParty", "registered"]
  property bool healthy: true
  property var missing: []
  property int slotCount: 0

  readonly property var defaultIcons: ({
    "labrat.opacity": "◐",
    "io.github.labrat-0.omafade": "◐",
    "io.github.labrat-0.omaglass": "\u{f0379}",
    "io.github.pjgeutjens.clockwork": "\u{f0150}",
    "labrat.media": "\u{f075a}",
    "com.leafbox.f1": "\u{f11e}",
    "io.github.labrat-0.omasift": "\u{f03d6}",
    "io.github.labrat-0.omaroku": "\u{f0118}",
    "labrat.docker": "\u{f21f}",
    "omarchy.weather": "\u{f0595}",
    "labrat.firmware": "\u{f061a}",
    "io.github.labrat-0.dot-matrice": "dots:0444046764479744676404440"
  })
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

  function sync() {
    var top = root
    while (top && top.parent) top = top.parent
    var found = []
    collectSlots(top, found, 0)
    slotCount = found.length
    if (!checkHealth(found)) {
      for (var k = 0; k < found.length; k++) if (!found[k].visible) found[k].visible = true
      slotMap = ({})
      slotOrder = []
      sections = []
      return
    }
    restoreStrays(found)

    var map = {}
    var order = []
    for (var i = 0; i < found.length; i++) {
      var slot = found[i]
      var id = slot.moduleName
      if (!belongs(slot)) continue
      map[id] = slot
      order.push(id)
      var show = id === revealedId
      if (slot.visible !== show) slot.visible = show
    }
    slotMap = map
    slotOrder = order
    buildSections()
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
      missing: missing,
      slots: slotCount,
      inDrawer: slotOrder.length,
      hidden: hidden
    })
  }

  function belongs(slot) {
    var id = String(slot.moduleName)
    if (id === root.moduleName || exclude.indexOf(id) !== -1) return false
    if (items.indexOf(id) !== -1) return true
    // Custom command/qml modules have no registry entry; leave them alone.
    return auto && !!slot.host && slot.host.registered === true && slot.host.firstParty !== true
  }

  function metaFor(id) {
    var slot = slotMap[id]
    var meta = slot && slot.host && slot.host.registryMetadata ? slot.host.registryMetadata : {}
    var icons = setting("icons", {}) || {}
    return {
      id: id,
      name: meta.displayName || id,
      description: meta.description || "",
      category: meta.category || "Plugins",
      icon: icons[id] || defaultIcons[id] || "\u{f0431}",
      present: !!slot
    }
  }

  function buildSections() {
    var out = []
    var seen = {}
    var i, j, entry
    if (groups.length > 0) {
      for (i = 0; i < groups.length; i++) {
        var ids = groups[i].items || []
        var rows = []
        for (j = 0; j < ids.length; j++) {
          entry = metaFor(String(ids[j]))
          if (!entry.present) continue
          rows.push(entry)
          seen[entry.id] = true
        }
        if (rows.length) out.push({ title: String(groups[i].title || ""), rows: rows })
      }
    }
    var byCat = {}
    var order = []
    for (i = 0; i < slotOrder.length; i++) {
      var id = slotOrder[i]
      if (seen[id]) continue
      entry = metaFor(id)
      if (!entry.present) continue
      if (!byCat[entry.category]) { byCat[entry.category] = []; order.push(entry.category) }
      byCat[entry.category].push(entry)
    }
    order.sort()
    for (i = 0; i < order.length; i++) out.push({ title: order[i], rows: byCat[order[i]] })

    var flat = 0
    for (i = 0; i < out.length; i++) {
      for (j = 0; j < out[i].rows.length; j++) out[i].rows[j].index = flat++
    }
    if (JSON.stringify(out) !== JSON.stringify(sections)) sections = out
  }

  function flatRows() {
    var out = []
    for (var i = 0; i < sections.length; i++) out = out.concat(sections[i].rows)
    return out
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
    sync()
    Qt.callLater(function() {
      if (typeof item.open === "function") item.open()
      else if ("popupOpen" in item) item.popupOpen = true
    })
  }

  function moveCursor(dx, dy) {
    var count = flatRows().length
    if (count === 0) return
    var step = dy !== 0 ? dy * root.gridColumns : dx
    cursor = cursor < 0 ? 0 : Math.max(0, Math.min(count - 1, cursor + step))
  }

  // `omarchy-shell labrat-drawer launch <id>` opens one widget's panel directly.
  IpcHandler {
    target: "labrat-drawer"
    function launch(id: string): void { root.launch(id) }
    function health(): string { root.sync(); return root.healthReport() }
  }

  onItemsChanged: Qt.callLater(sync)
  onGroupsChanged: Qt.callLater(sync)
  onAutoChanged: Qt.callLater(sync)
  onExcludeChanged: Qt.callLater(sync)
  onOpenedChanged: if (opened) { cursor = -1; sync() }
  Component.onCompleted: Qt.callLater(sync)
  Component.onDestruction: {
    for (var id in slotMap) if (slotMap[id]) slotMap[id].visible = true
  }

  // A widget that leaves the drawer (excluded, or auto turned off) must not
  // stay hidden, so restore anything visible=false that no longer belongs.
  function restoreStrays(found) {
    for (var i = 0; i < found.length; i++) {
      var slot = found[i]
      if (!slot.visible && !belongs(slot) && slot.moduleName !== root.moduleName) slot.visible = true
    }
  }

  // Slots are rebuilt whenever the layout changes or a plugin reloads, and a
  // new slot starts visible. The same tick hides a revealed widget again once
  // its panel has opened and closed.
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
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(560))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { root.moveCursor(dx, dy) }
      onActivateRequested: {
        var rows = root.flatRows()
        if (root.cursor >= 0 && root.cursor < rows.length) root.launch(rows[root.cursor].id)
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
            Text {
              textFormat: Text.PlainText
              text: "Plugins"
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body * 1.2
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
            Text {
              textFormat: Text.PlainText
              text: String(root.flatRows().length)
              color: Commons.Color.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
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
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Repeater {
            model: root.sections

            Column {
              id: section
              required property var modelData
              width: column.width
              spacing: Style.space(3)

              Text {
                textFormat: Text.PlainText
                text: section.modelData.title.toUpperCase()
                color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.6)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 1.5
              }

              Grid {
                id: grid
                columns: root.gridColumns
                spacing: Style.space(3)
                width: parent.width
                readonly property real tileWidth: Math.floor((width - spacing * (columns - 1)) / columns)

                Repeater {
                  model: section.modelData.rows

                  Item {
                    id: tile
                    required property var modelData
                    readonly property bool selected: root.cursor === modelData.index
                    readonly property bool hot: selected || tileMouse.containsMouse
                    width: grid.tileWidth
                    height: Math.round(grid.tileWidth * 0.62)

                    Rectangle {
                      id: face
                      anchors.fill: parent
                      radius: Style.cornerRadius
                      color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, tile.hot ? 0.10 : 0.16)
                      border.width: 1
                      // The outline stays faint; on hover the running dots are the highlight.
                      border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.10)
                      clip: true

                    }

                    // While a tile is hovered (or picked with the keys), two comets of lit dots
                    // race around its edge, a lap in 0.7 s. It only draws, and only ticks, while hot.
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
                        onTriggered: { runner.phase = (runner.phase + 0.033 / 0.7) % 1; runner.requestPaint() }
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
                          for (var head = 0; head < 2; head++) {
                            var lag = ((runner.phase + head * 0.5) - u + 1) % 1   // how far behind this comet's head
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

                    // An icon of "dots:" and a square number of digits (25 for 5x5,
                    // 49 for 7x7) is a dot picture, each digit a dot's size from 0
                    // (none) to 9 (full).
                    readonly property bool dotIcon: String(tile.modelData.icon).indexOf("dots:") === 0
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
                      visible: !parent.dotIcon
                      anchors.horizontalCenter: parent.horizontalCenter
                      anchors.top: parent.top
                      anchors.topMargin: Math.round(parent.height * 0.14)
                      textFormat: Text.PlainText
                      text: tile.modelData.icon
                      color: tile.hot ? Commons.Color.accent : Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Math.round(Style.font.body * 1.35)
                      layer.enabled: tile.hot
                      layer.effect: MultiEffect {
                        shadowEnabled: true; shadowColor: Commons.Color.accent
                        shadowBlur: 1.0; shadowHorizontalOffset: 0; shadowVerticalOffset: 0
                      }
                    }

                    Text {
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.bottom: parent.bottom
                      anchors.margins: Style.space(4)
                      anchors.bottomMargin: Math.round(parent.height * 0.10)
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      text: tile.modelData.name
                      elide: Text.ElideRight
                      color: tile.hot ? Commons.Color.popups.text
                        : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.82)
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: tile.hot
                    }

                    MouseArea {
                      id: tileMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.launch(tile.modelData.id)
                    }

                    PanelToolTip {
                      visible: tileMouse.containsMouse && tile.modelData.description !== ""
                      text: String(tile.modelData.description).replace(/[<>&]/g, "")
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
