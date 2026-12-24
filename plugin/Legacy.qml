import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What the panel did before its redesign, kept as it was until step 5 replaces it with its new page:
//   Extras of the look  -> step 5, the Extras page
// (The Themes list and the Accent colour are gone: the Colours grid and the Themes page, ThemeGrid and ThemesPage, and the accent
// row, AccentRow, replace them.)
// It shows what Model read and calls Model's actions, exactly as the old card did.
Item {
  id: root

  property var model: null
  property color foreground: Commons.Color.popups.text
  property string fontFamily: Style.font.family
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color warn: Commons.Color.urgent
  readonly property bool busy: model.busy

  implicitHeight: column.implicitHeight

  function lookTitle(info) { return info.title !== "" ? info.title : info.name }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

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
    }
}
