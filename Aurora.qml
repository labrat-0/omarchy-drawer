import QtQuick
import qs.Commons

// Dot-field backdrop, the same look as the mickdonahue.io background: a fine
// grid of soft monochrome dots with three slow waves passing through it.
// (Kept under the name Aurora so the panels that use it need no change.)
// It only animates while `running` is true (bind it to the panel's open state).
ShaderEffect {
  id: field
  property bool running: true
  property real intensity: 1.0
  property real time: 0
  property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
  // One monochrome dot colour: near-white, the theme's text colour drained of colour.
  property color tint: Qt.hsla(0, 0, Math.max(0.85, Color.foreground.hslLightness), 1)

  visible: running
  fragmentShader: Qt.resolvedUrl("shaders/aurora.frag.qsb")
  NumberAnimation on time {
    running: field.visible
    from: 0; to: 3600; duration: 3600000
    loops: Animation.Infinite
  }
}
