import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "Validate.js" as Validate
import "Scroll.js" as Scroll

// A grid of theme tiles, three to a row, and the inline question that follows "Remove…". It is one Tab stop: arrows (or h, j, k, l)
// move the cursor in reading order (Up and Down by rows), Home and End go to the ends, Enter or Space use the tile under it, and
// Menu or Shift+F10 open its ⋯ menu. A tile's command is the model's (useEntry, refreshEntry, removeEntry); this holds nothing but
// where the cursor is. What is asked ("Remove…") is `confirmRemove`, a tile's key, kept by the panel so Escape can close it.
// It knows no theme by name: every tile draws its entry (Validate.themeEntries, or a look's own theme).
FocusScope {
  id: root

  property var entries: []              // the tiles, in order
  property var model: null              // Model: the commands
  property var roots: []                // Model.themeRoots
  property string lookLabel: ""
  property string workingLabel: ""      // the theme whose command runs now (its name, as the activity has it)
  property string confirmRemove: ""     // the key of the theme asked about, or ""
  property Flickable scroller: null     // the page's scroller: the tile under the keyboard is kept in view in it
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  signal removeAsked(string key)
  signal removeCancelled()

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property int columns: 3
  readonly property real tileWidth: Math.floor((width - (columns - 1) * Style.spacing.lg) / columns)
  readonly property alias grid: tiles
  readonly property alias box: question
  readonly property alias anchorItem: anchor

  // What the Repeater is given: the keys, in order. A read makes new `entries` every time; a model made of them would rebuild
  // every tile (the hover and the picture lost), so the same tiles stay and each reads its entry by key.
  property var keys: []
  function syncKeys() {
    var next = entries.map(function(e) { return e.key })
    if (next.length !== keys.length || next.some(function(k, i) { return k !== keys[i] })) keys = next
  }
  onEntriesChanged: syncKeys()
  Component.onCompleted: syncKeys()
  function entryFor(key) {
    for (var i = 0; i < entries.length; i++) if (entries[i].key === key) return entries[i]
    return blank
  }
  readonly property var blank: ({ key: "", label: "", preview: null, palette: null, dressed: false, useName: "", active: false, own: false })
  function indexOfKey(key) {
    for (var i = 0; i < entries.length; i++) if (entries[i].key === key) return i
    return -1
  }
  function tileAt(index) { return repeater.itemAt(index) }
  function takeFocus() { anchor.forceActiveFocus() }

  // the keyboard cursor (a tile's key, so it follows the theme when the order changes), and whether the mouse put it there
  property string cursorKey: ""
  property bool pointer: false
  readonly property int cursor: indexOfKey(cursorKey)
  readonly property var asked: { var i = indexOfKey(confirmRemove); return i < 0 ? null : entries[i] }

  function revealCursor() { if (activeFocus && !pointer) Scroll.revealIn(scroller, tileAt(cursor), Style.spacing.lg) }
  function setCursor(index) {
    if (index < 0 || index >= entries.length) return
    cursorKey = entries[index].key
    Qt.callLater(revealCursor)
  }

  function activate(index) {
    if (!enabled || index < 0 || index >= entries.length || !model) return
    var entry = entries[index]
    if (entry.active === true || entry.blocked === true) return
    model.useEntry(entry)
  }
  function menuAction(entry, what) {
    var index = indexOfKey(entry.key)
    if (what === "use") { takeFocus(); activate(index) }
    else if (what === "refresh") { takeFocus(); model.refreshEntry(entry) }
    else if (what === "modules") { takeFocus(); model.refreshModules() }
    else if (what === "remove") removeAsked(entry.key)
  }

  implicitHeight: column.implicitHeight
  activeFocusOnTab: true
  Item { id: anchor; focus: true }

  // the list can shrink under a focused tile (a read): the cursor never points past it
  onActiveFocusChanged: {
    if (!activeFocus) return
    pointer = false
    if (cursor < 0 && entries.length > 0) setCursor(Math.max(0, entries.findIndex(function(e) { return e.active === true })))
    else Qt.callLater(revealCursor)
  }

  Keys.priority: Keys.BeforeItem
  Keys.onPressed: function(event) {
    if (entries.length === 0) return
    var key = Util.readingKey(event, true)
    if (key === Qt.Key_J) key = Qt.Key_Down
    else if (key === Qt.Key_K) key = Qt.Key_Up
    var dir = Validate.keyDirection(key)
    var index = cursor < 0 ? 0 : cursor
    if (dir !== "") { pointer = false; setCursor(Validate.gridMove(dir, index, entries.length, columns)) }
    else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) { pointer = false; activate(index) }
    else if (key === Qt.Key_Menu || (key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) { var t = tileAt(index); if (t) t.openMenu() }
    else return
    event.accepted = true
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.spacing.lg

    GridLayout {
      id: tiles
      columns: root.columns
      columnSpacing: Style.spacing.lg
      rowSpacing: Style.spacing.lg

      Repeater {
        id: repeater
        model: root.keys
        delegate: ThemeTile {
          required property string modelData
          required property int index
          Layout.preferredWidth: root.tileWidth
          Layout.fillHeight: true
          Layout.alignment: Qt.AlignLeft | Qt.AlignTop
          entry: root.entryFor(modelData)
          lookLabel: root.lookLabel
          roots: root.roots
          selected: entry.active === true
          working: root.workingLabel !== "" && root.workingLabel === entry.label
          hasCursor: root.cursor === index && (root.activeFocus || root.pointer) && root.enabled
          foreground: root.foreground
          fontFamily: root.fontFamily
          onActivated: { root.setCursor(index); root.takeFocus(); root.activate(index) }
          onHovered: function(isHovered) {
            if (isHovered) { root.cursorKey = entry.key; root.pointer = true }
            else if (root.cursorKey === entry.key) root.pointer = false
          }
          onMenuAction: function(what) { root.menuAction(entry, what) }
        }
      }
    }

    ConfirmBox {
      id: question
      width: parent.width
      open: root.asked !== null
      foreground: root.foreground
      fontFamily: root.fontFamily
      // the last content stays while it closes
      property var shown: null
      Connections { target: root; function onAskedChanged() { if (root.asked) question.shown = root.asked } }
      title: shown ? strings.t("tile.removeTitle").arg(root.lookLabel).arg(shown.label) : ""
      body: strings.t("tile.removeBody")
      confirmText: strings.t("tile.removeYes")
      cancelText: strings.t("look.cancel")
      onConfirmed: { var entry = root.asked; root.removeCancelled(); root.takeFocus(); if (entry) root.model.removeEntry(entry) }
      onCancelled: { root.removeCancelled(); root.takeFocus() }
    }
  }
}
