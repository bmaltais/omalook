import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The omalook settings panel (Appearance): a bar icon and a card to switch the desktop look, turn its extras on and off, dress
// themes in it and set its accent colour. The card (Content.qml) only shows what omalook reports and runs omalook commands (Model.qml).
// Open it with the icon, or: omalook panel open (omarchy-shell shell toggle io.github.bmaltais.omalook-panel).
Panel {
  id: root
  moduleName: "io.github.bmaltais.omalook-panel"
  ipcTarget: "io.github.bmaltais.omalook-panel"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property color foreground: bar ? bar.foreground : Commons.Color.popups.text
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  Connections {
    target: root.bar
    ignoreUnknownSignals: true
    function onActivePopoutChanged() {
      if (root.opened && root.bar && root.bar.activePopout !== root) root.close()
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰏘"
    tooltipText: strings.t("panel.tooltip")
    onPressed: function(b) { if (b === Qt.LeftButton) root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    padding: Style.spacing.panelPadding
    contentWidth: panel.fittedContentWidth(Style.space(520))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Content {
      anchors.fill: parent
      shown: root.opened
      foreground: root.foreground
      fontFamily: root.fontFamily
      onCloseRequested: root.close()
    }
  }
}
