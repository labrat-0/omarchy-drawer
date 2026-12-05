import QtQuick
import qs.Commons

// Aurora backdrop: slow curtains of light in the theme's accent colours.
// Shader adapted from Flowtunes (https://github.com/omacom/flowtunes), MIT
// License, Copyright (c) 2026 David Heinemeier Hansson; see shaders/aurora.frag.
// It only animates while `running` is true (bind it to the panel's open state).
ShaderEffect {
  id: aurora
  property bool running: true
  property real intensity: 0.5
  property real time: 0

  // The accent with its hue turned a little either way, kept saturated so a
  // grey accent still glows (Flowtunes uses cyan, accent and magenta).
  function hueShift(c, turn) {
    var h = c.hslHue < 0 ? 0.62 : c.hslHue
    return Qt.hsla((h + turn + 1) % 1, Math.max(0.55, c.hslSaturation), Math.min(0.68, Math.max(0.5, c.hslLightness)), 1)
  }
  property color colorA: hueShift(Color.accent, -0.16)
  property color colorB: hueShift(Color.accent, 0)
  property color colorC: hueShift(Color.accent, 0.14)
  readonly property real aspect: width / Math.max(1, height)

  visible: running
  fragmentShader: Qt.resolvedUrl("shaders/aurora.frag.qsb")
  NumberAnimation on time {
    running: aurora.visible
    from: 0; to: 3600; duration: 9000000
    loops: Animation.Infinite
  }
}
