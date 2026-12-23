import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The inline question that comes before a change of the whole desktop: no window over the panel, it grows open under what was
// pressed. Cancel (or Escape, which the panel handles) closes it; the filled button goes ahead.
FocusScope {
  id: root

  property bool open: false
  property string title: ""
  property string body: ""
  property string note: ""             // the line about where something comes from, when there is one
  property string confirmText: ""
  property string cancelText: ""
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  readonly property alias primary: primaryButton
  readonly property bool settled: open ? height === box.height : height === 0

  signal confirmed()
  signal cancelled()

  clip: true
  visible: open || height > 0
  height: open ? box.height : 0
  Behavior on height { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

  onOpenChanged: if (open) Qt.callLater(function() { if (root.open) primaryButton.forceActiveFocus() })

  Rectangle {
    id: box
    width: parent.width
    height: content.implicitHeight + Style.spacing.xxl * 2
    radius: Style.cornerRadius
    color: Style.normalFillFor(root.foreground, Commons.Color.accent)
    border.width: Math.max(1, Style.normalBorderWidth)
    border.color: Commons.Color.accent

    Column {
      id: content
      x: Style.spacing.xxl
      y: Style.spacing.xxl
      width: parent.width - Style.spacing.xxl * 2
      spacing: Style.spacing.lg

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.title
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }
      Text {
        width: parent.width
        visible: root.body !== ""
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.body
        color: Qt.darker(root.foreground, 1.2)
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        width: parent.width
        visible: root.note !== ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: root.note
        color: Qt.darker(root.foreground, 1.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
      Row {
        anchors.right: parent.right
        spacing: Style.spacing.lg
        Button {
          bordered: true
          focusable: true
          foreground: root.foreground
          fontFamily: root.fontFamily
          fontSize: Style.font.bodySmall
          text: root.cancelText
          onClicked: root.cancelled()
        }
        PrimaryButton {
          id: primaryButton
          foreground: root.foreground
          fontFamily: root.fontFamily
          text: root.confirmText
          onClicked: root.confirmed()
        }
      }
    }
  }
}
