import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The one filled button of a confirmation: accent fill, text in whichever of black and white reads on it. A bordered Button
// is the secondary; its hover fill would wipe an accent fill out, so this one lightens instead.
BorderSurface {
  id: root

  property string text: ""
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.bodySmall

  signal clicked()

  readonly property color onAccent: Commons.Color.accent.hslLightness > 0.55 ? "#101418" : "#ffffff"

  activeFocusOnTab: true
  implicitWidth: label.implicitWidth + Style.spacing.controlPaddingX * 2 + Math.max(1, Style.normalBorderWidth) * 2
  implicitHeight: label.implicitHeight + Style.spacing.controlPaddingY * 2 + Math.max(1, Style.normalBorderWidth) * 2
  radius: Style.cornerRadius
  opacity: enabled ? 1 : 0.45
  color: mouse.pressed ? Qt.darker(Commons.Color.accent, 1.15) : (mouse.containsMouse ? Qt.lighter(Commons.Color.accent, 1.12) : Commons.Color.accent)
  borderSpec: activeFocus ? Border.controlSpec("focus", root.foreground, Commons.Color.accent) : Border.none()

  Keys.onReturnPressed: root.clicked()
  Keys.onEnterPressed: root.clicked()
  Keys.onSpacePressed: root.clicked()

  Text {
    id: label
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: root.text
    color: root.onAccent
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
    font.bold: true
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: { root.forceActiveFocus(); root.clicked() }
  }
}
