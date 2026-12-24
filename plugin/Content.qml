import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Validate.js" as Validate
import "Scroll.js" as Scroll

// The card of the panel: a header, the page (a PageStack: the main page, and room for drill-in pages), and a footer that says
// what runs and how the last thing went. It shows what Model read from omalook and calls Model's actions; it keeps nothing
// but what is being asked and which details are open. Tab and Shift+Tab walk the controls (the look cards are one stop, the
// arrows move among them), Enter or Space press, Escape closes the question, then a drill-in page, then the card.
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
  readonly property bool acting: model.acting
  // An action (and the reading that follows it) dims the page; a plain read does not, or it would flicker at every opening.
  readonly property bool dimmed: acting && model.loaded
  readonly property var looks: model.status ? model.status.looks : []
  readonly property bool stock: model.loaded && Validate.isStock(model.status.look)
  // first read pending: grey blocks; first read failed: the error page
  readonly property bool skeleton: !model.loaded && model.readError === ""
  readonly property bool errored: !model.loaded && model.readError !== ""
  readonly property alias pages: pageStack
  readonly property alias picker: lookPicker
  readonly property alias scroller: flick
  readonly property alias footerLine: footer
  readonly property alias refreshButton: refreshButton
  readonly property alias retryButton: retryButton
  readonly property alias extrasLink: extrasLinkRow
  readonly property alias accentRow: accentChooser
  readonly property alias colourGrid: colourGrid
  readonly property alias themesLink: themesLinkButton
  readonly property Item themesPage: pageStack.drillPage
  readonly property Item extrasPage: pageStack.drillPage
  readonly property int mainTileMax: 6

  // What is being asked, and whether the output is open. Closing the panel does not forget it; running anything does.
  property string confirmLook: ""
  property string confirmRemove: ""      // the key of the theme asked about ("Remove…"), or ""
  property bool outputShown: false
  property bool errorDetailsShown: false
  // A success stays in the footer this long (ms); a failure stays until the next command.
  property int doneMs: 4000
  property bool doneVisible: false
  // The control to give the keyboard back to when a command ends.
  property Item returnItem: null

  implicitWidth: Style.space(520)
  implicitHeight: pageStack.implicitHeight + (footer.visible ? footer.height + Style.spacing.xl : 0)

  // Escape closes what was opened last: the question (or the field of Custom…), then a drill-in page, then the card.
  function closeOne() {
    if (confirmLook !== "") { confirmLook = ""; lookPicker.takeFocus(); return "question" }
    if (confirmRemove !== "") { confirmRemove = ""; return "question" }
    if (pageStack.drilled) { confirmRemove = ""; pageStack.pop(); (drillOpener ? drillOpener : themesLinkButton).forceActiveFocus(); return "page" }
    if (accentChooser.closeField()) return "question"
    closeRequested()
    return "card"
  }
  Keys.onEscapePressed: root.closeOne()

  function labelOf(info) { return info.label ? info.label : (info.title ? info.title : info.name) }
  function lookLabel(name) {
    if (Validate.isStock(name)) return strings.t("look.stock")
    for (var i = 0; i < looks.length; i++) if (looks[i].name === name) return labelOf(looks[i])
    return name
  }

  // ---- the colours grid
  readonly property string lookName: model.loaded ? lookLabel(model.status.look) : ""
  // the look's own Dark and Light, as tiles
  readonly property var ownEntries: {
    var info = model.lookInfo
    if (!model.lookInstalled || !info || !info.ownThemes) return []
    var out = []
    var inUse = model.status.activeTheme
    var kinds = [["dark", strings.t("colours.ownDark")], ["light", strings.t("colours.ownLight")]]
    for (var i = 0; i < kinds.length; i++) {
      var t = info.ownThemes[kinds[i][0]]
      if (!t || typeof t.name !== "string" || Validate.themeName(t.name) === "") continue
      out.push({ key: "own:" + kinds[i][0], source: t.name, label: kinds[i][1].arg(lookName), origin: "user", preview: null,
                 palette: t.palette, dressed: true, useName: t.name, canDress: false, active: inUse === t.name, own: true, blocked: false,
                 reason: "", isNew: false, stale: false, gone: false, links: 0, modulesStale: false })
    }
    return out
  }
  // the look's own themes by folder name: what the accent row calls them
  readonly property var ownLabels: {
    var out = {}
    ownEntries.forEach(function(e) { out[e.source] = e.label })
    return out
  }
  readonly property var tiles: Validate.mainTiles(ownEntries, model.themes, mainTileMax)
  readonly property bool accentShown: model.loaded && model.canAccent
  readonly property bool coloursShown: model.loaded && model.lookInstalled && tiles.length > 0
  // the theme whose command runs now (the activity names it as the footer says it)
  readonly property string workingTheme: model.activity && ["use", "redress", "remove"].indexOf(model.activity.kind) >= 0 ? model.activity.arg : ""

  // The Themes page is a drill-in of the main one.
  Component {
    id: themesPageComp
    ThemesPage {
      model: root.model
      lookLabel: root.lookName
      workingLabel: root.workingTheme
      confirmRemove: root.confirmRemove
      foreground: root.foreground
      fontFamily: root.fontFamily
      onBack: { root.confirmRemove = ""; root.closeOne() }
      onFindMore: Qt.openUrlExternally(root.findMoreUrl)
      onRemoveAsked: function(key) { root.confirmRemove = key }
      onRemoveCancelled: root.confirmRemove = ""
    }
  }
  readonly property url findMoreUrl: "https://omarchy.org/themes/"
  // the control that opened the page, which gets the keyboard back when the page closes
  property Item drillOpener: null
  function openThemes() { confirmRemove = ""; drillOpener = themesLinkButton; pageStack.push(themesPageComp) }

  // The Extras page is the other drill-in.
  Component {
    id: extrasPageComp
    ExtrasPage {
      model: root.model
      lookLabel: root.lookName
      foreground: root.foreground
      fontFamily: root.fontFamily
      onBack: root.closeOne()
    }
  }
  function openExtras() { confirmRemove = ""; drillOpener = extrasLinkRow; pageStack.push(extrasPageComp) }
  // what is on, in words: "Taskbar", "Taskbar and Alt+Tab switcher", "Taskbar, Floating windows and 3 more"
  readonly property string extrasSummary: {
    var on = model.extras.filter(function(e) { return e.state === "on" }).map(Validate.extraLabel)
    if (on.length === 0) return strings.t("extras.allOff")
    if (on.length === 1) return on[0]
    if (on.length === 2) return strings.t("list.and").arg(on[0]).arg(on[1])
    return strings.t("list.andMore").arg(on[0] + ", " + on[1]).arg(Commons.I18n.formatNumber(on.length - 2))
  }

  // "Windows 11 · Eighties Diva": the look, and the colours in use
  readonly property string caption: {
    if (!model.loaded) return ""
    var st = model.status
    var info = st.activeThemeInfo
    var source = info && info.dressed && info.source ? info.source : st.activeTheme
    var colours = source ? Validate.prettyName(source) : ""
    var name = lookLabel(st.look)
    return colours !== "" ? name + " · " + colours : name
  }

  function activityLabel(activity) {
    if (!activity) return ""
    var name = activity.kind === "look" ? lookLabel(activity.arg) : activity.arg
    var text = strings.t("activity." + activity.kind)
    return text.indexOf("%1") < 0 ? text : text.arg(name)
  }
  // The footer line: the look, a theme and an extra have words of their own, the rest use one wording
  function statusLine(activity, code, busy) {
    var kind = activity ? activity.kind : ""
    var on = kind === "extraOn"
    var isExtra = on || kind === "extraOff"
    var name = kind === "look" ? lookLabel(activity.arg) : (kind === "use" || isExtra ? activity.arg : "")
    var label = activityLabel(activity)
    if (busy) {
      if (kind === "look") return strings.t("status.switching").arg(name)
      if (isExtra) return (on ? strings.t("status.turningOn") : strings.t("status.turningOff")).arg(name)
      return activity ? strings.t("status.working").arg(label) : ""
    }
    if (code === 124 || code === 137) return strings.t("status.timedOut").arg(label)
    if (code === model.codeInterrupted) return strings.t("status.interrupted").arg(label)
    if (code === 0) {
      if (kind === "look" || kind === "use") return strings.t("status.inUse").arg(name)
      if (isExtra) return (on ? strings.t("status.isOn") : strings.t("status.isOff")).arg(name)
      return strings.t("status.done").arg(label)
    }
    if (kind === "look") return strings.t("status.couldntSwitch").arg(name)
    if (kind === "use") return strings.t("status.couldntUse").arg(name)
    if (isExtra) return (on ? strings.t("status.couldntTurnOn") : strings.t("status.couldntTurnOff")).arg(name)
    return strings.t("status.failed").arg(label)
  }

  Connections {
    target: root.model
    function onActivityChanged() {
      root.confirmLook = ""
      root.confirmRemove = ""
      if (root.model.activity !== null && root.returnItem === null && root.Window.window) root.returnItem = root.Window.window.activeFocusItem
    }
    function onLastActivityChanged() { Qt.callLater(root.noteResult) }
    // A control that was pressed is disabled while its command runs, and a disabled control gives up the keyboard: give it
    // back to what was pressed (or to the card), so Tab and Escape still work when the command ends.
    function onBusyChanged() { if (!root.model.busy && root.shown) Qt.callLater(root.restoreFocus) }
  }
  function noteResult() {
    doneVisible = model.lastActivity !== null && model.lastCode === 0
    if (doneVisible) doneTimer.restart(); else doneTimer.stop()
  }
  Timer {
    id: doneTimer
    interval: root.doneMs
    onTriggered: { root.doneVisible = false; root.outputShown = false }
  }
  function restoreFocus() {
    var target = returnItem && returnItem.visible && returnItem.enabled ? returnItem : null
    returnItem = null
    if (target === lookPicker) lookPicker.takeFocus()
    else if (target) target.forceActiveFocus()
    else if (!root.activeFocus) root.forceActiveFocus()
  }

  // Keep the control that has the keyboard in view, on the main page or on the page drilled into.
  function reveal(item) {
    if (!Scroll.revealIn(flick, item, Style.spacing.lg) && pageStack.drillPage) Scroll.revealIn(pageStack.drillPage.scroller, item, Style.spacing.lg)
  }
  Connections {
    target: root.Window.window
    ignoreUnknownSignals: true
    function onActiveFocusItemChanged() { root.reveal(root.Window.window.activeFocusItem) }
  }
  // The look cards are one focus stop: the card under the arrow keys is the one kept in view (a mouse that hovers one moves nothing).
  Connections {
    target: lookPicker
    function onCursorChanged() { Qt.callLater(function() { if (lookPicker.activeFocus && !lookPicker.pointer) root.reveal(lookPicker.cardAt(lookPicker.cursor)) }) }
  }

  component Block: Rectangle {
    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
    radius: Style.cornerRadius
  }

  // ---- the page
  PageStack {
    id: pageStack
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.bottom: footer.visible ? footer.top : parent.bottom
    anchors.bottomMargin: footer.visible ? Style.spacing.xl : 0
    mainImplicitHeight: flick.contentHeight
    opacity: root.dimmed ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }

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

        // ---- header: what this is, and what is in use
        Item {
          id: header
          visible: !root.errored
          width: parent.width
          height: tile.height

          Rectangle {
            id: tile
            width: Style.spacing.controlHeight + Style.spacing.lg
            height: width
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, Commons.Color.accent)
            border.width: Math.max(1, Style.normalBorderWidth)
            border.color: Style.normalBorderFor(root.foreground, Commons.Color.accent)
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "󰏘"
              color: Commons.Color.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.iconLarge
            }
          }
          Column {
            anchors.left: tile.right
            anchors.leftMargin: Style.spacing.xxl
            anchors.right: refreshButton.left
            anchors.rightMargin: Style.spacing.xxl
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.xxs
            Text {
              width: parent.width
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: strings.t("panel.title")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              font.bold: true
            }
            Text {
              width: parent.width
              visible: text !== ""
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: root.caption
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
          PanelActionButton {
            id: refreshButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            size: tile.width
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

        Text {
          visible: root.model.loaded && root.model.readError !== ""
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.model.readError === "" ? "" : strings.t(root.model.readError)
          color: root.warn
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        // ---- the first read has not come back: the shape of the page, in grey
        Column {
          id: skeleton
          visible: root.skeleton
          width: parent.width
          spacing: Style.spacing.xxl
          Block { width: Style.space(60); height: Style.font.caption }
          Row {
            spacing: Style.spacing.lg
            Repeater {
              model: 3
              Column {
                spacing: Style.spacing.md
                Block { width: (skeleton.width - Style.spacing.lg * 2) / 3; height: width * 0.6 }
                Block { width: parent.width * 0.6; height: Style.font.bodySmall }
              }
            }
          }
          Block { width: parent.width * 0.7; height: Style.font.caption }
        }

        // ---- the first read failed
        Column {
          id: errorPage
          visible: root.errored
          width: parent.width
          spacing: Style.spacing.xl
          topPadding: Style.spacing.huge
          bottomPadding: Style.spacing.huge
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: "󰀦"
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.displayLarge
          }
          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: strings.t("error.title")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            font.bold: true
          }
          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: strings.t("error.body")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.spacing.lg
            PrimaryButton {
              id: retryButton
              foreground: root.foreground
              fontFamily: root.fontFamily
              text: strings.t("error.retry")
              enabled: !root.busy
              onClicked: root.model.refresh()
            }
            Button {
              id: errorDetailsButton
              bordered: true
              focusable: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              text: strings.t("status.showOutput")
              onClicked: root.errorDetailsShown = !root.errorDetailsShown
            }
          }
          Text {
            visible: root.errorDetailsShown
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: root.model.readError === "" ? "" : strings.t(root.model.readError)
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        // ---- the look
        PanelSectionHeader {
          visible: root.model.loaded
          width: parent.width
          text: strings.t("look.header").toUpperCase()
          font.letterSpacing: 1.2
          foreground: root.foreground
          fontFamily: root.fontFamily
        }
        LookPicker {
          id: lookPicker
          visible: root.model.loaded
          width: parent.width
          enabled: !root.busy
          looks: root.looks
          current: root.model.status ? root.model.status.look : ""
          busy: root.busy
          workingLook: root.model.activity && root.model.activity.kind === "look" ? root.model.activity.arg : ""
          confirmLook: root.confirmLook
          foreground: root.foreground
          fontFamily: root.fontFamily
          onChosen: function(name) { root.confirmLook = name }
          onConfirmed: function(name) { root.returnItem = lookPicker; root.model.setLook(name) }
          onCancelled: { root.confirmLook = ""; lookPicker.takeFocus() }
        }
        Text {
          visible: root.model.loaded
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.stock ? strings.t("look.stockHint") : strings.t("look.hint")
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        // ---- the colours: the look's own two, the theme in use, the best of the others, and the way in to all of them
        PanelSectionHeader {
          visible: root.coloursShown
          width: parent.width
          text: strings.t("colours.header").toUpperCase()
          font.letterSpacing: 1.2
          foreground: root.foreground
          fontFamily: root.fontFamily
        }
        ThemeGrid {
          id: colourGrid
          visible: root.coloursShown
          width: parent.width
          enabled: !root.busy
          entries: root.tiles
          model: root.model
          roots: root.model.themeRoots
          lookLabel: root.lookName
          workingLabel: root.workingTheme
          confirmRemove: root.confirmRemove
          scroller: flick
          foreground: root.foreground
          fontFamily: root.fontFamily
          onRemoveAsked: function(key) { root.confirmRemove = key }
          onRemoveCancelled: root.confirmRemove = ""
        }
        Item {
          width: parent.width
          height: themesLinkButton.height
          visible: root.coloursShown && root.model.canDress
          Button {
            id: themesLinkButton
            anchors.right: parent.right
            bordered: true
            focusable: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            enabled: !root.busy
            opacity: enabled ? 1 : 0.45
            text: strings.t("colours.all").arg(Commons.I18n.formatNumber(root.model.themes.length)) + "  ›"
            onClicked: root.openThemes()
          }
        }

        // ---- the accent colour
        PanelSectionHeader {
          visible: root.accentShown
          width: parent.width
          text: strings.t("accent.header").toUpperCase()
          font.letterSpacing: 1.2
          foreground: root.foreground
          fontFamily: root.fontFamily
        }
        AccentRow {
          id: accentChooser
          visible: root.accentShown
          width: parent.width
          enabled: !root.busy
          model: root.model
          ownLabels: root.ownLabels
          foreground: root.foreground
          fontFamily: root.fontFamily
          onSubmitted: root.returnItem = accentChooser.group
        }

        // ---- the extras: one row that opens their page
        ExtrasLink {
          id: extrasLinkRow
          visible: root.model.loaded && root.model.extras.length > 0
          width: parent.width
          enabled: !root.busy
          summary: root.extrasSummary
          foreground: root.foreground
          fontFamily: root.fontFamily
          onOpened: root.openExtras()
        }
      }
    }
  }

  // ---- the footer: what is running, what the last action said
  StatusFooter {
    id: footer
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.rightMargin: Style.spacing.xl
    anchors.bottom: parent.bottom
    visible: root.acting || (root.model.lastActivity !== null && (root.model.lastCode !== 0 || root.doneVisible || root.outputShown))
    busy: root.acting
    failed: !root.acting && root.model.lastActivity !== null && root.model.lastCode !== 0
    text: root.statusLine(root.acting ? root.model.activity : root.model.lastActivity, root.model.lastCode, root.acting)
    details: (root.model.lastCode === root.model.codeInterrupted ? strings.t("status.interruptedNote") + "\n"
      : root.model.lastCode !== 0 ? strings.t("status.exit").arg(Commons.I18n.formatNumber(root.model.lastCode)) + "\n" : "")
      + (root.model.logText !== "" ? root.model.logText : strings.t("status.noOutput"))
    detailsAvailable: !root.acting && root.model.lastActivity !== null
    detailsShown: root.outputShown
    detailsLabel: root.outputShown ? strings.t("status.hideOutput") : strings.t("status.showOutput")
    foreground: root.foreground
    fontFamily: root.fontFamily
    onDetailsToggled: { root.outputShown = !root.outputShown; if (root.outputShown) doneTimer.stop(); else if (root.doneVisible) doneTimer.restart() }
  }
}
