import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The one Extras row of the main page: "Extras", what is on, and a ›. A hairline above it, 44 px tall. One Tab stop; Enter, Space or a
// click open the Extras page (the panel does that: `opened()`).
FocusScope {
  id: root

  property string summary: ""
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property alias hairline: line
  readonly property alias summaryText: summaryLabel

  signal opened()

  activeFocusOnTab: true
  implicitHeight: line.height + Style.space(44)
  Keys.onReturnPressed: root.opened()
  Keys.onEnterPressed: root.opened()
  Keys.onSpacePressed: root.opened()

  PanelSeparator { id: line; foreground: root.foreground }

  CursorSurface {
    anchors.top: line.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    foreground: root.foreground
    hasCursor: root.activeFocus || mouse.containsMouse

    Text {
      id: title
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.lg
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: strings.t("extras.row")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }
    Text {
      id: chevron
      anchors.right: parent.right
      anchors.rightMargin: Style.spacing.lg
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "›"
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.subtitle
    }
    Text {
      id: summaryLabel
      anchors.left: title.right
      anchors.leftMargin: Style.spacing.xxl
      anchors.right: chevron.left
      anchors.rightMargin: Style.spacing.lg
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.summary
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }
    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: { root.forceActiveFocus(); root.opened() }
    }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
}
