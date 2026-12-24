import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Validate.js" as Validate

// The accent colour: one row of chips (the theme's own colour, the wallpaper, eight presets, Custom…), the name of the one in use,
// the field Custom… opens, and one warning line when the accent is hard to read on a theme. It shows what `omalook accent --status --json`
// said (Model.accent) and runs omalook commands through the model (accentReset, accentFromWallpaper, applyAccent); it keeps nothing but
// where the keyboard cursor is and whether the field is open.
// The chips are one Tab stop: arrows (or h and l) move, Home and End go to the ends, Enter or Space choose. Choosing Custom… opens the
// field and gives it the keyboard; Escape (the panel's) closes it. A typed colour is checked (Validate.hexColor) before anything runs.
Item {
  id: root

  property var model: null               // Model
  property var ownLabels: ({})           // the look's own themes by folder name, as the Colours grid calls them ("omadows": "Windows 11 Dark")
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color warn: Commons.Color.urgent

  readonly property var accent: model ? model.accent : null
  readonly property string choice: Validate.accentChoice(accent)
  property bool fieldOpen: false
  property bool tried: false             // Enter or Apply was pressed on a colour that is none
  signal submitted()                      // a typed colour is about to run: the panel gives the keyboard back to the chips afterwards

  readonly property alias group: chipsScope
  readonly property alias field: hexField
  readonly property alias applyButton: applyButton
  readonly property alias captionItem: caption
  readonly property alias warning: warningLine
  readonly property alias warningText: warningText
  readonly property alias notice: invalidText

  readonly property var chips: {
    var list = [
      { key: "theme", kind: "theme", hex: "", label: strings.t("accent.theme"), tip: strings.t("accent.themeTip") },
      { key: "wallpaper", kind: "wallpaper", hex: "", label: strings.t("accent.wallpaper"), tip: strings.t("accent.wallpaperTip") }
    ]
    // the names are written out so that the catalogue check sees each one
    var names = { blue: strings.t("accent.blue"), purple: strings.t("accent.purple"), pink: strings.t("accent.pink"), red: strings.t("accent.red"),
                  orange: strings.t("accent.orange"), yellow: strings.t("accent.yellow"), green: strings.t("accent.green"), graphite: strings.t("accent.graphite") }
    Validate.ACCENT_PRESETS.forEach(function(p) { list.push({ key: p.key, kind: "preset", hex: p.hex, label: names[p.key], tip: p.hex }) })
    list.push({ key: "custom", kind: "custom", hex: root.choice === "custom" ? Validate.hexColor(accent.base) : "", label: strings.t("accent.custom"), tip: root.choice === "custom" ? Validate.hexColor(accent.base) : "" })
    return list
  }
  // the keys never change (a read makes new `chips`, and a Repeater given them would rebuild every chip)
  readonly property var keys: ["theme", "wallpaper"].concat(Validate.ACCENT_PRESETS.map(function(p) { return p.key }), ["custom"])
  function indexOfKey(key) { for (var i = 0; i < chips.length; i++) if (chips[i].key === key) return i; return -1 }
  function chipAt(key) { var i = indexOfKey(key); return i < 0 ? null : repeater.itemAt(i) }

  // the chip whose command runs now
  readonly property string workingKey: {
    var a = model ? model.activity : null
    if (!a) return ""
    if (a.kind === "accentReset") return "theme"
    if (a.kind === "accentWallpaper") return "wallpaper"
    if (a.kind !== "accent") return ""
    for (var i = 0; i < Validate.ACCENT_PRESETS.length; i++) if (Validate.ACCENT_PRESETS[i].hex === a.arg) return Validate.ACCENT_PRESETS[i].key
    return "custom"
  }

  // what is in use, in words
  readonly property string nowText: {
    var c = choice
    if (c === "") return ""
    if (c === "theme") return strings.t("accent.nowTheme")
    if (c === "wallpaper") return strings.t("accent.nowWallpaper").arg(Validate.hexColor(accent.base))
    if (c === "custom") return strings.t("accent.nowCustom").arg(Validate.hexColor(accent.base))
    return chips[indexOfKey(c)].label
  }

  // the themes it is hard to read on, named as the rest of the panel names them: "A", "A and B", "A, B and 3 more"
  readonly property var lowThemes: Validate.lowContrastThemes(accent)
  readonly property string lowNames: {
    var names = lowThemes.map(function(t) {
      if (t.kind === "own" && root.ownLabels[t.name]) return root.ownLabels[t.name]
      return Validate.prettyName(typeof t.source === "string" && t.source !== "" ? t.source : t.name)
    })
    if (names.length === 0) return ""
    if (names.length === 1) return names[0]
    if (names.length === 2) return strings.t("accent.and").arg(names[0]).arg(names[1])
    return strings.t("accent.andMore").arg(names[0] + ", " + names[1]).arg(Commons.I18n.formatNumber(names.length - 2))
  }

  // the typed colour
  readonly property string typed: Validate.hexColor(hexField.text)
  readonly property bool showInvalid: hexField.text.trim() !== "" && typed === "" && (tried || hexField.text.trim().replace(/^#/, "").length >= 6)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitHeight: column.implicitHeight

  // ---- what a chip does
  // Returns true when it ran (or opened the field), false when it did nothing. The one in use is left alone, except the wallpaper:
  // the picture may be another since.
  function choose(key) {
    if (!enabled || !model) return false
    if (key === "custom") { openField(); return true }
    fieldOpen = false
    if (key === "wallpaper") return model.accentFromWallpaper()
    if (key === choice) return false
    if (key === "theme") return model.accentReset()
    var i = indexOfKey(key)
    return i < 0 ? false : model.applyAccent(chips[i].hex)
  }
  function openField() {
    fieldOpen = true
    tried = false
    hexField.text = choice === "custom" ? Validate.hexColor(accent.base) : ""
    Qt.callLater(function() { if (root.fieldOpen) { hexField.forceActiveFocus(); hexField.selectAll() } })
  }
  function closeField() {
    if (!fieldOpen) return false
    fieldOpen = false
    chipsScope.forceActiveFocus()
    return true
  }
  // The typed colour runs only when it is one (hexColor): anything else shows the note and runs nothing.
  function submit() {
    if (!enabled || !model) return false
    tried = true
    var color = typed
    if (color === "") return false
    submitted()
    if (!model.applyAccent(color)) return false
    fieldOpen = false
    return true
  }
  function takeFocus() { chipsScope.forceActiveFocus() }

  // ---- the keyboard cursor over the chips (a chip's key)
  property string cursorKey: ""
  property bool pointer: false
  readonly property int cursor: indexOfKey(cursorKey)
  readonly property int columns: Math.max(1, Math.floor((width + Style.spacing.lg) / (Style.space(32) + Style.spacing.lg)))
  function setCursor(index) { if (index >= 0 && index < chips.length) cursorKey = chips[index].key }

  Column {
    id: column
    width: parent.width
    spacing: Style.spacing.md

    FocusScope {
      id: chipsScope
      width: parent.width
      height: flow.implicitHeight
      activeFocusOnTab: true
      Item { id: anchor; focus: true }

      onActiveFocusChanged: {
        if (!activeFocus) return
        root.pointer = false
        // as for any choice among several: the keyboard arrives on the one in use
      root.setCursor(Math.max(0, root.indexOfKey(root.choice)))
      }

      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        var key = Util.readingKey(event, true)
        var dir = Validate.keyDirection(key)
        var index = root.cursor < 0 ? 0 : root.cursor
        if (dir !== "") { root.pointer = false; root.setCursor(Validate.gridMove(dir, index, root.chips.length, root.columns)) }
        else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) { root.pointer = false; root.choose(root.chips[index].key) }
        else return
        event.accepted = true
      }

      Flow {
        id: flow
        width: parent.width
        spacing: Style.spacing.lg

        Repeater {
          id: repeater
          model: root.keys
          delegate: AccentChip {
            required property string modelData
            required property int index
            readonly property var chip: root.chips[root.indexOfKey(modelData)] || ({ kind: "preset", hex: "", label: "", tip: "" })
            kind: chip.kind
            hex: chip.hex
            label: chip.label
            tip: chip.tip
            selected: root.choice === modelData
            working: root.workingKey === modelData
            hasCursor: root.cursor === index && (chipsScope.activeFocus || root.pointer) && root.enabled
            foreground: root.foreground
            fontFamily: root.fontFamily
            onActivated: { chipsScope.forceActiveFocus(); root.setCursor(index); root.choose(modelData) }
            onHovered: function(isHovered) {
              if (isHovered) { root.cursorKey = modelData; root.pointer = true }
              else if (root.cursorKey === modelData) root.pointer = false
            }
          }
        }
      }
    }

    Text {
      id: caption
      width: parent.width
      visible: root.nowText !== ""
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: root.nowText
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    // Custom…: a colour typed in, shown as it will look
    Item {
      id: fieldRow
      width: parent.width
      height: visible ? hexField.implicitHeight : 0
      visible: root.fieldOpen
      Rectangle {
        id: preview
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(24)
        height: width
        radius: Style.cornerRadius > 0 ? width / 2 : 0
        color: root.typed !== "" ? root.typed : "transparent"
        border.width: root.typed !== "" ? 0 : 1
        border.color: root.dim
      }
      TextField {
        id: hexField
        anchors.left: preview.right
        anchors.leftMargin: Style.spacing.lg
        anchors.right: applyButton.left
        anchors.rightMargin: Style.spacing.lg
        anchors.verticalCenter: parent.verticalCenter
        placeholderText: strings.t("accent.placeholder")
        foreground: root.foreground
        font.pixelSize: Style.font.bodySmall
        enabled: root.enabled
        maximumLength: 10
        onTextEdited: root.tried = false
        onAccepted: root.submit()
      }
      Button {
        id: applyButton
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        bordered: true
        focusable: true
        foreground: root.foreground
        fontFamily: root.fontFamily
        fontSize: Style.font.bodySmall
        text: strings.t("accent.apply")
        enabled: root.enabled && root.typed !== ""
        opacity: enabled ? 1 : 0.45
        onClicked: root.submit()
      }
    }
    Text {
      id: invalidText
      width: parent.width
      visible: root.fieldOpen && root.showInvalid
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: strings.t("accent.invalid")
      color: root.warn
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    // hard to read: one line, only when a contrast is low
    Row {
      id: warningLine
      width: parent.width
      visible: root.lowThemes.length > 0
      spacing: Style.spacing.md
      Text {
        id: warningIcon
        textFormat: Text.PlainText
        text: "󰀦"
        color: root.warn
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        id: warningText
        width: parent.width - warningIcon.width - parent.spacing
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: strings.t("accent.low").arg(root.lowNames)
        color: root.warn
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
