import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Validate.js" as Validate

// The card of the panel: one scrollable column. It shows what Model read from omalook and calls Model's actions; it keeps
// nothing but what is being typed and which confirmation is open. Tab and Shift+Tab walk the controls, Enter or Space press
// one, Escape closes.
FocusScope {
  id: root

  // Everything it shows and does goes through the model (Model.qml); the panel sets `shown` while it is open.
  property alias model: modelItem
  property bool shown: false
  property color foreground: Commons.Color.popups.text
  property string fontFamily: Style.font.family
  signal closeRequested()

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  Model { id: modelItem }

  // Each time the panel opens, what omalook says is read again.
  onShownChanged: if (shown) modelItem.refresh()

  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color warn: Commons.Color.urgent
  readonly property bool busy: model.busy
  readonly property var looks: model.status ? model.status.looks : []

  // What is being asked, typed or confirmed. Closing the panel does not forget it; running anything does.
  property string confirmLook: ""
  property string confirmRemove: ""
  property bool outputShown: false
  property string pickedTheme: ""

  implicitWidth: Style.space(420)
  implicitHeight: flick.contentHeight + footer.height + (footer.visible ? Style.space(10) : 0)

  Keys.onEscapePressed: root.closeRequested()

  Connections {
    target: root.model
    function onActivityChanged() { root.confirmLook = ""; root.confirmRemove = "" }
    function onInstallableChanged() {
      if (root.model.installable.indexOf(root.pickedTheme) < 0) root.pickedTheme = root.model.installable.length > 0 ? root.model.installable[0] : ""
    }
  }
  Component.onCompleted: {
    modelItem.installableChanged()
    if (shown) modelItem.refresh()
  }

  function lookTitle(info) { return info.title !== "" ? info.title : info.name }

  function activityLabel(activity) {
    if (!activity) return ""
    var name = activity.kind === "look" && activity.arg === "stock" ? strings.t("look.stock") : activity.arg
    var text = strings.t("activity." + activity.kind)
    return text.indexOf("%1") < 0 ? text : text.arg(name)
  }

  // A control that was pressed is disabled while its command runs, and a disabled control gives up the keyboard: take it back, so
  // Tab and Escape still work when the command ends.
  Connections {
    target: root.model
    function onBusyChanged() { if (!root.model.busy && root.shown && !root.activeFocus) root.forceActiveFocus() }
  }

  // Keep the control that has the keyboard in view.
  Connections {
    target: root.Window.window
    ignoreUnknownSignals: true
    function onActiveFocusItemChanged() {
      var item = root.Window.window.activeFocusItem
      if (!item || !flick.contentItem) return
      for (var up = item; up; up = up.parent) {
        if (up === flick.contentItem) {
          var top = item.mapToItem(flick.contentItem, 0, 0).y
          var bottom = top + item.height
          if (top < flick.contentY) flick.contentY = Math.max(0, top - Style.space(8))
          else if (bottom > flick.contentY + flick.height) flick.contentY = Math.min(flick.contentHeight - flick.height, bottom - flick.height + Style.space(8))
          return
        }
      }
    }
  }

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

  // ---- the card
  Flickable {
    id: flick
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.bottom: footer.top
    anchors.bottomMargin: footer.visible ? Style.space(10) : 0
    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    interactive: contentHeight > height
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    WheelScroll { flickable: flick; stepHeight: Style.space(36) }

    Column {
      id: column
      width: flick.width - Style.space(10)
      spacing: Style.space(10)

      PanelHero {
        width: parent.width
        title: strings.t("panel.title")
        meta: root.model.lookInfo ? root.lookTitle(root.model.lookInfo) : (root.model.loaded ? strings.t("panel.stockMeta") : (root.model.readError === "" ? strings.t("panel.loading") : ""))
        foreground: root.foreground
        fontFamily: root.fontFamily
        iconComponent: Component {
          Text {
            textFormat: Text.PlainText
            text: "󰏘"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.display
          }
        }
        trailingControl: Component {
          PanelActionButton {
            iconText: "󰑐"
            tooltipText: strings.t("panel.refresh")
            foreground: root.foreground
            fontFamily: root.fontFamily
            bordered: true
            focusable: true
            enabled: !root.busy
            onClicked: root.model.refresh()
          }
        }
      }

      Text {
        visible: root.model.readError !== ""
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.model.readError === "" ? "" : strings.t(root.model.readError)
        color: root.warn
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }

      // ---- 1. look
      SectionTitle { text: strings.t("look.header"); visible: root.model.loaded }
      Note { text: strings.t("look.hint"); visible: root.model.loaded }

      Repeater {
        model: root.model.loaded ? root.looks : []
        delegate: LookRow {
          required property var modelData
          width: column.width
          name: modelData.name
          title: root.lookTitle(modelData)
          installState: modelData.installState
          current: root.model.status.look === modelData.name
          sourceGit: modelData.source && modelData.source.git ? modelData.source.git : (modelData.source && modelData.source.path ? modelData.source.path : "")
          sourceCommit: modelData.source && modelData.source.commit ? modelData.source.commit : ""
        }
      }
      LookRow {
        visible: root.model.loaded
        width: column.width
        name: "stock"
        title: strings.t("look.stock")
        installState: "installed"
        current: root.model.status ? root.model.status.look === "stock" : false
        stockMeta: root.model.status && root.model.status.previousTheme ? root.model.status.previousTheme : strings.t("look.unknownTheme")
      }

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
      SectionTitle { visible: root.model.loaded && root.model.status.look !== "stock" && !root.model.canDress; text: strings.t("themes.header") }
      Note {
        visible: root.model.loaded && root.model.status.look !== "stock" && !root.model.canDress
        text: strings.t("themes.unsupported")
      }

      SectionTitle { visible: root.model.loaded && root.model.status.look === "stock"; text: strings.t("themes.header") }
      Note { visible: root.model.loaded && root.model.status.look === "stock"; text: strings.t("themes.pickLook") }

      SectionTitle { visible: root.model.canDress; text: strings.t("themes.header") }
      Note { visible: root.model.canDress; text: strings.t("themes.marketplaceHint") }

      // themes that arrived raw: installed from the marketplace, set but not dressed
      Column {
        visible: root.model.canDress && root.model.undressed.length > 0
        width: parent.width
        spacing: Style.space(6)
        SubTitle { text: strings.t("themes.undressedTitle") }
        Repeater {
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
  }

  // ---- the footer: what is running, what the last action said
  Column {
    id: footer
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.rightMargin: Style.space(10)
    anchors.bottom: parent.bottom
    spacing: Style.space(6)
    visible: root.model.busy || root.model.lastActivity !== null
    height: visible ? implicitHeight : 0

    PanelSeparator { foreground: root.foreground }

    Item {
      width: parent.width
      height: Math.max(status.implicitHeight, outputToggle.implicitHeight)

      Text {
        id: spinner
        visible: root.model.busy
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "󰑐"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        RotationAnimator on rotation {
          from: 0; to: 360; duration: Style.duration(1200); loops: Animation.Infinite
          running: root.model.busy && Style.duration(1200) > 0
        }
      }
      Text {
        id: status
        anchors.left: spinner.visible ? spinner.right : parent.left
        anchors.leftMargin: spinner.visible ? Style.space(8) : 0
        anchors.right: outputToggle.visible ? outputToggle.left : parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: {
          if (root.model.busy) return root.model.activity ? strings.t("status.working").arg(root.activityLabel(root.model.activity)) : strings.t("panel.loading")
          if (!root.model.lastActivity) return ""
          var label = root.activityLabel(root.model.lastActivity)
          return root.model.lastCode === 0 ? strings.t("status.done").arg(label) : strings.t("status.failed").arg(Commons.I18n.formatNumber(root.model.lastCode)).arg(label)
        }
        color: !root.model.busy && root.model.lastCode !== 0 ? root.warn : root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      ActionButton {
        id: outputToggle
        visible: root.model.lastActivity !== null
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.outputShown ? strings.t("status.hideOutput") : strings.t("status.showOutput")
        onClicked: root.outputShown = !root.outputShown
      }
    }

    Text {
      visible: root.outputShown && root.model.lastActivity !== null
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WrapAnywhere
      maximumLineCount: 16
      elide: Text.ElideRight
      text: root.model.logText !== "" ? root.model.logText : strings.t("status.noOutput")
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }
  }

  // ---- rows
  // One look: its name, whether it is installed, and the button that switches to it (after a confirmation).
  component LookRow: Column {
    id: lookRow
    property string name: ""
    property string title: ""
    property string installState: ""
    property bool current: false
    property string sourceGit: ""
    property string sourceCommit: ""
    property string stockMeta: ""
    readonly property bool asking: root.confirmLook === name
    spacing: Style.space(6)

    Item {
      width: parent.width
      height: Math.max(labels.implicitHeight, switchButton.implicitHeight)
      Column {
        id: labels
        anchors.left: parent.left
        anchors.right: switchButton.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(1)
        Text {
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: lookRow.title
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: lookRow.name === "stock" ? strings.t("look.stockHint").arg(lookRow.stockMeta)
            : lookRow.installState === "installed" ? strings.t("look.installed")
            : lookRow.installState === "missing" ? strings.t("look.missing") : strings.t("look.foreign")
          color: lookRow.installState === "foreign" ? root.warn : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
      Text {
        id: currentMark
        visible: lookRow.current
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: strings.t("look.current")
        color: Commons.Color.accent
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }
      ActionButton {
        id: switchButton
        visible: !lookRow.current
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("look.switch")
        enabled: !root.busy && lookRow.installState !== "foreign"
        onClicked: root.confirmLook = lookRow.asking ? "" : lookRow.name
      }
    }

    // The question: this changes the whole desktop.
    BorderSurface {
      visible: lookRow.asking && !lookRow.current
      width: parent.width
      height: question.implicitHeight + answers.implicitHeight + Style.space(28)
      color: Style.normalFillFor(root.foreground, Commons.Color.accent)
      borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)
      radius: Style.cornerRadius
      Column {
        anchors.fill: parent
        anchors.margins: Style.space(10)
        spacing: Style.space(8)
        Text {
          id: question
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: lookRow.name === "stock" ? strings.t("look.confirmStock")
            : lookRow.installState === "installed" ? strings.t("look.confirmSwitch").arg(lookRow.title)
            : strings.t("look.confirmInstall").arg(lookRow.title).arg(lookRow.sourceGit).arg(lookRow.sourceCommit.slice(0, 12))
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
        Row {
          id: answers
          spacing: Style.space(6)
          ActionButton {
            text: strings.t("look.confirm")
            enabled: !root.busy
            onClicked: root.model.setLook(lookRow.name)
          }
          ActionButton { text: strings.t("look.cancel"); onClicked: root.confirmLook = "" }
        }
      }
    }
  }

  // One theme that is installed and not dressed: its name and mode, the button, or why it cannot be dressed.
  component UndressedRow: Column {
    id: undressedRow
    property var record: ({})
    readonly property bool blocked: record.canDress === false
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

  // One dressed theme: what it is made from, what is wrong with it, and what can be done.
  component ThemeRow: Column {
    id: themeRow
    property var record: ({})
    readonly property bool removing: root.confirmRemove === record.name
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
