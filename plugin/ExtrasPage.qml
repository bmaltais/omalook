import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Validate.js" as Validate
import "Scroll.js" as Scroll

// The Extras page (one level in from the main page): one switch for each extra of the look, with the look's own plain label and
// summary, hairlines between and no boxes. It shows what Model read and runs `omalook extras on|off NAME` through the model; it keeps
// nothing but where the keyboard cursor is. An extra you set up yourself is on and cannot be changed here: it stays as it is.
// A row is off while a command runs (the panel dims the page and the footer says what runs). The rows are one Tab stop: Up and Down (or k and j) move, Home and End go to the ends, Enter or Space press, Escape (the panel's) goes back.
FocusScope {
  id: root

  property var model: null
  property string lookLabel: ""
  property color foreground: Commons.Color.popups.text
  property string fontFamily: Style.font.family
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property bool busy: model.busy

  signal back()

  readonly property var extras: model.extras
  // the names never change while the look stays (a read makes a new list, and a Repeater given it would rebuild every row)
  property var names: []
  function syncNames() {
    var next = extras.map(function(e) { return e.name })
    if (next.join("\n") !== names.join("\n")) names = next
  }
  onExtrasChanged: syncNames()
  Component.onCompleted: { syncNames(); Qt.callLater(takeFocus) }

  readonly property alias scroller: flick
  readonly property alias backButton: backButton
  readonly property alias group: listScope
  readonly property alias emptyNote: emptyText

  implicitHeight: flick.contentHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function extraOf(name) { for (var i = 0; i < extras.length; i++) if (extras[i].name === name) return extras[i]; return null }
  function rowAt(index) { return repeater.itemAt(index) }
  function rowOf(name) { return rowAt(names.indexOf(name)) }
  function takeFocus() { listScope.forceActiveFocus() }

  // the row whose command runs now
  readonly property string workingName: {
    var a = model ? model.activity : null
    if (!a || (a.kind !== "extraOn" && a.kind !== "extraOff")) return ""
    for (var i = 0; i < extras.length; i++) if (Validate.extraLabel(extras[i]) === a.arg || extras[i].name === a.arg) return extras[i].name
    return ""
  }

  // Press a row: turn the extra on or off. False (nothing runs) for one that is yours, or while something runs.
  function press(name) {
    var e = extraOf(name)
    if (!e || model.busy || Validate.extraIsYours(e)) return false
    return model.setExtra(name, e.state !== "on", Validate.extraLabel(e))
  }

  // ---- the keyboard cursor over the rows (an extra's name)
  property string cursorName: ""
  property bool pointer: false
  readonly property int cursor: names.indexOf(cursorName)
  function revealCursor() { if (listScope.activeFocus && !pointer) Scroll.revealIn(flick, rowAt(cursor), Style.spacing.lg) }
  function setCursor(index) {
    if (index < 0 || index >= names.length) return
    cursorName = names[index]
    Qt.callLater(revealCursor)
  }

  Flickable {
    id: flick
    anchors.fill: parent
    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    interactive: contentHeight > height
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    WheelScroll { flickable: flick; stepHeight: Style.spacing.huge * 2 }

    Column {
      id: column
      width: flick.width - Style.spacing.xl
      spacing: Style.spacing.panelGap

      // ---- ‹ Extras of Windows 11
      Item {
        width: parent.width
        height: backButton.height
        Button {
          id: backButton
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          bordered: true
          focusable: true
          foreground: root.foreground
          fontFamily: root.fontFamily
          fontSize: Style.font.bodySmall
          iconText: "󰅁"
          tooltipText: strings.t("page.back")
          opacity: enabled ? 1 : 0.45
          onClicked: root.back()
        }
        Text {
          anchors.left: backButton.right
          anchors.leftMargin: Style.spacing.xl
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: strings.t("extras.title").arg(root.lookLabel)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
      }

      Text {
        id: emptyText
        visible: root.extras.length === 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: strings.t("extras.none")
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }

      FocusScope {
        id: listScope
        width: parent.width
        height: list.implicitHeight
        activeFocusOnTab: root.extras.length > 0
        enabled: !root.busy
        Item { focus: true }

        onActiveFocusChanged: {
          if (!activeFocus) return
          root.pointer = false
          if (root.cursor < 0) root.setCursor(0)
        }

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          var key = Util.readingKey(event, true)
          var dir = Validate.keyDirection(key)
          var index = root.cursor < 0 ? 0 : root.cursor
          if (dir === "up" || dir === "down" || dir === "home" || dir === "end") { root.pointer = false; root.setCursor(Validate.gridMove(dir, index, root.names.length, 1)) }
          else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) { root.pointer = false; root.press(root.names[index]) }
          else return
          event.accepted = true
        }

        Column {
          id: list
          width: parent.width

          Repeater {
            id: repeater
            model: root.names
            delegate: Column {
              id: entry
              required property string modelData
              required property int index
              readonly property var extra: root.extraOf(modelData) || ({ name: modelData, state: "off", ours: false, managed: false, label: modelData, summary: "" })
              readonly property bool yours: Validate.extraIsYours(extra)
              readonly property bool working: root.workingName === modelData
              readonly property bool hasCursor: root.cursor === index && (listScope.activeFocus || root.pointer) && !root.busy
              readonly property alias row: surface
              readonly property alias toggle: track
              readonly property alias note: yoursNote
              readonly property alias spinner: spinGlyph
              width: list.width

              PanelSeparator { visible: entry.index > 0; foreground: root.foreground }

              CursorSurface {
                id: surface
                width: parent.width
                height: rowContent.implicitHeight + Style.spacing.xxl * 2
                foreground: root.foreground
                hasCursor: entry.hasCursor

                Row {
                  id: rowContent
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.spacing.lg
                  anchors.rightMargin: Style.spacing.lg
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.spacing.xxl

                  Column {
                    width: parent.width - controls.width - parent.spacing
                    spacing: Style.spacing.xs
                    opacity: entry.yours ? 0.7 : 1
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      elide: Text.ElideRight
                      text: Validate.extraLabel(entry.extra)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                    }
                    Text {
                      width: parent.width
                      visible: text !== ""
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: entry.extra.summary
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                    Text {
                      id: yoursNote
                      width: parent.width
                      visible: entry.yours
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("extras.yours")
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.italic: true
                    }
                  }

                  Row {
                    id: controls
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.spacing.lg
                    Text {
                      id: spinGlyph
                      anchors.verticalCenter: parent.verticalCenter
                      visible: entry.working
                      textFormat: Text.PlainText
                      text: "󰑐"
                      color: Commons.Color.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      RotationAnimator on rotation {
                        from: 0; to: 360; duration: Style.duration(1200); loops: Animation.Infinite
                        running: entry.working && Style.duration(1200) > 0
                      }
                    }
                    ToggleSwitch {
                      id: track
                      anchors.verticalCenter: parent.verticalCenter
                      checked: entry.extra.state === "on"
                      interactive: false
                      foreground: root.foreground
                      opacity: entry.yours ? 0.55 : 1
                    }
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: entry.yours ? Qt.ArrowCursor : Qt.PointingHandCursor
                  onEntered: { root.cursorName = entry.modelData; root.pointer = true }
                  onExited: if (root.cursorName === entry.modelData) root.pointer = false
                  onClicked: { listScope.forceActiveFocus(); root.setCursor(entry.index); root.press(entry.modelData) }
                }
              }
            }
          }
        }
      }
    }
  }
}
