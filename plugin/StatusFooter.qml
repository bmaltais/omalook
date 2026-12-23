import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What is happening and how the last thing went, at the foot of the panel where the eye already is. Idle it is empty (it
// shows a result for a few seconds, the panel decides how long); busy it is a spinner and what runs; a failure takes the
// urgent colour and stays. Details opens the tail of the command's output.
Item {
  id: root

  property bool busy: false
  property bool failed: false
  property string text: ""
  property string details: ""
  property bool detailsShown: false
  property bool detailsAvailable: false
  property string detailsLabel: ""
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  readonly property alias toggle: detailsButton

  signal detailsToggled()

  readonly property color lineColor: failed ? Commons.Color.urgent : foreground

  implicitHeight: visible ? column.implicitHeight : 0
  height: implicitHeight

  Column {
    id: column
    width: parent.width
    spacing: Style.spacing.lg

    PanelSeparator { foreground: root.foreground }

    Item {
      width: parent.width
      height: Math.max(line.implicitHeight, detailsButton.implicitHeight)

      Text {
        id: glyph
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.busy ? "󰑐" : (root.failed ? "󰀦" : "󰄬")
        color: root.busy ? Commons.Color.accent : root.lineColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        RotationAnimator on rotation {
          from: 0; to: 360; duration: Style.duration(1200); loops: Animation.Infinite
          running: root.busy && Style.duration(1200) > 0
        }
      }
      Text {
        id: line
        anchors.left: glyph.right
        anchors.leftMargin: Style.spacing.lg
        anchors.right: detailsButton.visible ? detailsButton.left : parent.right
        anchors.rightMargin: Style.spacing.lg
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.text
        color: root.lineColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Button {
        id: detailsButton
        visible: root.detailsAvailable
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        focusable: true
        foreground: root.foreground
        fontFamily: root.fontFamily
        fontSize: Style.font.caption
        text: root.detailsLabel
        onClicked: root.detailsToggled()
      }
    }

    Rectangle {
      visible: root.detailsShown && root.detailsAvailable
      width: parent.width
      height: logText.implicitHeight + Style.spacing.xl * 2
      radius: Style.cornerRadius
      color: Style.normalFillFor(root.foreground, Commons.Color.accent)
      Text {
        id: logText
        x: Style.spacing.xl
        y: Style.spacing.xl
        width: parent.width - Style.spacing.xl * 2
        textFormat: Text.PlainText
        wrapMode: Text.WrapAnywhere
        maximumLineCount: 14
        elide: Text.ElideRight
        text: root.details
        color: Qt.darker(root.foreground, 1.25)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
