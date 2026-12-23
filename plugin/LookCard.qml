import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One look as a picture card: its drawn desktop, its name, its tagline. The look in use has a 2 px accent ring and a check.
// The keyboard cursor and the mouse share one highlight (`hasCursor`), set by the group that holds the cards (LookPicker).
Item {
  id: root

  property string label: ""
  property string tagline: ""
  property string layout: ""             // the manifest's layout word: what MiniDesktop draws (none or unknown: a neutral card)
  property url preview: ""               // a checked file URL of a real screenshot of the look, or ""
  property var scheme: null
  property bool selected: false
  property bool hasCursor: false
  property bool needsDownload: false     // not installed yet: it is fetched first
  property string downloadText: ""
  property bool blocked: false           // cannot be switched to; `tagline` says why
  property bool working: false           // its command runs now: a spinner over the picture
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  readonly property alias picture: art
  readonly property alias nameItem: nameText
  readonly property alias taglineItem: taglineText
  readonly property alias tip: tooltip
  // Whether the caption was cut short: the full text is then in the tooltip.
  readonly property bool truncated: nameText.truncated || taglineText.truncated

  signal activated()
  signal hovered(bool isHovered)

  readonly property real inset: Style.spacing.xs
  readonly property real ringWidth: Math.max(1, Style.space(2))

  implicitWidth: Style.space(150)
  implicitHeight: frame.implicitHeight

  CursorSurface {
    id: frame
    width: parent.width
    height: parent.height
    implicitHeight: texts.y + texts.height + root.inset + Style.spacing.xs
    foreground: root.foreground
    hasCursor: root.hasCursor
    radius: Style.cornerRadius

    Item {
      id: pictureHolder
      x: root.inset
      y: root.inset
      width: parent.width - root.inset * 2
      height: Math.round(width * 0.6)

      MiniDesktop {
        id: art
        anchors.fill: parent
        layout: root.layout
        preview: root.preview
        scheme: root.scheme
      }

      // the look in use
      Rectangle {
        visible: root.selected
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.spacing.md
        width: Style.space(18)
        height: width
        radius: width / 2
        color: Commons.Color.accent
        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "󰄬"
          color: Commons.Color.background
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }

      // a command runs for this look
      Rectangle {
        visible: root.working
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        Text {
          id: spin
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "󰑐"
          color: "#ffffff"
          font.family: root.fontFamily
          font.pixelSize: Style.font.display
          RotationAnimator on rotation {
            from: 0; to: 360; duration: Style.duration(1200); loops: Animation.Infinite
            running: root.working && Style.duration(1200) > 0
          }
        }
      }
    }

    Column {
      id: texts
      x: root.inset + Style.spacing.xs
      y: pictureHolder.height + root.inset + Style.spacing.md
      width: parent.width - (root.inset + Style.spacing.xs) * 2
      spacing: Style.spacing.xxs

      Text {
        id: nameText
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }
      Text {
        id: taglineText
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        text: root.tagline
        color: root.blocked ? Commons.Color.urgent : Qt.darker(root.foreground, 1.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
      Text {
        width: parent.width
        visible: root.needsDownload
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: root.downloadText
        color: Qt.darker(root.foreground, 1.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }

    // the 2 px ring of the look in use, around its picture
    Rectangle {
      width: parent.width
      height: pictureHolder.height + root.inset * 2
      color: "transparent"
      radius: Style.cornerRadius
      border.width: root.ringWidth
      border.color: Commons.Color.accent
      opacity: root.selected ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
    }

    PanelToolTip {
      id: tooltip
      visible: root.hasCursor && root.truncated
      text: (nameText.truncated ? root.label : "") + (nameText.truncated && taglineText.truncated ? "\n" : "") + (taglineText.truncated ? root.tagline : "")
      fontFamily: root.fontFamily
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      enabled: !root.blocked
      cursorShape: root.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
      onEntered: root.hovered(true)
      onExited: root.hovered(false)
      onClicked: root.activated()
    }
  }
}
