import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One theme as a picture tile: its preview picture (or, with none that may be loaded, its palette), its name, and the badges that
// say what is the matter with it. `entry` is what Validate.themeEntries gives (or one of the look's own themes, which has no menu):
//   top right  a check (in use, with the 2 px accent ring) or the ⋯ menu button (a dressed theme that is not in use), and to its
//              left NEW (yours, not styled for the look yet), ↻ (the original changed) and ! (a broken link, files out of date, or
//              the original is gone)
//   dimmed     it cannot be used; the tooltip says why
// The keyboard cursor and the mouse share one highlight (`hasCursor`), set by the grid that holds the tiles (ThemeGrid). The ⋯ menu
// is a popup of three rows; what it asks comes out as `menuAction("use" | "refresh" | "modules" | "remove")`.
Item {
  id: root

  property var entry: ({})
  property string lookLabel: ""           // "Windows 11": what a NEW theme will be styled for
  property var roots: []                  // Model.themeRoots
  property bool selected: false
  property bool hasCursor: false
  property bool working: false            // its command runs now: a spinner over the picture
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  signal activated()
  signal hovered(bool isHovered)
  signal menuAction(string what)

  readonly property bool blocked: entry.blocked === true
  readonly property bool hasMenu: entry.dressed === true && entry.active !== true && entry.own !== true
  readonly property alias thumb: art
  readonly property alias nameItem: nameText
  readonly property alias tip: tooltip
  readonly property alias menu: menuPopup
  readonly property Item menuBox: menuPopup.contentItem
  readonly property alias moreButton: more
  readonly property bool menuShown: hasMenu && (hasCursor || menuPopup.opened)
  // what the tooltip says: the name when it was cut short, then each thing that is the matter
  readonly property string tipText: {
    var lines = []
    if (nameText.truncated) lines.push(entry.label)
    if (entry.own === true) lines.push(strings.t("colours.ownTip"))
    if (entry.isNew === true) lines.push(strings.t("tile.newTip").arg(root.lookLabel))
    if (entry.stale === true) lines.push(strings.t("tile.changedTip"))
    if (entry.gone === true) lines.push(strings.t("themes.warnGone"))
    if (entry.links > 0) lines.push(strings.tn("themes.warnLinks", entry.links).arg(Commons.I18n.formatNumber(entry.links)))
    if (entry.modulesStale === true) lines.push(strings.t("themes.warnStale"))
    if (root.blocked) lines.push(strings.t("tile.blocked").arg(entry.reason !== "" ? entry.reason : strings.t("tile.blockedNoReason")))
    return lines.join("\n")
  }
  readonly property bool warned: entry.gone === true || entry.links > 0 || entry.modulesStale === true

  readonly property real inset: Style.spacing.xs
  readonly property real ringWidth: Math.max(1, Style.space(2))

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: Style.space(156)
  implicitHeight: frame.implicitHeight
  opacity: blocked ? 0.5 : 1

  CursorSurface {
    id: frame
    width: parent.width
    height: parent.height
    implicitHeight: nameText.y + nameText.height + root.inset + Style.spacing.xs
    foreground: root.foreground
    hasCursor: root.hasCursor
    radius: Style.cornerRadius

    Item {
      id: pictureHolder
      x: root.inset
      y: root.inset
      width: parent.width - root.inset * 2
      height: Math.round(width * 0.57)

      ThemeThumb {
        id: art
        anchors.fill: parent
        preview: root.entry.preview
        colourSet: root.entry.palette
        roots: root.roots
      }

      // the badges, top right: NEW, ↻ (the original changed) and ⚠, then the check (in use) or the ⋯ menu button
      Row {
        id: badges
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.spacing.md
        spacing: Style.spacing.xs
        layoutDirection: Qt.RightToLeft
        Rectangle {
          visible: root.selected
          width: Style.space(18); height: width; radius: width / 2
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
        Rectangle {
          id: more
          visible: root.menuShown
          width: Style.space(18); height: width; radius: width / 2
          color: moreMouse.containsMouse || menuPopup.opened ? Commons.Color.accent : Qt.rgba(0, 0, 0, 0.6)
          readonly property color glyph: (moreMouse.containsMouse || menuPopup.opened) && Commons.Color.accent.hslLightness > 0.55 ? "#101418" : "#ffffff"
          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "󰇘"
            color: more.glyph
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
          MouseArea {
            id: moreMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.hovered(true)
            onClicked: root.openMenu()
          }
        }
        Rectangle {
          visible: root.warned
          width: Style.space(18); height: width; radius: width / 2
          color: Commons.Color.urgent
          Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "!"; color: "#ffffff"; font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall; font.bold: true }
        }
        Rectangle {
          visible: root.entry.stale === true
          width: Style.space(18); height: width; radius: width / 2
          color: Qt.rgba(0, 0, 0, 0.6)
          Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰑐"; color: "#ffffff"; font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall }
        }
        Rectangle {
          visible: root.entry.isNew === true
          height: Style.space(18)
          width: newText.implicitWidth + Style.spacing.lg
          radius: Style.cornerRadius > 0 ? height / 2 : 0
          color: Commons.Color.accent
          Text {
            id: newText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("tile.new")
            color: Commons.Color.accent.hslLightness > 0.55 ? "#101418" : "#ffffff"
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }
      }

      // a command runs for this theme
      Rectangle {
        visible: root.working
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        Text {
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

    // The name is all there is: one line, and the whole name in the tooltip when it is cut.
    Text {
      id: nameText
      x: root.inset + Style.spacing.xs
      y: pictureHolder.height + root.inset + Style.spacing.md
      width: parent.width - (root.inset + Style.spacing.xs) * 2
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.entry.label ? root.entry.label : ""
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }

    // the 2 px ring of the theme in use, around its picture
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

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: root.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onEntered: root.hovered(true)
      onExited: root.hovered(false)
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) { if (root.hasMenu) root.openMenu() }
        else root.activated()
      }
    }

    PanelToolTip {
      id: tooltip
      visible: root.hasCursor && !menuPopup.opened && root.tipText !== ""
      text: root.tipText
      fontFamily: root.fontFamily
    }
  }

  // ---- the ⋯ menu
  readonly property var menuRows: {
    var rows = [{ what: "use", text: strings.t("tile.use") }]
    // "Refresh from the original" does nothing while the original is as it was, so a tile whose look files are old offers the update instead
    if (entry.modulesStale === true) rows.push({ what: "modules", text: strings.t("tile.updateModules") })
    if (entry.gone !== true && (entry.stale === true || entry.modulesStale !== true)) rows.push({ what: "refresh", text: strings.t("tile.refresh") })
    rows.push({ what: "remove", text: strings.t("tile.remove") })
    return rows
  }
  property int menuIndex: 0
  function openMenu() { if (hasMenu) { menuIndex = 0; menuPopup.open() } }

  Popup {
    id: menuPopup
    parent: more
    x: more.width - width
    y: more.height + Style.spacing.xxs
    width: Style.space(220)
    margins: Style.spacing.md
    padding: Style.spacing.hairline
    closePolicy: Popup.CloseOnPressOutsideParent | Popup.CloseOnEscape
    focus: true
    onOpened: forceActiveFocus()

    background: null

    function choose(what) { close(); root.menuAction(what) }
    // the menu's own picture (its fill and border) is the content item, so it can be drawn and grabbed whole
    contentItem: Rectangle {
      id: menuBox
      implicitWidth: menuColumn.implicitWidth
      implicitHeight: menuColumn.implicitHeight
      color: Commons.Color.popups.background
      border.width: Math.max(1, Style.normalBorderWidth)
      border.color: Commons.Color.popups.border
      radius: Style.cornerRadius
      focus: true
      Keys.onPressed: function(event) {
        var n = root.menuRows.length
        if (event.key === Qt.Key_Down || event.text === "j") root.menuIndex = Math.min(n - 1, root.menuIndex + 1)
        else if (event.key === Qt.Key_Up || event.text === "k") root.menuIndex = Math.max(0, root.menuIndex - 1)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) menuPopup.choose(root.menuRows[root.menuIndex].what)
        else return
        event.accepted = true
      }
      Column {
        id: menuColumn
        width: parent.width
        Repeater {
          model: root.menuRows
          delegate: PopupMenuRow {
            required property var modelData
            required property int index
            text: modelData.text
            highlighted: root.menuIndex === index
            onTriggered: menuPopup.choose(modelData.what)
          }
        }
      }
    }
  }
}
