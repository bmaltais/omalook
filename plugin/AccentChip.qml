import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One choice of the accent row, a 24 px swatch in a 32 px hit area. `kind` says what it draws:
//   preset     a filled swatch of `hex`
//   theme      an outlined swatch with a T: each theme keeps its own colour
//   wallpaper  an outlined swatch with a picture: the colour comes from the wallpaper
//   custom     a `+`, or (when a colour of your own is in use) a filled swatch of it
// Selected is the 2 px ring in the panel's accent and a check in the swatch (as for the theme tiles). The keyboard cursor and the mouse
// share one highlight (`hasCursor`), set by the row (AccentRow). `working` puts a spinner over it while its command runs.
Item {
  id: root

  property string kind: "preset"
  property string hex: ""                 // preset and custom: the colour drawn
  property string label: ""               // what it is called (the tooltip)
  property string tip: ""                 // one more line of the tooltip
  property bool selected: false
  property bool hasCursor: false
  property bool working: false
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  signal activated()
  signal hovered(bool isHovered)

  readonly property bool filled: hex !== "" && (kind === "preset" || kind === "custom")
  readonly property alias swatch: dot
  readonly property alias tooltip: tip_
  readonly property real size: Style.space(24)
  readonly property real ringWidth: Math.max(1, Style.space(2))
  // black or white, whichever reads on the swatch
  readonly property color textOn: filled && Qt.color(hex).hslLightness > 0.55 ? "#101418" : "#ffffff"
  readonly property color line: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.55)

  implicitWidth: Style.space(32)
  implicitHeight: Style.space(32)

  CursorSurface {
    anchors.fill: parent
    foreground: root.foreground
    hasCursor: root.hasCursor
    radius: Style.cornerRadius
  }

  Rectangle {
    id: dot
    anchors.centerIn: parent
    width: root.size
    height: width
    radius: Style.cornerRadius > 0 ? width / 2 : 0
    color: root.filled ? root.hex : "transparent"
    border.width: root.filled ? 0 : 1
    border.color: root.line

    Text {
      anchors.centerIn: parent
      visible: !root.selected && !root.filled
      textFormat: Text.PlainText
      text: root.kind === "theme" ? "T" : (root.kind === "wallpaper" ? "󰋩" : "+")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: root.kind === "theme"
    }
    Text {
      anchors.centerIn: parent
      visible: root.selected
      textFormat: Text.PlainText
      text: "󰄬"
      color: root.filled ? root.textOn : root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }
  }

  // the ring of the one in use, around the swatch
  Rectangle {
    anchors.fill: parent
    color: "transparent"
    radius: Style.cornerRadius > 0 ? width / 2 : 0
    border.width: root.ringWidth
    border.color: Commons.Color.accent
    opacity: root.selected ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
  }

  // its command runs
  Rectangle {
    visible: root.working
    anchors.centerIn: parent
    width: root.size
    height: width
    radius: dot.radius
    color: Qt.rgba(0, 0, 0, 0.5)
    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "󰑐"
      color: "#ffffff"
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      RotationAnimator on rotation {
        from: 0; to: 360; duration: Style.duration(1200); loops: Animation.Infinite
        running: root.working && Style.duration(1200) > 0
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: root.hovered(true)
    onExited: root.hovered(false)
    onClicked: root.activated()
  }

  PanelToolTip {
    id: tip_
    visible: root.hasCursor && root.label !== ""
    text: root.tip !== "" ? root.label + "\n" + root.tip : root.label
    fontFamily: root.fontFamily
  }
}
