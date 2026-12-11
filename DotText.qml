import QtQuick
import qs.Commons
import "DotFont.js" as DotFont

// Text drawn as a fine-grain dot matrix: one round dot per lit cell of a small
// bitmap alphabet (DotFont.js), at a whole number of device pixels per cell so
// it stays sharp. Capitals only. A character the alphabet lacks falls back to a
// normal font for the whole string, so no name ever comes out garbled.
Item {
  id: root
  property string text: ""
  property color ink: Commons.Color.popups.text
  // Device pixels from one dot to the next. 2 is fine grain; 3 suits headings.
  property int cell: 2
  // Logical pixels; longer text is cut and ends in "..". 0 means no limit.
  property real maxWidth: 0
  property string fallbackFamily: Style.font.family
  property real fallbackSize: Style.font.caption

  readonly property real ratio: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
  readonly property var laid: DotFont.layout(text, maxWidth > 0 ? Math.floor(maxWidth * ratio / cell) : 0)

  implicitWidth: laid ? laid.cols * cell / ratio : fallback.implicitWidth
  implicitHeight: laid ? DotFont.ROWS * cell / ratio : fallback.implicitHeight

  Canvas {
    id: canvas
    visible: !!root.laid
    // Painted at the screen's real resolution, then shown at logical size.
    width: root.laid ? Math.max(1, root.laid.cols * root.cell) : 1
    height: DotFont.ROWS * root.cell
    scale: 1 / root.ratio
    transformOrigin: Item.TopLeft
    readonly property var cells: root.laid ? root.laid.cells : []
    readonly property color ink: root.ink
    onCellsChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      ctx.fillStyle = ink
      var pitch = root.cell, radius = pitch * 0.46
      for (var i = 0; i < cells.length; i++) {
        ctx.beginPath()
        ctx.arc((cells[i][0] + 0.5) * pitch, (cells[i][1] + 0.5) * pitch, radius, 0, 2 * Math.PI)
        ctx.fill()
      }
    }
  }

  Text {
    id: fallback
    visible: !root.laid
    width: root.maxWidth > 0 ? root.maxWidth : implicitWidth
    textFormat: Text.PlainText
    text: root.text
    elide: Text.ElideRight
    color: root.ink
    font.family: root.fallbackFamily
    font.pixelSize: root.fallbackSize
  }
}
