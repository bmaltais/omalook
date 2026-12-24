import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "Validate.js" as Validate

// The Look section: a picture card for each look, then Omarchy's own (the one marked while no look is in use), and the inline
// question that follows a press. It owns nothing but where the keyboard cursor is; what is asked is `confirmLook`, set by the
// panel, and what is decided goes back to it by `confirmed` and `cancelled`.
// Any number of looks: the cards are all one size, three to a row, and more wrap into rows of three (the panel's page scrolls).
// The cards are one Tab stop: arrows (or h and l) move the cursor in reading order, Up and Down by rows, Home and End go to the
// ends, Enter or Space press the card under it.
// It knows no look by name: what a card draws comes from the look's `layout` (and `preview`) in the status. The one name it
// knows is Omarchy's own style, the reserved word (Validate.STOCK), which is not a look of any manifest.
FocusScope {
  id: root

  property var looks: []                // status.looks: name, label, tagline, layout, preview, ownThemes, installState, source
  property string current: ""           // the look in use (the reserved word for none)
  property bool busy: false
  property string workingLook: ""       // the look whose switch runs now
  property string confirmLook: ""
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  signal chosen(string name)            // a card was pressed: ask first
  signal confirmed(string name)
  signal cancelled()

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function entryFor(info) {
    var label = info.label ? info.label : (info.title ? info.title : info.name)
    var ownDark = info.ownThemes && info.ownThemes.dark ? info.ownThemes.dark.palette : null
    var picture = Validate.previewPath(info.preview)
    return {
      name: info.name, label: label, tagline: info.tagline ? info.tagline : "", isStock: false,
      layout: typeof info.layout === "string" ? info.layout : "", preview: picture === "" ? "" : Util.fileUrl(picture),
      scheme: ownDark,
      // a look that does not say it is installed is taken as not installed: the panel asks to download it first, as the model does
      installState: info.installState ? info.installState : "missing",
      sourceGit: info.source && info.source.git ? info.source.git : (info.source && info.source.path ? info.source.path : ""),
      sourceCommit: info.source && info.source.commit ? info.source.commit : ""
    }
  }
  // Omarchy's own style, the reserved word: drawn tiled, always installed, never previewed
  readonly property var stockEntry: ({
    name: Validate.STOCK, label: strings.t("look.stock"), tagline: strings.t("look.stockTagline"), isStock: true,
    layout: "tiled", preview: "", scheme: null, installState: "installed", sourceGit: "", sourceCommit: ""
  })
  // every look the status lists, in its order, then Omarchy's own
  readonly property var entries: {
    var list = []
    for (var i = 0; i < looks.length; i++) list.push(entryFor(looks[i]))
    list.push(stockEntry)
    return list
  }
  // What the Repeater is given: the names, in order. A status read makes new `entries` every time, and a model made of those
  // would rebuild every card (the hover and the preview picture lost). The names change only when a look comes or goes or the
  // order does, so the same cards stay and each reads its entry by name.
  property var names: []
  function syncNames() {
    var next = []
    for (var i = 0; i < entries.length; i++) next.push(entries[i].name)
    if (next.length !== names.length || next.some(function(n, j) { return n !== names[j] })) names = next
  }
  function entryNamed(name) {
    for (var i = 0; i < entries.length; i++) if (entries[i].name === name) return entries[i]
    return blankEntry
  }
  readonly property var blankEntry: ({ name: "", label: "", tagline: "", isStock: false, layout: "", preview: "", scheme: null, installState: "installed", sourceGit: "", sourceCommit: "" })
  Component.onCompleted: syncNames()
  // Three to a row; the cards keep that width with fewer (two cards are not stretched over the row).
  readonly property int columns: 3
  readonly property real cardWidth: Math.floor((width - (columns - 1) * Style.spacing.lg) / columns)
  readonly property alias grid: cards
  readonly property var asked: {
    for (var i = 0; i < entries.length; i++) if (entries[i].name === confirmLook) return entries[i]
    return null
  }

  // the keyboard cursor, and whether the mouse is the one that put it where it is
  property int cursor: -1
  property bool pointer: false
  readonly property alias box: question
  // The cards' own place for the keyboard: the question's buttons take it while it is open, and it comes back here.
  function takeFocus() { anchor.forceActiveFocus() }
  function cardAt(index) { return repeater.itemAt(index) }

  implicitHeight: column.implicitHeight
  activeFocusOnTab: true

  function currentIndex() {
    for (var i = 0; i < entries.length; i++) if (entries[i].name === current) return i
    return -1
  }
  function press(key) {
    var count = entries.length
    if (count === 0) return false
    var last = count - 1
    if (key === Qt.Key_Left) cursor = Math.max(0, cursor - 1)
    else if (key === Qt.Key_Right) cursor = Math.min(last, cursor + 1)
    else if (key === Qt.Key_Up) cursor = cursor - columns >= 0 ? cursor - columns : cursor
    // down a row; from a column the last row does not reach, to the last card
    else if (key === Qt.Key_Down) cursor = cursor + columns <= last ? cursor + columns : (Math.floor(cursor / columns) < Math.floor(last / columns) ? last : cursor)
    else if (key === Qt.Key_Home) cursor = 0
    else if (key === Qt.Key_End) cursor = last
    else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) activate(cursor)
    else return false
    pointer = false
    return true
  }
  function activate(index) {
    if (busy || index < 0 || index >= entries.length) return
    var entry = entries[index]
    if (entry.name === current || entry.installState === "foreign") return
    chosen(entry.name)
  }

  // the list can shrink under a focused card (a refresh): the cursor never points past its last card
  onEntriesChanged: { syncNames(); if (cursor >= entries.length) cursor = entries.length - 1 }

  onAskedChanged: if (asked === null && question.activeFocus) takeFocus()

  onActiveFocusChanged: {
    if (activeFocus) { pointer = false; var i = currentIndex(); cursor = i < 0 ? 0 : i }
  }

  Keys.priority: Keys.BeforeItem
  Keys.onPressed: function(event) {
    var key = Util.readingKey(event, true)
    if (key === Qt.Key_J) key = Qt.Key_Down
    else if (key === Qt.Key_K) key = Qt.Key_Up
    if (press(key)) event.accepted = true
  }

  Item { id: anchor; focus: true }

  Column {
    id: column
    width: parent.width
    spacing: Style.spacing.lg

    GridLayout {
      id: cards
      columns: root.columns
      columnSpacing: Style.spacing.lg
      rowSpacing: Style.spacing.lg

      Repeater {
        id: repeater
        model: root.names
        delegate: LookCard {
          required property string modelData
          required property int index
          readonly property var entry: root.entryNamed(modelData)
          Layout.preferredWidth: root.cardWidth
          Layout.fillHeight: true
          Layout.alignment: Qt.AlignLeft | Qt.AlignTop
          label: entry.label
          tagline: entry.installState === "foreign" ? strings.t("look.foreign") : entry.tagline
          blocked: entry.installState === "foreign"
          layout: entry.layout
          preview: entry.preview
          scheme: entry.scheme
          selected: entry.name === root.current
          needsDownload: entry.installState === "missing"
          downloadText: "󰇚  " + strings.t("look.download")
          working: root.workingLook === entry.name
          hasCursor: root.cursor === index && (root.activeFocus || root.pointer) && !root.busy
          foreground: root.foreground
          fontFamily: root.fontFamily
          onActivated: { root.cursor = index; root.takeFocus(); root.activate(index) }
          onHovered: function(isHovered) {
            if (isHovered) { root.cursor = index; root.pointer = true }
            else if (root.cursor === index) root.pointer = false
          }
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
      title: shown ? (shown.isStock ? strings.t("look.confirmStockTitle") : strings.t("look.confirmTitle").arg(shown.label)) : ""
      body: shown ? (shown.isStock ? strings.t("look.confirmStock") : strings.t("look.confirmBody")) : ""
      note: shown && shown.installState === "missing" ? strings.t("look.confirmInstall").arg(shown.sourceGit).arg(shown.sourceCommit.slice(0, 12)) : ""
      confirmText: strings.t("look.confirm")
      cancelText: strings.t("look.cancel")
      onConfirmed: root.confirmed(root.confirmLook)
      onCancelled: root.cancelled()
    }
  }
}
