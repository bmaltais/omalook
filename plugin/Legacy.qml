import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Validate.js" as Validate

// What the panel did before its redesign, kept as it was until steps 3 to 5 replace each block with its new page:
//   Extras of the look  -> step 5, the Extras page
//   Themes              -> step 3, the Colours grid and the Themes page
//   Accent colour       -> step 4, the accent row
// It shows what Model read and calls Model's actions, exactly as the old card did.
Item {
  id: root

  property var model: null
  property color foreground: Commons.Color.popups.text
  property string fontFamily: Style.font.family
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color warn: Commons.Color.urgent
  readonly property bool busy: model.busy

  // the rows of the two theme lists (the tests read each row's thumb)
  readonly property alias undressedRows: undressedRepeater
  readonly property alias dressedRows: dressedRepeater

  property string confirmRemove: ""
  property string pickedTheme: ""

  implicitHeight: column.implicitHeight

  function lookTitle(info) { return info.title !== "" ? info.title : info.name }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Connections {
    target: root.model
    function onActivityChanged() { root.confirmRemove = "" }
    function onInstallableChanged() {
      if (root.model.installable.indexOf(root.pickedTheme) < 0) root.pickedTheme = root.model.installable.length > 0 ? root.model.installable[0] : ""
    }
  }
  Component.onCompleted: model.installableChanged()

  readonly property real thumbGap: Style.space(10)

  // ---- small parts
  component Note: Text {
    width: parent ? parent.width : implicitWidth
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    color: root.dim
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  component SectionTitle: Column {
    id: sectionTitle
    property string text: ""
    width: parent ? parent.width : implicitWidth
    spacing: Style.space(6)
    PanelSeparator { foreground: root.foreground }
    PanelSectionHeader {
      width: parent.width
      text: sectionTitle.text
      foreground: root.foreground
      fontFamily: root.fontFamily
    }
  }

  component SubTitle: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    font.bold: true
  }

  component ActionButton: Button {
    bordered: true
    focusable: true
    foreground: root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.bodySmall
    opacity: enabled ? 1 : 0.45
  }

  component Swatch: Rectangle {
    property string hex: ""
    width: Style.space(14)
    height: width
    radius: Style.cornerRadius > 0 ? width / 4 : 0
    color: hex === "" ? "transparent" : hex
    border.width: 1
    border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.35)
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(10)

      // ---- 2. extras of the current look
      SectionTitle {
        visible: root.model.lookInstalled
        text: root.model.lookInfo ? strings.t("extras.header").arg(root.lookTitle(root.model.lookInfo)) : ""
      }
      Note { visible: root.model.lookInstalled && root.model.lookInfo.extras.length === 0; text: strings.t("extras.none") }
      Repeater {
        model: root.model.lookInstalled ? root.model.lookInfo.extras : []
        delegate: Toggle {
          required property var modelData
          readonly property bool yours: modelData.state === "on" && !modelData.ours && modelData.managed !== true
          width: column.width
          label: modelData.name
          description: yours ? modelData.description + " " + strings.t("extras.yours") : modelData.description
          checked: modelData.state === "on"
          enabled: !root.busy && !yours
          opacity: enabled ? 1 : 0.55
          foreground: root.foreground
          fontFamily: root.fontFamily
          titleSize: Style.font.bodySmall
          descriptionSize: Style.font.caption
          onClicked: root.model.setExtra(modelData.name, !checked)
        }
      }

      // ---- 3 and 4 need a look that dresses themes
      SectionTitle { visible: root.model.loaded && !Validate.isStock(root.model.status.look) && !root.model.canDress; text: strings.t("themes.header") }
      Note {
        visible: root.model.loaded && !Validate.isStock(root.model.status.look) && !root.model.canDress
        text: strings.t("themes.unsupported")
      }

      SectionTitle { visible: root.model.canDress; text: strings.t("themes.header") }
      Note { visible: root.model.canDress; text: strings.t("themes.marketplaceHint") }

      // themes that arrived raw: installed from the marketplace, set but not dressed
      Column {
        visible: root.model.canDress && root.model.undressed.length > 0
        width: parent.width
        spacing: Style.space(6)
        SubTitle { text: strings.t("themes.undressedTitle") }
        Repeater {
          id: undressedRepeater
          model: root.model.canDress ? root.model.undressed : []
          delegate: UndressedRow {
            required property var modelData
            width: column.width
            record: modelData
          }
        }
        ActionButton {
          visible: root.model.canDressAll
          text: strings.t("themes.dressAll")
          enabled: !root.busy
          onClicked: root.model.dressAll()
        }
      }

      Column {
        visible: root.model.canDress
        width: parent.width
        spacing: Style.space(6)
        SubTitle { text: strings.t("themes.dressedTitle") }
        ActionButton {
          visible: root.model.staleCount > 0
          text: strings.tn("themes.updateAll", root.model.staleCount).arg(Commons.I18n.formatNumber(root.model.staleCount))
          enabled: !root.busy
          onClicked: root.model.refreshStale()
        }
        Note { visible: root.model.dressed.length === 0; text: strings.t("themes.empty") }
      }
      Repeater {
        id: dressedRepeater
        model: root.model.canDress ? root.model.dressed : []
        delegate: ThemeRow {
          required property var modelData
          width: column.width
          record: modelData
        }
      }

      // install from a URL
      Column {
        visible: root.model.canDress
        width: parent.width
        spacing: Style.space(6)
        SubTitle { text: strings.t("themes.installTitle") }
        Row {
          width: parent.width
          spacing: Style.space(6)
          TextField {
            id: urlField
            width: parent.width - installButton.width - parent.spacing
            placeholderText: strings.t("themes.urlPlaceholder")
            foreground: root.foreground
            font.pixelSize: Style.font.bodySmall
            enabled: !root.busy
            maximumLength: 500
            onAccepted: installButton.clicked()
          }
          ActionButton {
            id: installButton
            text: strings.t("themes.install")
            enabled: !root.busy && Validate.gitUrl(urlField.text) !== ""
            onClicked: if (root.model.installTheme(urlField.text)) urlField.text = ""
          }
        }
        Note {
          visible: urlField.text.trim() !== "" && Validate.gitUrl(urlField.text) === ""
          text: strings.t("themes.urlInvalid")
          color: root.warn
        }
        Note { text: strings.t("themes.installHint") }
      }

      // dress a theme that is installed already
      Column {
        visible: root.model.canDress
        width: parent.width
        spacing: Style.space(6)
        SubTitle { text: strings.t("themes.dressTitle") }
        Note { visible: root.model.installable.length === 0; text: strings.t("themes.dressNone") }
        Row {
          visible: root.model.installable.length > 0
          width: parent.width
          spacing: Style.space(6)
          Dropdown {
            width: parent.width - dressButton.width - parent.spacing
            showLabel: false
            options: root.model.installable
            value: root.pickedTheme
            foreground: root.foreground
            fontFamily: root.fontFamily
            enabled: !root.busy
            onChanged: function(v) { root.pickedTheme = v }
          }
          ActionButton {
            id: dressButton
            text: strings.t("themes.dress")
            enabled: !root.busy && root.pickedTheme !== ""
            onClicked: root.model.dressTheme(root.pickedTheme)
          }
        }
      }

      // ---- 4. accent
      SectionTitle { visible: root.model.canAccent; text: strings.t("accent.header") }
      Row {
        visible: root.model.canAccent && root.model.accent !== null
        spacing: Style.space(8)
        Swatch { anchors.verticalCenter: parent.verticalCenter; hex: root.model.accent && root.model.accent.base ? root.model.accent.base : "" ; visible: hex !== "" }
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: {
            var a = root.model.accent
            if (!a) return ""
            if (a.mode === "given") return strings.t("accent.given").arg(a.base)
            if (a.mode === "wallpaper") return strings.t("accent.wallpaper").arg(a.base)
            return strings.t("accent.shipped")
          }
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
      Note { visible: root.model.canAccent && root.model.accent !== null && root.model.accent.themes.length === 0; text: strings.t("accent.empty") }
      Column {
        visible: root.model.canAccent && root.model.accent !== null
        width: parent.width
        spacing: Style.space(3)
        Repeater {
          model: root.model.canAccent && root.model.accent ? root.model.accent.themes : []
          delegate: Item {
            required property var modelData
            readonly property bool measured: typeof modelData.accentContrast === "number"
            readonly property bool low: measured && modelData.accentContrast < 4.5
            width: parent.width
            height: Math.max(swatchItem.height, themeText.implicitHeight)
            Swatch { id: swatchItem; hex: modelData.accent ? modelData.accent : ""; anchors.verticalCenter: parent.verticalCenter }
            Text {
              id: themeText
              anchors.left: swatchItem.right
              anchors.leftMargin: Style.space(8)
              anchors.right: contrastText.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: modelData.name
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
            Text {
              id: contrastText
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: !parent.measured ? "" : strings.t("accent.contrast").arg(Commons.I18n.formatNumber(modelData.accentContrast, 1)) + (parent.low ? " · " + strings.t("accent.low") : "")
              color: parent.low ? root.warn : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
      Column {
        visible: root.model.canAccent
        width: parent.width
        spacing: Style.space(6)
        Row {
          width: parent.width
          spacing: Style.space(6)
          TextField {
            id: hexField
            width: parent.width - applyButton.width - parent.spacing
            placeholderText: strings.t("accent.placeholder")
            foreground: root.foreground
            font.pixelSize: Style.font.bodySmall
            enabled: !root.busy
            maximumLength: 7
            onAccepted: applyButton.clicked()
          }
          ActionButton {
            id: applyButton
            text: strings.t("accent.apply")
            enabled: !root.busy && Validate.hexColor(hexField.text) !== ""
            onClicked: if (root.model.applyAccent(hexField.text)) hexField.text = ""
          }
        }
        Note {
          visible: hexField.text.trim() !== "" && Validate.hexColor(hexField.text) === ""
          text: strings.t("accent.invalid")
          color: root.warn
        }
        Row {
          spacing: Style.space(6)
          ActionButton { text: strings.t("accent.fromWallpaper"); enabled: !root.busy; onClicked: root.model.accentFromWallpaper() }
          ActionButton { text: strings.t("accent.reset"); enabled: !root.busy; onClicked: root.model.accentReset() }
        }
      }
    }

  // One theme that is installed and not dressed: its picture, its name and mode, the button, or why it cannot be dressed.
  component UndressedRow: Item {
    id: undressedRow
    property var record: ({})
    readonly property bool blocked: record.canDress === false
    readonly property alias thumb: thumbnail
    implicitHeight: Math.max(thumbnail.height, body.height)

    ThemeThumb {
      id: thumbnail
      preview: undressedRow.record.preview
      colourSet: undressedRow.record.palette
    }
    Column {
      id: body
      x: thumbnail.width + root.thumbGap
      width: parent.width - x
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)

      Item {
        width: parent.width
        height: Math.max(label.implicitHeight, dressNow.implicitHeight)
        Text {
          id: label
          anchors.left: parent.left
          anchors.right: dressNow.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: undressedRow.record.name + (undressedRow.record.mode ? " · " + undressedRow.record.mode : "")
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
        ActionButton {
          id: dressNow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("themes.dress")
          enabled: !root.busy && !undressedRow.blocked
          onClicked: root.model.dressTheme(undressedRow.record.name)
        }
      }
      Note {
        visible: undressedRow.blocked
        text: undressedRow.record.reason ? String(undressedRow.record.reason) : strings.t("themes.cannotDress")
        color: root.warn
        maximumLineCount: 3
        elide: Text.ElideRight
      }
    }
  }

  // One dressed theme: what it is made from, what is wrong with it, and what can be done.
  component ThemeRow: Item {
    id: themeRow
    property var record: ({})
    readonly property bool removing: root.confirmRemove === record.name
    readonly property alias thumb: thumbnail
    implicitHeight: Math.max(thumbnail.height, body.height)

    ThemeThumb {
      id: thumbnail
      preview: themeRow.record.preview
      colourSet: themeRow.record.palette
    }
    Column {
      id: body
      x: thumbnail.width + root.thumbGap
      width: parent.width - x
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(3)

      Row {
        spacing: Style.space(8)
        Text {
          textFormat: Text.PlainText
          text: themeRow.record.name
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
        Text {
          visible: themeRow.record.active === true
          textFormat: Text.PlainText
          text: strings.t("themes.active")
          color: Commons.Color.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
      Note {
        text: (themeRow.record.source ? strings.t("themes.from").arg(themeRow.record.source) : strings.t("themes.fromUnknown"))
          + (themeRow.record.mode ? " · " + themeRow.record.mode : "")
      }
      Note { visible: themeRow.record.sourceUpdated === true; text: strings.t("themes.warnUpdated"); color: root.warn }
      Note { visible: themeRow.record.sourceInstalled === false; text: strings.t("themes.warnGone"); color: root.warn }
      Note {
        visible: themeRow.record.brokenLinks > 0
        text: strings.tn("themes.warnLinks", themeRow.record.brokenLinks).arg(Commons.I18n.formatNumber(themeRow.record.brokenLinks))
        color: root.warn
      }
      Note { visible: themeRow.record.modulesStale === true; text: strings.t("themes.warnStale"); color: root.warn }
      Row {
        spacing: Style.space(6)
        visible: !themeRow.removing
        ActionButton {
          text: strings.t("themes.use")
          enabled: !root.busy && themeRow.record.active !== true
          onClicked: root.model.useTheme(themeRow.record.name)
        }
        ActionButton {
          text: strings.t("themes.redress")
          enabled: !root.busy && themeRow.record.sourceInstalled === true
          onClicked: root.model.redress(themeRow.record)
        }
        ActionButton {
          text: strings.t("themes.remove")
          enabled: !root.busy && themeRow.record.active !== true
          onClicked: root.confirmRemove = themeRow.record.name
        }
      }
      Row {
        spacing: Style.space(6)
        visible: themeRow.removing
        ActionButton {
          text: strings.t("themes.removeYes")
          enabled: !root.busy
          onClicked: root.model.removeTheme(themeRow.record.name)
        }
        ActionButton { text: strings.t("look.cancel"); onClicked: root.confirmRemove = "" }
      }
    }
  }
}
