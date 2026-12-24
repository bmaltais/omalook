import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Validate.js" as Validate

// The Themes page (one level in from the main page): every theme the look can wear, a filter, a bar that gets the new ones ready
// and refreshes the changed ones, a link to add one, and Find more (omarchy.org/themes). It shows what Model read and calls
// Model's actions; what is asked ("Remove…") and what the page is called are the panel's.
FocusScope {
  id: root

  property var model: null
  property string lookLabel: ""
  property string workingLabel: ""
  property string confirmRemove: ""
  property color foreground: Commons.Color.popups.text
  property string fontFamily: Style.font.family
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color warn: Commons.Color.urgent
  readonly property bool busy: model.busy

  signal back()
  signal findMore()
  signal removeAsked(string key)
  signal removeCancelled()

  readonly property alias scroller: flick
  readonly property alias filterField: filterInput
  readonly property alias yoursGrid: yours
  readonly property alias omarchyGrid: omarchy
  readonly property alias backButton: backButton
  readonly property alias findMoreButton: findMoreButton
  readonly property alias newButton: newButton
  readonly property alias refreshButton: refreshButton
  readonly property alias modulesButton: modulesButton
  readonly property alias addButton: addButton
  readonly property alias urlField: urlInput
  readonly property alias newBar: bulkBar
  readonly property alias emptyNote: emptyText

  readonly property string query: filterInput.text
  readonly property var matched: model.themes.filter(function(e) { return Validate.themeMatches(e, query) })
  readonly property var yourEntries: Validate.sortThemes(matched.filter(function(e) { return e.origin === "user" }))
  readonly property var omarchyEntries: Validate.sortThemes(matched.filter(function(e) { return e.origin !== "user" }))

  implicitHeight: flick.contentHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function takeFocus() { filterInput.forceActiveFocus() }
  // Down from the filter goes to the first grid that has tiles
  function focusGrid() {
    if (yours.entries.length > 0) yours.takeFocus()
    else if (omarchy.entries.length > 0) omarchy.takeFocus()
  }
  Component.onCompleted: Qt.callLater(takeFocus)

  component ActionButton: Button {
    bordered: true
    focusable: true
    foreground: root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.bodySmall
    opacity: enabled ? 1 : 0.45
  }

  component SectionTitle: PanelSectionHeader {
    width: parent ? parent.width : implicitWidth
    foreground: root.foreground
    fontFamily: root.fontFamily
    font.letterSpacing: 1.2
  }

  component Note: Text {
    width: parent ? parent.width : implicitWidth
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    color: root.dim
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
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

      // ---- ‹ Themes for Windows 11            Find more ↗
      Item {
        width: parent.width
        height: backButton.height
        ActionButton {
          id: backButton
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          iconText: "󰅁"
          tooltipText: strings.t("page.back")
          onClicked: root.back()
        }
        Text {
          anchors.left: backButton.right
          anchors.leftMargin: Style.spacing.xl
          anchors.right: findMoreButton.left
          anchors.rightMargin: Style.spacing.xl
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: strings.t("themes.title").arg(root.lookLabel)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
        ActionButton {
          id: findMoreButton
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("themes.findMore")
          onClicked: root.findMore()
        }
      }

      TextField {
        id: filterInput
        width: parent.width
        placeholderText: strings.t("themes.filter")
        foreground: root.foreground
        font.pixelSize: Style.font.bodySmall
        maximumLength: 100
        Keys.onDownPressed: root.focusGrid()
        Keys.onReturnPressed: root.focusGrid()
      }

      // ---- the new ones, and the ones whose original changed
      Flow {
        id: bulkBar
        visible: root.model.newCount > 0 || root.model.staleCount > 0 || root.model.modulesStaleCount > 0
        width: parent.width
        spacing: Style.spacing.xxl
        Row {
          visible: root.model.newCount > 0
          spacing: Style.spacing.lg
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: strings.tn("themes.newBar", root.model.newCount).arg(Commons.I18n.formatNumber(root.model.newCount))
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
          ActionButton {
            id: newButton
            text: strings.t("themes.getReady")
            tooltipText: strings.t("themes.getReadyTip")
            enabled: !root.busy
            onClicked: root.model.dressAll()
          }
        }
        Row {
          visible: root.model.staleCount > 0
          spacing: Style.spacing.lg
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: strings.t("themes.changedBar").arg(Commons.I18n.formatNumber(root.model.staleCount))
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
          ActionButton {
            id: refreshButton
            text: strings.t("themes.refresh")
            enabled: !root.busy
            onClicked: root.model.refreshStale()
          }
        }
        Row {
          visible: root.model.modulesStaleCount > 0
          spacing: Style.spacing.lg
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: strings.tn("themes.modulesBar", root.model.modulesStaleCount).arg(Commons.I18n.formatNumber(root.model.modulesStaleCount))
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
          ActionButton {
            id: modulesButton
            text: strings.t("themes.update")
            tooltipText: strings.t("themes.updateTip")
            enabled: !root.busy
            onClicked: root.model.refreshModules()
          }
        }
      }

      Note {
        id: emptyText
        visible: root.matched.length === 0
        text: root.model.themes.length === 0 ? strings.t("themes.none") : strings.t("themes.noMatch").arg(root.query.trim())
      }

      // ---- the grids
      SectionTitle { visible: root.yourEntries.length > 0; text: strings.t("themes.yours").toUpperCase() }
      ThemeGrid {
        id: yours
        visible: root.yourEntries.length > 0
        width: parent.width
        enabled: !root.busy
        entries: root.yourEntries
        model: root.model
        roots: root.model.themeRoots
        lookLabel: root.lookLabel
        workingLabel: root.workingLabel
        confirmRemove: root.confirmRemove
        scroller: flick
        foreground: root.foreground
        fontFamily: root.fontFamily
        onRemoveAsked: function(key) { root.removeAsked(key) }
        onRemoveCancelled: root.removeCancelled()
      }
      SectionTitle { visible: root.omarchyEntries.length > 0; text: strings.t("themes.omarchy").toUpperCase() }
      ThemeGrid {
        id: omarchy
        visible: root.omarchyEntries.length > 0
        width: parent.width
        enabled: !root.busy
        entries: root.omarchyEntries
        model: root.model
        roots: root.model.themeRoots
        lookLabel: root.lookLabel
        workingLabel: root.workingLabel
        confirmRemove: root.confirmRemove
        scroller: flick
        foreground: root.foreground
        fontFamily: root.fontFamily
        onRemoveAsked: function(key) { root.removeAsked(key) }
        onRemoveCancelled: root.removeCancelled()
      }

      // ---- add one from a link
      Column {
        width: parent.width
        spacing: Style.spacing.lg
        SectionTitle { text: strings.t("themes.addHeader").toUpperCase() }
        Row {
          width: parent.width
          spacing: Style.spacing.lg
          TextField {
            id: urlInput
            width: parent.width - addButton.width - parent.spacing
            placeholderText: strings.t("themes.urlPlaceholder")
            foreground: root.foreground
            font.pixelSize: Style.font.bodySmall
            enabled: !root.busy
            maximumLength: 500
            onAccepted: addButton.clicked()
          }
          ActionButton {
            id: addButton
            text: strings.t("themes.install")
            enabled: !root.busy && Validate.gitUrl(urlInput.text) !== ""
            onClicked: if (root.model.installTheme(urlInput.text)) urlInput.text = ""
          }
        }
        Note {
          visible: urlInput.text.trim() !== "" && Validate.gitUrl(urlInput.text) === ""
          text: strings.t("themes.urlInvalid")
          color: root.warn
        }
        Note { text: strings.t("themes.installHint").arg(root.lookLabel) }
      }
    }
  }
}
