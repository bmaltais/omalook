import QtQuick
import Quickshell
import Quickshell.Io
import QtQuick.Controls
import QtTest
import qs.Commons
import qs.Commons as Commons
import "omalook-panel"
import "omalook-panel/Validate.js" as Validate

// The panel's card, loaded in a scratch shell (tests/panel/run.sh) with a stub omalook, offscreen: a scenario of steps (PANEL_SCENARIO)
// that calls the model the way the buttons do and checks what was run (the stub records every argv) and what the model then
// knows. Prints "TEST ok|FAIL: ..." lines and "TEST DONE". With PANEL_OUT set it also saves pictures of the card.
ShellRoot {
  id: root

  readonly property string scenario: Quickshell.env("PANEL_SCENARIO") || "windows"
  readonly property string stateDir: Quickshell.env("PANEL_STATE") || ""
  readonly property string outDir: Quickshell.env("PANEL_OUT") || ""
  // a height for the card's page, in px, when a scenario needs it short enough to scroll (0: as tall as the page wants)
  readonly property int viewport: Number(Quickshell.env("PANEL_VIEWPORT")) || 0
  property int failures: 0
  property int closed: 0

  FloatingWindow {
    id: win
    implicitWidth: 520
    implicitHeight: 2100
    color: Commons.Color.background
    // the card, as the panel's window paints it behind the content (the pictures include it)
    Rectangle {
      id: card
      width: parent.width
      height: panel.height + Style.spacing.panelPadding * 2
      color: Commons.Color.popups.background
      Content {
        id: panel
        x: Style.spacing.panelPadding
        y: Style.spacing.panelPadding
        width: parent.width - Style.spacing.panelPadding * 2
        height: root.viewport > 0 ? root.viewport : Math.min(implicitHeight, win.height - Style.spacing.panelPadding * 2)
        foreground: Commons.Color.foreground
        onCloseRequested: root.closed++
      }
    }
  }
  TestCase { id: kt; name: "k"; when: false }
  // A drill-in page for PageStack (the real ones come in later steps)
  Component { id: testPage; Rectangle { implicitHeight: 120; color: "#334455" } }

  FileView { id: callsFile; path: root.stateDir + "/calls.jsonl"; blockLoading: true; printErrors: false }

  function calls() {
    callsFile.reload()
    callsFile.waitForJob()
    var text = String(callsFile.text() || "").trim()
    return text === "" ? [] : text.split("\n").map(function(l) { return JSON.parse(l) })
  }
  function last() { var c = calls(); return c.length ? JSON.stringify(c[c.length - 1]) : "none" }

  function check(ok, what) {
    console.log("TEST " + (ok ? "ok" : "FAIL") + ": " + what)
    if (!ok) failures++
  }

  // ---- the steps
  property var queue: []
  property var current: null
  property real since: 0
  property bool grabbed: false

  function step(name, run, until, verify, timeout) { queue.push({ name: name, run: run || function() {}, until: until || function() { return true }, verify: verify || function() {}, timeout: timeout || 8000 }) }
  function idle() { return !panel.model.busy }
  // An action: run it, wait for it and for the data to be read again, then the last command must be `expected`.
  function action(name, fn, expected) {
    var before = null
    step(name, function() { before = panel.model.lastActivity; check(fn() === true, name + ": accepted") }, function() { return root.idle() && panel.model.lastActivity !== before },
         function() { check(root.last() === JSON.stringify(expected), name + ": ran " + JSON.stringify(expected) + " (got " + root.last() + ")") })
  }
  function refused(name, fn) {
    var before = 0
    step(name, function() { before = root.calls().length; check(fn() === false, name + ": refused") }, null, function() { check(root.calls().length === before, name + ": ran nothing") })
  }
  // press a card the way a click does, and the button of the question the way a click does
  function pressCard(index) { panel.picker.cardAt(index).activated() }
  function pressSwitch() { panel.picker.box.primary.clicked(); return true }
  function labels() { var out = []; for (var i = 0; i < panel.picker.entries.length; i++) out.push(panel.picker.cardAt(i).label); return out.join(",") }
  function grab(file) {
    // wait for the fade of a busy page to end first
    step("settle for " + file, null, function() { return Math.abs(panel.pages.opacity - (panel.dimmed ? 0.45 : 1)) < 0.01 && panel.picker.box.settled && panel.pages.progress === (panel.pages.drilled ? 1 : 0) })
    step("picture " + file, function() {
      root.grabbed = false
      if (root.outDir === "") { root.grabbed = true; return }
      card.grabToImage(function(result) { result.saveToFile(root.outDir + "/" + file.replace(/\.png$/, root.suffix + ".png")); root.grabbed = true })
    }, function() { return root.grabbed })
  }

  Timer {
    interval: 40
    running: true
    repeat: true
    onTriggered: {
      if (root.current) {
        if (root.current.until()) { root.current.verify(); root.current = null }
        else if (Date.now() - root.since > root.current.timeout) { root.check(false, "timeout in " + root.current.name); root.current = null }
        else return
      }
      if (root.queue.length === 0) {
        console.log("TEST DONE " + root.failures)
        Qt.quit()
        return
      }
      root.current = root.queue.shift()
      root.since = Date.now()
      root.current.run()
    }
  }

  function ready() { return panel.model.loaded && root.idle() }

  // a scenario that ends in -light runs with a light panel theme (run.sh puts one in the scratch home); its pictures end in -light
  readonly property bool light: /-light$/.test(scenario)
  readonly property string kind: scenario.replace(/-light$/, "")
  readonly property string suffix: light ? "-light" : ""
  Component.onCompleted: {
    if (kind === "colours") colours()
    else if (kind === "accent") accentScenario()
    else if (kind === "accent-busy") accentBusy()
    else if (kind === "extras") extrasScenario()
    else if (kind === "extras-busy") extrasBusy()
    else if (scenario === "nodress") nodress()
    else if (kind === "themes" || kind === "themes30" || kind === "themes0") themesPage()
    else if (scenario === "windows") windows()
    else if (scenario === "one") one()
    else if (scenario === "macos") macos()
    else if (scenario === "fail") fail()
    else if (scenario === "nobin") nobin()
    else if (scenario === "slow") slow()
    else if (scenario === "stock") stockLook()
    else if (scenario === "busy") busyLook()
    else if (scenario === "keys") keys()
    else if (scenario === "detach") detach()
    else if (scenario === "twomodels") twomodels()
    else if (scenario === "timeout") timeout()
    else if (scenario === "finished") finished()
    else if (scenario === "interrupted") interrupted()
    else if (scenario === "old") old()
    else if (scenario === "reread") reread()
    else if (scenario.indexOf("scale") === 0 || scenario === "scroll9") scale()
  }

  function windows() {
    step("open", function() { panel.shown = true }, root.ready, function() {
      var m = panel.model
      check(m.status.look === "windows" && m.lookInfo.name === "windows", "the current look is windows")
      check(m.lookInstalled && m.canDress && m.canAccent, "the windows look can dress and set an accent")
      check(m.dressed.length === 3 && m.dressed[0].name === "windows-frost", "three dressed themes were read")
      check(m.accent !== null && m.accent.mode === "wallpaper" && m.accent.base === "#eeaf6e" && m.accent.themes.length === 3, "the accent was read")
      check(m.readError === "", "no read error")
      var names = function(list) { return list.map(function(r) { return r.name }).join(",") }
      check(names(m.available) === "aether,broken-theme,frost,mine,nord,rose-pine,tokyo-night,zen", "the installed themes were read, and a name that starts with a dash was dropped: " + names(m.available))
      check(m.themes.map(function(t) { return t.key }).join(",") === "source:aether,source:broken-theme,source:frost,source:mine,source:nord,source:rose-pine,source:tokyo-night,source:zen,dressed:windows-sleighride", "one entry for each source theme, and one for the dressed theme whose source is gone: " + m.themes.map(function(t) { return t.key }).join(","))
      check(m.newCount === 2, "two of yours are new, and can be styled: " + m.newCount)
      check(m.staleCount === 1, "one dressed theme has an updated source")
      var redress = m.lookInfo.extras.filter(function(x) { return x.name === "redress" })[0]
      check(redress && redress.state === "off" && redress.description.indexOf("windows-THEME") >= 0, "the redress extra comes with its description")
    })
    step("the look cards come from the JSON", null, null, function() {
      var p = panel.picker
      check(root.labels() === "macOS,Windows 11,Omarchy", "three cards, named by the JSON (and Omarchy for stock): " + root.labels())
      check(p.cardAt(1).selected && !p.cardAt(0).selected && !p.cardAt(2).selected, "only the look in use is selected")
      check(p.cardAt(1).tagline === "Taskbar at the bottom, Start menu, snapping" && p.cardAt(2).tagline === "Omarchy's own style", "taglines: " + p.cardAt(1).tagline)
      check(p.cardAt(1).picture.drawn === "taskbar-bottom" && p.cardAt(0).picture.drawn === "menubar-dock" && p.cardAt(2).picture.drawn === "tiled", "each is drawn in the layout its manifest names (Omarchy: tiled)")
      check(p.cardAt(1).scheme !== null && p.cardAt(1).picture.colours.accent.toString() === "#e85260", "an installed look is drawn in its own colours")
      check(p.cardAt(0).scheme === null && p.cardAt(0).picture.colours.accent.toString() === p.cardAt(0).picture.fallbacks["menubar-dock"].accent, "a look that is not installed is drawn in fallback colours")
      check(p.cardAt(0).needsDownload && !p.cardAt(1).needsDownload, "only the missing one says it downloads first")
      check(panel.caption === "Windows 11 · Frost", "the caption names the look and the colours: " + panel.caption)
      check(!panel.skeleton && !panel.errored && !panel.stock, "neither skeleton, error nor stock")
    })
    grab("windows.png")
    step("a click on the look in use does nothing", function() { root.pressCard(1) }, null, function() {
      check(panel.confirmLook === "" && !panel.picker.box.open && root.calls().length === 0, "no question, nothing ran")
    })
    step("a click on another look asks first", function() { root.pressCard(0) }, function() { return panel.picker.box.settled }, function() {
      var b = panel.picker.box
      check(panel.confirmLook === "macos" && b.open, "the question is open for macos")
      check(b.title === "Switch to macOS?", "its title: " + b.title)
      check(b.note.indexOf("https://example.invalid/omatosh") >= 0 && b.note.indexOf("a92daa95505a") >= 0 && b.note.indexOf("trust") >= 0, "it names the source, the commit and the trust: " + b.note)
      check(root.calls().length === 0, "nothing ran yet")
    })
    grab("windows-confirm.png")
    step("Escape cancels it", function() { check(panel.closeOne() === "question", "Escape closed the question") }, null, function() {
      check(panel.confirmLook === "" && !panel.picker.box.open && root.calls().length === 0, "closed, and nothing ran")
    })
    step("the order of Escape", function() {
      panel.confirmLook = "macos"
      panel.pages.push(testPage)
    }, function() { return panel.pages.progress === 1 }, function() {
      check(panel.pages.implicitHeight === 120 && panel.pages.drilled, "the drill-in page is shown, and the stack is as tall as it")
      var order = []
      order.push(panel.closeOne()); order.push(panel.closeOne())
      var before = root.closed
      order.push(panel.closeOne())
      check(order.join(",") === "question,page,card" && root.closed === before + 1, "Escape closes the question, then the page, then the card: " + order.join(","))
    })
    step("back on the main page", null, function() { return panel.pages.progress === 0 }, function() { check(!panel.pages.drilled && panel.pages.implicitHeight === panel.pages.mainImplicitHeight, "the main page is back") })
    step("ask again", function() { root.pressCard(0) }, function() { return panel.confirmLook === "macos" }, null)
    action("a look that is not installed asks for --yes", function() { return root.pressSwitch() }, ["omalook", "set", "macos", "--yes"])
    step("the result", null, null, function() {
      check(panel.model.status.look === "macos" && panel.model.canDress, "macos can dress, as omatosh reports now")
      check(panel.footerLine.visible && !panel.footerLine.failed && panel.footerLine.text === "macOS is in use", "the footer says so: " + panel.footerLine.text)
      check(panel.picker.activeFocus, "the keyboard is back on the look cards")
      check(panel.picker.cardAt(0).selected && !panel.picker.cardAt(1).selected, "macos is the one selected now")
    })
    step("an installed look", function() { root.pressCard(1) }, function() { return panel.confirmLook === "windows" }, null)
    action("an installed look needs no --yes", function() { return root.pressSwitch() }, ["omalook", "set", "windows"])
    step("stock asks too", function() { root.pressCard(2) }, function() { return panel.confirmLook === "stock" }, function() {
      check(panel.picker.box.title === "Go back to Omarchy?" && panel.picker.box.note === "", "go back to Omarchy: " + panel.picker.box.title)
    })
    action("stock", function() { return root.pressSwitch() }, ["omalook", "set", "stock"])
    step("stock is the same page, with Omarchy marked", null, null, function() {
      check(panel.stock && panel.picker.entries.length === 3 && panel.picker.cardAt(2).selected && !panel.picker.cardAt(1).selected, "three cards, Omarchy marked: " + root.labels())
    })
    action("back to windows", function() { return panel.model.setLook("windows") }, ["omalook", "set", "windows"])
    step("keep a result on show long enough for the pictures", function() { panel.doneMs = 1500; panel.outputShown = true }, null, null)
    action("extras off", function() { return panel.model.setExtra("floating", false) }, ["omalook", "extras", "off", "floating"])
    step("what the extras action left", null, null, function() {
      var m = panel.model
      check(m.lastCode === 0, "it succeeded")
      check(m.logText.indexOf("stub omalook: extras off floating") >= 0 && m.logText.indexOf("stub warning on stderr") >= 0, "its output is kept: " + m.logText)
      var e = m.lookInfo.extras.filter(function(x) { return x.name === "floating" })[0]
      check(e.state === "off", "the data was read again: floating is " + e.state)
    })
    grab("windows-log.png")
    action("extras on", function() { return panel.model.setExtra("switcher", true) }, ["omalook", "extras", "on", "switcher"])

    // what is typed or listed never becomes an option or a command
    var entry = function(key) { return panel.model.themes.filter(function(t) { return t.key === key })[0] }
    var fake = function(more) { return Object.assign({ key: "x", source: "x", label: "X", useName: "", canDress: true, dressed: false, active: false, own: false, gone: false }, more) }
    refused("a theme that starts with a dash", function() { return panel.model.useEntry(fake({ source: "-x" })) })
    refused("a dressed theme with a slash", function() { return panel.model.useEntry(fake({ useName: "a/b", dressed: true })) })
    refused("remove of a dotted name", function() { return panel.model.removeEntry(fake({ useName: ".hidden", dressed: true })) })
    refused("remove of the theme in use", function() { return panel.model.removeEntry(entry("source:frost")) })
    refused("remove of a look's own theme", function() { return panel.model.removeEntry(fake({ useName: "omadows", dressed: true, own: true })) })
    refused("use of a theme that cannot be styled", function() { return panel.model.useEntry(entry("source:broken-theme")) })
    refused("a URL that is an option", function() { return panel.model.installTheme("--help") })
    refused("a URL with a space", function() { return panel.model.installTheme("https://x.invalid/y z") })
    refused("a URL with a newline", function() { return panel.model.installTheme("https://x.invalid/y\n--no-switch") })
    refused("an accent that is no colour", function() { return panel.model.applyAccent("red") })
    refused("an accent with a second option", function() { return panel.model.applyAccent("#e81123 --reset") })
    refused("a look with a space", function() { return panel.model.setLook("a b") })
    refused("an extra with a semicolon", function() { return panel.model.setExtra("x;y", true) })
    refused("refresh of a theme whose source is gone", function() { return panel.model.refreshEntry(entry("dressed:windows-sleighride")) })
    refused("refresh of a theme that is not dressed", function() { return panel.model.refreshEntry(entry("source:zen")) })
    action("a theme name full of shell syntax stays one argument", function() { return panel.model.useEntry(fake({ source: "$(touch pwned) ; `id` 'q'" })) }, ["omalook", "dress", "$(touch pwned) ; `id` 'q'", "--use"])
    action("use a dressed theme", function() { return panel.model.useEntry(entry("source:nord")) }, ["omarchy", "theme", "set", "windows-nord"])
    step("the theme in use changed", null, null, function() {
      check(panel.model.status.activeTheme === "windows-nord" && entry("source:nord").active && !entry("source:frost").active, "Nord is the one in use now")
      check(panel.footerLine.text === "Nord is in use", "the footer names it: " + panel.footerLine.text)
    })
    action("use a theme that is not dressed", function() { return panel.model.useEntry(entry("source:zen")) }, ["omalook", "dress", "zen", "--use"])
    step("it is dressed and in use", null, null, function() {
      check(entry("source:zen").dressed && entry("source:zen").active && !entry("source:nord").active, "Zen is dressed and in use")
      check(panel.footerLine.text === "Zen is in use", "the footer names it: " + panel.footerLine.text)
    })
    action("refresh from the original", function() { return panel.model.refreshEntry(entry("source:frost")) }, ["omalook", "dress", "frost"])
    action("remove", function() { return panel.model.removeEntry(entry("source:nord")) }, ["omalook", "dress", "--remove", "windows-nord"])
    step("it was read again", null, null, function() { check(!entry("source:nord").dressed && entry("source:nord").useName === "", "Nord is not dressed any more") })
    action("install", function() { return panel.model.installTheme("  https://github.com/erikrjohansson/omarchy-sleighride-theme  ") }, ["omalook", "dress", "--install", "https://github.com/erikrjohansson/omarchy-sleighride-theme"])
    refused("a theme named like an option", function() { return panel.model.useEntry(fake({ source: "--all" })) })
    action("update the dressed themes", function() { return panel.model.refreshStale() }, ["omalook", "dress", "--refresh-stale"])
    step("the update was read again", null, null, function() { check(panel.model.staleCount === 0 && panel.model.dressed[0].sourceUpdated === false, "no dressed theme has an updated source") })
    refused("update with nothing to update", function() { return panel.model.refreshStale() })
    step("some are new", function() { root.undress("aether") }, function() { return root.idle() }, function() { check(panel.model.newCount === 1, "one new theme: " + panel.model.newCount) })
    action("get the new ones ready", function() { return panel.model.dressAll() }, ["omalook", "dress", "--all"])
    step("it was read again", null, null, function() {
      check(panel.model.newCount === 0, "none is new now: " + panel.model.newCount)
    })
    refused("get them ready with none new", function() { return panel.model.dressAll() })
    action("accent", function() { return panel.model.applyAccent("E81123") }, ["omalook", "accent", "#e81123"])
    action("accent without #", function() { return panel.model.applyAccent("#00AAff") }, ["omalook", "accent", "#00aaff"])
    action("accent from the wallpaper", function() { return panel.model.accentFromWallpaper() }, ["omalook", "accent", "--from-wallpaper"])
    action("accent reset", function() { return panel.model.accentReset() }, ["omalook", "accent", "--reset"])
    step("one action at a time", function() {
      check(panel.model.accentReset() === true, "the first is accepted")
      check(panel.model.accentReset() === false && panel.model.setExtra("floating", true) === false, "a second one is refused while it runs")
    }, function() { return root.idle() && !panel.model.acting })
  }

  // Put a theme back to "not dressed" the way the fixture has it, to run Dress all on two (the stub keeps no history).
  function undress(name) {
    undressFile.path = root.stateDir + "/available.json"
    undressFile.reload()
    undressFile.waitForJob()
    var list = JSON.parse(undressFile.text())
    list.forEach(function(r) { if (r.name === name) r.dressed = false })
    undressFile.setText(JSON.stringify(list))
    undressFile.waitForJob()
    panel.model.refresh()
  }
  // The look files of a dressed theme are old again (the stub keeps no history).
  function restale(name) {
    undressFile.path = root.stateDir + "/dressed.json"
    undressFile.reload()
    undressFile.waitForJob()
    var list = JSON.parse(undressFile.text())
    list.forEach(function(r) { if (r.name === name) r.modulesStale = true })
    undressFile.setText(JSON.stringify(list))
    undressFile.waitForJob()
    panel.model.refresh()
  }
  FileView { id: undressFile; blockLoading: true; printErrors: false; atomicWrites: false }

  // One new theme that can be styled, one that cannot: the bar of the Themes page says "1 new theme", and Get them ready runs --all.
  function one() {
    step("open", function() { panel.shown = true }, root.ready, function() {
      var m = panel.model
      check(m.newCount === 1, "one new theme can be styled: " + m.newCount)
      var blocked = m.themes.filter(function(t) { return t.key === "source:broken-theme" })[0]
      check(blocked.blocked && !blocked.isNew && blocked.reason.indexOf("colors.toml") >= 0, "the other one says why it cannot")
    })
    step("the Themes page", function() { panel.themesLink.clicked() }, function() { return panel.pages.progress === 1 && panel.themesPage !== null }, function() {
      var bar = panel.themesPage.newBar
      check(bar.visible && panel.themesPage.newButton.visible, "the bar offers the new theme")
    })
    grab("themes-one.png")
    action("get it ready", function() { return panel.themesPage.model.dressAll() }, ["omalook", "dress", "--all"])
    step("it was read again", null, null, function() { check(panel.model.newCount === 0 && !panel.themesPage.newBar.children[0].visible, "no theme is new now") })
  }

  // ---- the colours grid and the Themes page
  function tileOf(grid, key) { var i = grid.indexOfKey(key); return i < 0 ? null : grid.tileAt(i) }
  function keysOf(grid) { return grid.entries.map(function(e) { return e.key }).join(",") }
  // A picture of the card with a tile's menu open over it: the menu is a popup in the window's overlay, which cannot be grabbed with the
  // card, so the card is saved (NAME.png) and the menu beside it (NAME.menu-X-Y.png, X and Y where it sits); run.sh puts them
  // together when ImageMagick is there.
  function grabMenu(file, key) {
    step("picture " + file, function() {
      root.grabbed = false
      if (root.outDir === "") { root.grabbed = true; return }
      var base = root.outDir + "/" + file.replace(/\.png$/, root.suffix)
      var tile = root.tileOf(panel.colourGrid, key)
      var at = tile.menuBox.mapToItem(card, 0, 0)
      card.grabToImage(function(result) {
        result.saveToFile(base + ".png")
        tile.menuBox.grabToImage(function(menu) { menu.saveToFile(base + ".menu-" + Math.round(at.x) + "-" + Math.round(at.y) + ".png"); root.grabbed = true })
      })
    }, function() { return root.grabbed })
  }

  // A look that cannot dress themes: the grid is its own Dark and Light, and there is no way into a Themes page.
  function nodress() {
    var g = panel.colourGrid
    step("open", function() { panel.shown = true }, root.ready, function() {
      check(!panel.model.canDress && panel.model.themes.length === 0 && root.keysOf(g) === "own:dark,own:light", "its own two tiles only: " + root.keysOf(g))
      check(g.visible && !panel.themesLink.visible, "no All themes")
      check(!panel.model.canAccent && !panel.accentShown && !panel.accentRow.visible, "no accent row: the look sets no accent")
      check(!g.entries[0].active && !g.entries[1].active, "neither is marked: the theme in use (windows-frost) is not one of its own")
    })
    grab("nodress.png")
  }

  // ---- the accent row
  function accentScenario() {
    var row = panel.accentRow
    var chip = function(k) { return row.chipAt(k) }
    var selected = function() { return row.keys.filter(function(k) { return chip(k).selected }).join(",") }
    var ran = 0
    var typeText = function(text) { row.field.text = ""; for (var i = 0; i < text.length; i++) kt.keyClick(text[i]) }
    step("open", function() { panel.shown = true }, root.ready, function() {
      check(panel.accentShown && row.visible && panel.model.canAccent, "the accent row is shown for a look that sets an accent")
      check(row.chips.length === 11 && row.keys.join(",") === "theme,wallpaper,blue,purple,pink,red,orange,yellow,green,graphite,custom", "two automatic chips, eight presets, Custom: " + row.keys.join(","))
      check(row.choice === "wallpaper" && selected() === "wallpaper", "the wallpaper chip is the one in use (the status says wallpaper): " + selected())
      check(row.captionItem.text === "From the wallpaper (#eeaf6e)", "the line under it names it: " + row.captionItem.text)
      check(chip("blue").hex === "#0078d4" && chip("graphite").hex === "#69797e" && chip("red").hex === "#e81123", "the presets are the Windows accent grid")
      check(chip("blue").width === 32 && chip("blue").swatch.width === 24, "a 32 px hit area around a 24 px swatch")
      check(!row.fieldOpen && !row.field.visible && !row.notice.visible, "Custom's field is closed")
      check(row.warning.visible && row.warningText.text === "Hard to read on Frost", "one warning line, for the theme whose contrast is low: " + row.warningText.text)
      check(root.rect(panel.themesLink, panel).y + 20 < root.rect(row, panel).y && root.rect(row, panel).y < root.rect(panel.extrasLink, panel).y, "the row is under the Colours and above the Extras")
      ran = root.calls().length
    })
    grab("accent.png")
    // the warning names the themes the way the grid does, and shows only when a contrast is low
    step("two themes are hard to read on", function() {
      var a = JSON.parse(JSON.stringify(panel.model.accent))
      a.themes.unshift({ name: "omadows-light", kind: "own", accent: "#e85260", accentContrast: 3.9, surface: "#f3f3f3", source: null })
      a.themes.forEach(function(t) { t.accentContrast = t.name === "omadows-light" ? 3.9 : (t.name === "windows-nord" ? 3.2 : 6.1) })
      panel.model.accent = a
    }, null, function() {
      check(row.warningText.text === "Hard to read on Windows 11 Light and Nord", "two names: " + row.warningText.text)
    })
    grab("accent-low2.png")
    step("many themes are hard to read on", function() {
      var a = JSON.parse(JSON.stringify(panel.model.accent))
      a.themes.forEach(function(t) { t.accentContrast = 2 })
      panel.model.accent = a
    }, null, function() {
      check(row.warningText.text === "Hard to read on Windows 11 Light, Windows 11 Dark and 2 more", "four names: " + row.warningText.text)
    })
    step("no theme is hard to read on", function() {
      var a = JSON.parse(JSON.stringify(panel.model.accent))
      a.themes.forEach(function(t) { t.accentContrast = 7 })
      a.themes[0].accentContrast = null
      panel.model.accent = a
    }, null, function() {
      check(!row.warning.visible && row.lowThemes.length === 0, "all readable (or not measured): no warning line")
    })
    grab("accent-readable.png")
    step("read again", function() { panel.model.startReads() }, function() { return root.ready() && panel.model.accent.themes.length === 3 }, null)

    // a preset: one command, and the row shows it
    action("blue", function() { return row.choose("blue") }, ["omalook", "accent", "#0078d4"])
    step("blue is in use", null, null, function() {
      check(selected() === "blue" && row.captionItem.text === "Blue" && chip("blue").hex === "#0078d4", "Blue is the one marked, and named: " + selected() + " " + row.captionItem.text)
    })
    grab("accent-blue.png")
    // Custom…: a field, checked before anything runs
    step("Custom… opens the field", function() { chip("custom").activated() }, function() { return row.field.activeFocus }, function() {
      check(row.fieldOpen && row.field.visible && row.field.text === "" && row.field.placeholderText === "#rrggbb", "the field is open, empty, and has the keyboard")
      check(selected() === "blue" && root.calls().length === ran + 1, "nothing ran, and Blue is still in use")
    })
    step("a colour that is not finished raises no complaint yet", function() { typeText("#e81") }, null, function() {
      check(row.field.text === "#e81" && !row.notice.visible && !row.applyButton.enabled, "typing: no note, Apply is off")
    })
    step("Enter on it runs nothing and says why", function() { kt.keyClick(Qt.Key_Return) }, null, function() {
      check(row.notice.visible && row.notice.text === "Type a colour like #e81123." && root.calls().length === ran + 1, "the note shows, nothing ran")
      check(row.submit() === false && root.calls().length === ran + 1, "submit() with it runs nothing")
    })
    step("a long wrong value", function() { row.field.text = "#12zz45"; row.tried = false }, null, function() {
      check(row.notice.visible && row.typed === "" && !row.applyButton.enabled, "six characters that are not a colour: the note, Apply off")
      check(row.submit() === false && root.calls().length === ran + 1, "submit() runs nothing")
    })
    grab("accent-invalid.png")
    step("a second option in it", function() { row.field.text = "#e81123 --"; }, null, function() {
      check(row.submit() === false && root.calls().length === ran + 1, "'#e81123 --' runs nothing: " + row.field.text)
      row.field.text = "red"
      check(row.submit() === false && root.calls().length === ran + 1, "a colour name runs nothing")
      row.field.text = "#fff"
      check(row.submit() === false && root.calls().length === ran + 1, "three digits run nothing (the CLI takes #rrggbb)")
    })
    step("a good one, shown before Apply", function() { row.field.text = "12ABCD"; row.tried = false }, null, function() {
      check(row.typed === "#12abcd" && row.applyButton.enabled && !row.notice.visible, "12ABCD is #12abcd: Apply is on, no note")
    })
    grab("accent-custom-valid.png")
    action("Enter applies it", function() { kt.keyClick(Qt.Key_Return); return true }, ["omalook", "accent", "#12abcd"])
    step("Custom is in use", null, null, function() {
      check(row.choice === "custom" && selected() === "custom" && chip("custom").hex === "#12abcd" && row.captionItem.text === "Your colour #12abcd", "Custom shows the colour, and the line names it: " + row.captionItem.text)
      check(!row.fieldOpen && row.group.activeFocus, "the field closed and the keyboard went back to the chips")
    })
    grab("accent-custom.png")
    step("Custom… again starts from the colour in use", function() { chip("custom").activated() }, function() { return row.field.activeFocus }, function() {
      check(row.field.text === "#12abcd" && row.fieldOpen, "the field holds it")
    })
    step("Escape closes only the field", function() { check(panel.closeOne() === "question", "Escape closed the field") }, null, function() {
      check(!row.fieldOpen && row.group.activeFocus && root.closed === 0, "closed, the keyboard is on the chips, the card stays")
    })
    step("Apply with the mouse", function() { chip("custom").activated() }, function() { return row.field.activeFocus }, null)
    step("type, click Apply", function() { row.field.text = "#445566"; row.applyButton.clicked() }, function() { return panel.model.acting }, null)
    step("it ends", null, root.idle, function() { check(root.last() === JSON.stringify(["omalook", "accent", "#445566"]) && row.choice === "custom", "Apply ran omalook accent #445566: " + root.last()) })
    if (root.light) return
    // every chip runs its own command
    action("the theme's colour", function() { return row.choose("theme") }, ["omalook", "accent", "--reset"])
    step("it is in use", null, null, function() { check(selected() === "theme" && row.captionItem.text === "Each theme keeps its own colour", "the T chip is marked: " + selected()) })
    refused("the one in use is left alone", function() { return row.choose("theme") })
    action("the wallpaper", function() { return row.choose("wallpaper") }, ["omalook", "accent", "--from-wallpaper"])
    action("the wallpaper again (the picture may be another)", function() { return row.choose("wallpaper") }, ["omalook", "accent", "--from-wallpaper"])
    var presets = [["purple", "#8764b8"], ["pink", "#e3008c"], ["red", "#e81123"], ["orange", "#f7630c"], ["yellow", "#ffb900"], ["green", "#107c10"], ["graphite", "#69797e"], ["blue", "#0078d4"]]
    presets.forEach(function(p) { action("preset " + p[0], function() { return row.choose(p[0]) }, ["omalook", "accent", p[1]]) })
    refused("a preset in use is left alone", function() { return row.choose("blue") })
    // the keyboard
    step("the chips have the keyboard at the one in use", function() { row.takeFocus() }, null, function() {
      check(row.group.activeFocus && row.cursorKey === "blue" && chip("blue").hasCursor && !chip("theme").hasCursor, "the cursor starts on Blue: " + row.cursorKey)
    })
    step("Right and Left, h and l", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right); kt.keyClick("h"); kt.keyClick("l"); kt.keyClick("l") }, null, function() { check(row.cursorKey === "red", "Right, Right, h, l, l: " + row.cursorKey) })
    step("Home and End", function() { kt.keyClick(Qt.Key_End); kt.keyClick(Qt.Key_Right) }, null, function() { check(row.cursorKey === "custom", "End stops at the last chip: " + row.cursorKey) })
    step("Home", function() { kt.keyClick(Qt.Key_Home) }, null, function() { check(row.cursorKey === "theme", "Home: " + row.cursorKey) })
    step("Tab leaves the chips in one press", function() { kt.keyClick(Qt.Key_Tab) }, null, function() { check(!row.group.activeFocus && !row.field.activeFocus, "the next stop is not another chip") })
    step("Shift+Tab comes back to the same chip", function() { kt.keyClick(Qt.Key_Backtab) }, null, function() { check(row.group.activeFocus && row.cursorKey === "blue", "back on the chips, at the one in use: " + row.cursorKey) })
    step("Home again", function() { kt.keyClick(Qt.Key_Home) }, null, function() { check(row.cursorKey === "theme", "Home: " + row.cursorKey) })
    step("Enter on T", function() { kt.keyClick(Qt.Key_Return) }, function() { return panel.model.acting }, null)
    step("it ends (Enter)", null, root.idle, function() { check(root.last() === JSON.stringify(["omalook", "accent", "--reset"]) && selected() === "theme" && row.group.activeFocus, "Enter ran --reset, and the keyboard is back on the chips: " + root.last()) })
    step("Space on a preset", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Space) }, function() { return panel.model.acting }, null)
    step("it ends (Space)", null, root.idle, function() { check(root.last() === JSON.stringify(["omalook", "accent", "#8764b8"]) && selected() === "purple", "Space on the third chip ran Purple: " + root.last()); ran = root.calls().length })
    step("Enter on Custom… opens the field", function() { kt.keyClick(Qt.Key_End); kt.keyClick(Qt.Key_Return) }, function() { return row.field.activeFocus }, function() {
      check(row.fieldOpen && root.calls().length === ran, "the field is open and has the keyboard, and nothing ran for it")
    })
    step("Tab goes to Apply (off), Escape closes", function() { kt.keyClick(Qt.Key_Escape) }, function() { return !row.fieldOpen }, function() { check(row.group.activeFocus && root.closed === 0, "Escape from the field: the chips have the keyboard, the card stays") })
  }

  function accentBusy() {
    var row = panel.accentRow
    step("open", function() { panel.shown = true }, root.ready, null)
    step("press Green", function() { row.chipAt("green").activated() }, function() { return panel.model.acting && panel.pages.opacity < 0.5 && panel.footerLine.visible }, function() {
      check(panel.dimmed && !row.enabled, "the page is dimmed and the row is off")
      check(row.chipAt("green").working && !row.chipAt("red").working && !row.chipAt("wallpaper").working, "the pressed chip has the spinner")
      check(panel.footerLine.busy && panel.footerLine.text === "Set the accent to #107c10…", "the footer says what runs: " + panel.footerLine.text)
      check(row.choose("red") === false && panel.model.accentReset() === false, "a second command is refused")
    })
    grab("accent-busy.png")
    step("it ends", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(!panel.dimmed && row.enabled && row.choice === "green" && row.group.activeFocus, "everything is back, Green is in use, the keyboard is on the chips")
    }, 12000)
  }

  // ---- the Extras page (the look's extras: label, summary, one switch each)
  function extrasScenario() {
    var page = function() { return panel.extrasPage }
    var link = function() { return panel.extrasLink }
    var order = function() { return page().names.join(",") }
    var rewrite = function(extras) {
      var data = JSON.parse(JSON.stringify(panel.model.status))
      data.looks.forEach(function(l) { if (l.name === data.look) l.extras = extras })
      statusFile.path = root.stateDir + "/status.json"
      statusFile.setText(JSON.stringify(data))
      statusFile.waitForJob()
      panel.model.refresh()
    }
    var ran = 0
    step("open", function() { panel.shown = true }, root.ready, function() {
      check(link().visible && panel.model.extras.length === 5, "the Extras row is on the main page: five extras")
      check(link().summaryText.text === "Floating windows, Taskbar and 1 more", "it says what is on: " + link().summaryText.text)
      check(link().height === 45 && link().hairline.visible, "a hairline and a 44 px row")
      check(root.rect(panel.accentRow, panel).y < root.rect(link(), panel).y, "the row is under the Accent")
      check(!panel.pages.drilled, "the main page is shown")
    })
    grab("extras-main.png")
    step("Tab stop, and Enter opens the page", function() { link().forceActiveFocus(); kt.keyClick(Qt.Key_Return) }, function() { return panel.pages.progress === 1 && page() !== null }, function() {
      check(panel.pages.drilled && page().group.activeFocus, "the page is open and its rows have the keyboard")
      check(order() === "floating,taskbar,topbar,switcher,redress", "one row for each extra, in the look's order: " + order())
      var r = function(n) { return page().rowOf(n) }
      check(r("floating").toggle.checked && r("taskbar").toggle.checked && r("topbar").toggle.checked && !r("switcher").toggle.checked && !r("redress").toggle.checked, "the switches show what is on")
      check(r("taskbar").yours && r("taskbar").note.visible && r("taskbar").note.text === "You set this up yourself, so it stays as it is." && !r("floating").note.visible, "only the one you set up yourself says so")
      ran = root.calls().length
    })
    grab("extras.png")
    step("the keys: Down, Down, Up, End, Home", function() { kt.keyClick(Qt.Key_Down); kt.keyClick(Qt.Key_Down); kt.keyClick(Qt.Key_Up) }, null, function() {
      check(page().cursor === 1 && page().rowAt(1).hasCursor && !page().rowAt(0).hasCursor, "Down, Down, Up: the second row")
      kt.keyClick(Qt.Key_End)
      check(page().cursor === 4, "End: the last")
      kt.keyClick("k"); kt.keyClick("k"); kt.keyClick(Qt.Key_Home)
      check(page().cursor === 0, "Home: the first")
      kt.keyClick(Qt.Key_Up)
      check(page().cursor === 0, "Up at the top stays")
    })
    step("Enter on one you set up yourself does nothing", function() { kt.keyClick(Qt.Key_Down); kt.keyClick(Qt.Key_Return) }, null, function() {
      check(page().cursor === 1 && root.calls().length === ran && !panel.model.acting, "nothing ran")
    })
    step("Tab leaves the rows in one press", function() { kt.keyClick(Qt.Key_Tab) }, null, function() { check(!page().group.activeFocus, "one Tab stop") })
    step("Shift+Tab comes back", function() { kt.keyClick(Qt.Key_Backtab) }, null, function() { check(page().group.activeFocus, "back on the rows") })
    step("Space on Alt+Tab switcher", function() { kt.keyClick(Qt.Key_Down); kt.keyClick(Qt.Key_Down); kt.keyClick(Qt.Key_Space) }, function() { return panel.model.acting }, null)
    step("it ends", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(root.last() === JSON.stringify(["omalook", "extras", "on", "switcher"]), "it ran omalook extras on switcher: " + root.last())
      check(panel.footerLine.visible && !panel.footerLine.failed && panel.footerLine.text === "Alt+Tab switcher is on", "the footer names it by its label: " + panel.footerLine.text)
      check(page().rowOf("switcher").toggle.checked && page().group.activeFocus && page().cursorName === "switcher", "the switch is on, the keyboard is back on that row")
    })
    action("a click turns one off", function() { return page().press("floating") }, ["omalook", "extras", "off", "floating"])
    step("it was read again", null, null, function() {
      check(!page().rowOf("floating").toggle.checked && panel.footerLine.text === "Floating windows is off", "Floating windows is off: " + panel.footerLine.text)
      check(link().summaryText.text === "Taskbar, Tidy top bar and 1 more", "the main row follows: " + link().summaryText.text)
    })
    refused("the one you set up yourself", function() { return page().press("taskbar") })
    refused("a name that is no extra", function() { return page().press("nothing") })
    action("redress on", function() { return page().press("redress") }, ["omalook", "extras", "on", "redress"])
    action("floating on again", function() { return page().press("floating") }, ["omalook", "extras", "on", "floating"])
    step("all on", null, null, function() {
      check(page().names.every(function(n) { return page().rowOf(n).toggle.checked }), "every switch is on")
    })
    grab("extras-allon.png")
    step("a command fails", function() { root.failNext() }, null, null)
    step("press Alt+Tab switcher", function() { check(page().press("switcher") === true, "accepted") }, function() { return root.idle() && panel.model.lastActivity.arg === "Alt+Tab switcher" && panel.model.lastCode === 3 }, function() {
      check(panel.footerLine.visible && panel.footerLine.failed && panel.footerLine.text === "Couldn't turn off Alt+Tab switcher", "the footer says so, in the urgent colour: " + panel.footerLine.text)
      check(page().rowOf("switcher").toggle.checked && panel.pages.drilled, "the switch is as it was, and the page stays")
    })
    step("show the details", function() { panel.outputShown = true }, null, null)
    grab("extras-fail.png")
    step("Escape goes back to the row", function() { panel.outputShown = false; check(panel.closeOne() === "page", "Escape closes the page") }, function() { return panel.pages.progress === 0 }, function() {
      check(!panel.pages.drilled && link().activeFocus, "the keyboard is on the Extras row")
    })
    step("Back (the button)", function() { link().forceActiveFocus(); kt.keyClick(Qt.Key_Space) }, function() { return panel.pages.progress === 1 }, function() { check(panel.pages.drilled, "Space opens it too") })
    step("press Back", function() { page().backButton.clicked() }, function() { return panel.pages.progress === 0 }, function() { check(!panel.pages.drilled && link().activeFocus, "Back closes it, and the row has the keyboard") })
    // a look with no extras: no row, and the page (if it is open) says so
    step("no extras", function() { rewrite([]) }, function() { return root.idle() && panel.model.extras.length === 0 }, function() {
      check(!link().visible, "no Extras row for a look with none")
    })
    step("the page of a look with none", function() { panel.openExtras() }, function() { return panel.pages.progress === 1 }, function() {
      check(page().emptyNote.visible && page().emptyNote.text === "This look has no extras." && page().names.length === 0, "it says so")
    })
    grab("extras-none.png")
    step("back", function() { panel.closeOne() }, function() { return panel.pages.progress === 0 }, null)
    // a long list
    step("fourteen extras", function() {
      var list = []
      for (var i = 0; i < 14; i++) list.push({ name: "extra" + i, state: i % 3 === 0 ? "on" : "off", ours: i % 3 === 0, managed: i % 3 === 0, description: "d", default: false,
        label: "Extra number " + i + (i === 5 ? " with a label long enough that it has to be cut at the end of its line" : ""),
        summary: i % 2 === 0 ? "A line that says what the extra does, in plain words, long enough to wrap onto a second line." : "Short summary." })
      rewrite(list)
    }, function() { return root.idle() && panel.model.extras.length === 14 }, function() {
      check(link().visible && link().summaryText.text === "Extra number 0, Extra number 3 and 3 more", "the row counts them: " + link().summaryText.text)
    })
    step("the long page", function() { link().forceActiveFocus(); kt.keyClick(Qt.Key_Return) }, function() { return panel.pages.progress === 1 && page().rowAt(13) !== null }, function() {
      check(page().scroller.contentHeight > 800 && page().names.length === 14, "the page is long: " + Math.round(page().scroller.contentHeight))
    })
    grab("extras-long.png")
    step("End shows the last row, in a window too short for the page", function() { panel.height = 560; kt.keyClick(Qt.Key_End) }, function() { return Date.now() - root.since > 400 }, function() {
      check(page().scroller.contentHeight > page().scroller.height + 100, "the page scrolls")
      var f = page().scroller, c = root.rect(page().rowAt(13), f.contentItem)
      check(page().cursor === 13 && c.y + c.h <= f.contentY + f.height + 1 && c.y >= f.contentY - 1, "the last row is in view (" + Math.round(c.y) + ".." + Math.round(c.y + c.h) + " in " + Math.round(f.contentY) + ".." + Math.round(f.contentY + f.height) + ")")
    })
    grab("extras-scroll.png")
  }

  // One command at a time: the page is dimmed and its rows are off, the row pressed has the spinner, and the footer says what runs.
  function extrasBusy() {
    var page = function() { return panel.extrasPage }
    step("open", function() { panel.shown = true }, root.ready, null)
    step("the page", function() { panel.openExtras() }, function() { return panel.pages.progress === 1 }, null)
    step("press Alt+Tab switcher", function() { page().group.forceActiveFocus(); page().press("switcher") }, function() { return panel.model.acting && panel.pages.opacity < 0.5 && panel.footerLine.visible }, function() {
      check(panel.dimmed && !page().group.enabled, "the page is dimmed and the rows are off")
      check(page().rowOf("switcher").working && !page().rowOf("floating").working && page().rowOf("switcher").spinner.visible, "the pressed row has the spinner")
      check(panel.footerLine.busy && panel.footerLine.text === "Turning on Alt+Tab switcher…", "the footer says what runs: " + panel.footerLine.text)
      check(page().press("floating") === false && panel.model.setExtra("floating", false) === false, "a second command is refused")
    })
    grab("extras-busy.png")
    step("it ends", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(!panel.dimmed && page().group.enabled && page().rowOf("switcher").toggle.checked && page().group.activeFocus, "everything is back, the switch is on, the keyboard is on the rows")
    }, 12000)
  }

  function colours() {
    var g = panel.colourGrid
    var tile = function(key) { return root.tileOf(g, key) }
    step("open", function() { panel.shown = true }, root.ready, function() {
      check(root.keysOf(g) === "own:dark,own:light,source:frost,source:mine,source:nord,source:aether", "the look's own two, the theme in use, then the best of the others (6 at most): " + root.keysOf(g))
      check(g.entries.length <= panel.mainTileMax && panel.model.themes.length === 9, "six tiles of nine themes")
      check(g.entries[0].label === "Windows 11 Dark" && g.entries[1].label === "Windows 11 Light", "own tiles are named for the look: " + g.entries[0].label)
      check(!tile("own:dark").selected && tile("source:frost").selected && !tile("source:mine").selected, "only the theme in use is marked")
      check(panel.themesLink.text === "All themes (9)  ›", "the way in to all of them: " + panel.themesLink.text)
      check(root.rect(g, panel).y < root.rect(panel.themesLink, panel).y, "the link is under the grid")
    })
    step("the pictures", null, function() { return tile("source:frost").thumb.imageShown }, function() {
      check(tile("own:dark").thumb.kind === "palette" && tile("own:dark").thumb.colours.background === "#202020" && tile("own:light").thumb.colours.background === "#f3f3f3", "own tiles are drawn from their palettes")
      check(tile("source:frost").thumb.kind === "preview" && tile("source:frost").thumb.imageShown, "a preview inside the theme folders is loaded")
      var mine = tile("source:mine")
      check(mine.thumb.path === "" && mine.thumb.kind === "palette" && mine.thumb.imageLoader.item === null && !mine.thumb.imageShown, "a preview outside the theme folders is not loaded: the palette tile shows")
      check(tile("source:aether").thumb.kind === "palette", "no picture: the palette")
    })
    step("which preview paths are allowed", null, null, function() {
      var roots = ["/h/.config/omarchy/themes", "/usr/share/omarchy/themes/"]
      var ok = function(p) { return Validate.themePreviewPath(p, roots) !== "" }
      check(ok("/h/.config/omarchy/themes/nord/preview.png") && ok("/usr/share/omarchy/themes/nord/preview.webp"), "a picture inside either folder is allowed")
      check(!ok("/etc/passwd.png") && !ok("/h/.config/omarchy/themes-evil/x/preview.png") && !ok("/h/.config/omarchy/other/preview.png"), "a picture elsewhere is not, nor a folder that only starts like one")
      check(!ok("/h/.config/omarchy/themes/../../secret.png") && !ok("/h/.config/omarchy/themes/nord/preview.svg") && !ok("themes/nord/preview.png") && !ok(null), "no .., no other type, no relative path")
      check(Validate.themePreviewPath("/h/.config/omarchy/themes/a/preview.png", []) === "" && Validate.themePreviewPath("/h/.config/omarchy/themes/a/preview.png", ["/"]) === "", "no folder, or the whole disk, allows nothing")
    })
    step("the badges and the menus", null, null, function() {
      check(tile("source:aether").entry.isNew && !tile("source:nord").entry.isNew, "aether is new: yours, not styled")
      check(tile("source:frost").entry.stale && !tile("source:nord").entry.stale, "the original of frost changed")
      check(tile("source:mine").hasMenu && tile("source:nord").hasMenu && !tile("source:frost").hasMenu && !tile("own:dark").hasMenu && !tile("source:aether").hasMenu, "a menu on the dressed themes that are not in use, none on the others")
      check(tile("source:frost").tipText.indexOf("The original changed") >= 0 && tile("source:aether").tipText === "Styled for Windows 11 when you use it" && tile("own:dark").tipText === "The look's own colours", "the tooltips: " + tile("source:aether").tipText)
    })
    grab("colours.png")
    step("the grid has the keyboard at the theme in use", function() { g.forceActiveFocus() }, null, function() {
      check(g.activeFocus && g.cursorKey === "source:frost" && tile("source:frost").hasCursor && !tile("own:dark").hasCursor, "the cursor starts on the theme in use: " + g.cursorKey)
    })
    step("Right, Right: Nord", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right) }, null, function() { check(g.cursorKey === "source:nord", "Right, Right: " + g.cursorKey) })
    step("Right stops at the last tile", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right) }, null, function() { check(g.cursorKey === "source:aether", "stops at the last: " + g.cursorKey) })
    step("Up and Down move a row", function() { kt.keyClick(Qt.Key_Up) }, null, function() { check(g.cursorKey === "source:frost", "Up: " + g.cursorKey) })
    step("Down, and j and k", function() { kt.keyClick(Qt.Key_Down); kt.keyClick("k"); kt.keyClick("j") }, null, function() { check(g.cursorKey === "source:aether", "Down, k, j: " + g.cursorKey) })
    step("Home and End", function() { kt.keyClick(Qt.Key_Home) }, null, function() { check(g.cursorKey === "own:dark", "Home") })
    step("Enter on a tile in use does nothing", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Return) }, null, function() { check(g.cursorKey === "source:frost" && root.calls().length === 0, "asks nothing, runs nothing") })
    step("Tab leaves the grid in one press", function() { kt.keyClick(Qt.Key_Tab) }, null, function() { check(!g.activeFocus, "the next stop is not another tile") })
    step("Shift+Tab comes back", function() { kt.keyClick(Qt.Key_Backtab) }, null, function() { check(g.activeFocus && g.cursorKey === "source:frost", "back on the grid at the same tile") })
    step("Space on Mine uses it", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Space) }, function() { return panel.model.acting }, null)
    step("it ends", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(root.last() === JSON.stringify(["omarchy", "theme", "set", "windows-mine"]), "it ran omarchy theme set windows-mine: " + root.last())
      check(tile("source:mine").selected && !tile("source:frost").selected && panel.footerLine.text === "Mine is in use", "Mine is in use: " + panel.footerLine.text)
      check(g.activeFocus && g.cursorKey === "source:mine", "the keyboard is back on the grid, on Mine: " + g.cursorKey)
      check(root.keysOf(g) === "own:dark,own:light,source:mine,source:frost,source:nord,source:aether", "the theme in use leads the others: " + root.keysOf(g))
    })
    step("a click on the own Dark tile uses it", function() { tile("own:dark").activated() }, function() { return panel.model.acting }, null)
    step("it ends too", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(root.last() === JSON.stringify(["omarchy", "theme", "set", "omadows"]), "it ran omarchy theme set omadows: " + root.last())
      check(tile("own:dark").selected && g.entries.filter(function(e) { return e.active }).length === 1, "the own Dark tile is marked, and no other (the status names omadows)")
    })
    // the ⋯ menu, with the keyboard
    step("Menu on Nord", function() { g.cursorKey = "source:nord"; g.forceActiveFocus(); kt.keyClick(Qt.Key_Menu) }, function() { return tile("source:nord").menu.opened }, function() {
      check(tile("source:nord").menu.opened && tile("source:nord").menuRows.length === 3, "the ⋯ menu is open, with Use, Refresh and Remove")
      check(tile("source:nord").menuRows.map(function(r) { return r.text }).join("|") === "Use|Refresh from the original|Remove…", "its rows: " + tile("source:nord").menuRows.map(function(r) { return r.text }).join("|"))
    })
    root.grabMenu("colours-menu.png", "source:nord")
    step("Escape closes the menu only", function() { kt.keyClick(Qt.Key_Escape) }, function() { return !tile("source:nord").menu.opened }, function() {
      check(root.closed === 0 && !panel.pages.drilled && root.calls().length === 2, "the menu closed; the card stayed, nothing ran")
    })
    step("Shift+F10, Down, Down, Enter: Remove…", function() { g.forceActiveFocus(); kt.keyClick(Qt.Key_F10, Qt.ShiftModifier) }, function() { return tile("source:nord").menu.opened }, null)
    step("Down, Down, Enter", function() { kt.keyClick(Qt.Key_Down); kt.keyClick(Qt.Key_Down); kt.keyClick(Qt.Key_Return) }, function() { return panel.confirmRemove !== "" && g.box.settled }, function() {
      check(panel.confirmRemove === "source:nord" && g.box.open, "Nord is asked about")
      check(g.box.title === "Remove the Windows 11 copy of Nord?" && g.box.body === "The original stays installed.", "the question: " + g.box.title)
      check(root.calls().length === 2, "nothing ran yet")
    })
    grab("colours-confirm.png")
    step("Escape closes the question", function() { check(panel.closeOne() === "question", "Escape closed the question") }, null, function() { check(panel.confirmRemove === "" && !g.box.open && root.calls().length === 2, "closed, nothing ran") })
    step("ask again, and go ahead", function() { g.removeAsked("source:nord") }, function() { return g.box.settled && g.box.open }, null)
    action("remove", function() { g.box.primary.clicked(); return true }, ["omalook", "dress", "--remove", "windows-nord"])
    step("Nord is not dressed now", null, null, function() { check(!root.tileOf(g, "source:nord") || !root.tileOf(g, "source:nord").entry.dressed, "Nord has no copy any more") })
    step("Refresh from the original", function() { g.cursorKey = "source:mine"; g.forceActiveFocus(); tile("source:mine").menuAction("refresh") }, function() { return panel.model.acting }, null)
    step("it ended", null, root.idle, function() { check(root.last() === JSON.stringify(["omalook", "dress", "frost"]) || root.last() === JSON.stringify(["omalook", "dress", "mine"]), "refresh ran omalook dress SOURCE: " + root.last()) })
    step("the way in to all themes", function() { panel.themesLink.forceActiveFocus(); kt.keyClick(Qt.Key_Return) }, function() { return panel.pages.progress === 1 }, function() { check(panel.pages.drilled && panel.themesPage !== null, "Enter on All themes opens the page") })
  }

  function themesPage() {
    var kind = root.kind
    var page = function() { return panel.themesPage }
    step("open", function() { panel.shown = true }, root.ready, null)
    step("the Themes page", function() { panel.themesLink.clicked() }, function() { return panel.pages.progress === 1 && panel.themesPage !== null }, function() {
      check(panel.pages.drilled && page().filterField.activeFocus, "the page is open and the filter has the keyboard")
      check(page().findMoreButton.visible && panel.findMoreUrl.toString() === "https://omarchy.org/themes/", "Find more goes to omarchy.org/themes")
    })
    if (kind === "themes0") {
      step("nothing to show", null, null, function() {
        check(page().emptyNote.visible && page().emptyNote.text.indexOf("No themes yet") === 0, "the empty page says so: " + page().emptyNote.text)
        check(!page().yoursGrid.visible && !page().omarchyGrid.visible && !page().newBar.visible, "no grid, no bar")
        check(page().addButton.visible && page().urlField.visible, "the link field is still there")
      })
      root.grab("themes0.png")
      return
    }
    if (kind === "themes30") {
      step("a long list", null, null, function() {
        check(page().yourEntries.length + page().omarchyEntries.length === 33, "thirty-three themes: " + (page().yourEntries.length + page().omarchyEntries.length))
        check(page().scroller.contentHeight > 1000, "the page is long: " + page().scroller.contentHeight)
      })
      root.grab("themes30.png")
      step("End in the last grid shows its last tile", function() { page().omarchyGrid.forceActiveFocus(); kt.keyClick(Qt.Key_End) }, function() { return Date.now() - root.since > 400 }, function() {
        var f = page().scroller, c = root.rect(page().omarchyGrid.tileAt(page().omarchyGrid.entries.length - 1), f.contentItem)
        check(c.y + c.h <= f.contentY + f.height + 1 && c.y >= f.contentY - 1, "the last tile is in view (" + Math.round(c.y) + ".." + Math.round(c.y + c.h) + " in " + Math.round(f.contentY) + ".." + Math.round(f.contentY + f.height) + ")")
      })
      return
    }
    step("sections, bar and tiles", null, function() { return root.tileOf(page().omarchyGrid, "source:frost").thumb.imageShown }, function() {
      check(root.keysOf(page().yoursGrid) === "source:mine,source:aether,source:zen,dressed:windows-sleighride,source:broken-theme", "your themes: dressed, then new, then the one whose original is gone, then the one that cannot be used: " + root.keysOf(page().yoursGrid))
      check(root.keysOf(page().omarchyGrid) === "source:frost,source:nord,source:rose-pine,source:tokyo-night", "Omarchy's: the one in use first: " + root.keysOf(page().omarchyGrid))
      check(page().newBar.visible && page().newButton.visible && page().refreshButton.visible, "the bar: new themes, and changed ones")
      var zen = root.tileOf(page().yoursGrid, "source:zen"), mine = root.tileOf(page().yoursGrid, "source:mine"), gone = root.tileOf(page().yoursGrid, "dressed:windows-sleighride")
      check(zen.thumb.kind === "preview" && zen.thumb.imageShown, "a preview in the theme folders is shown")
      check(mine.thumb.kind === "palette" && mine.thumb.imageLoader.item === null, "a preview outside them is not loaded (the palette instead)")
      check(gone.thumb.kind === "preview" && !gone.thumb.imageShown && gone.thumb.colours !== null && gone.entry.gone && gone.warned, "a picture that is not there: the palette stays, and the tile is marked: the original is gone")
      var blocked = root.tileOf(page().yoursGrid, "source:broken-theme")
      check(blocked.blocked && blocked.opacity < 1 && blocked.tipText.indexOf("Can't be used: broken-theme has no colors.toml") >= 0, "a theme that cannot be used is dimmed and says why: " + blocked.tipText)
      check(page().newButton.text === "Get them ready" && root.tileOf(page().yoursGrid, "source:aether").entry.isNew, "NEW on the themes of yours not styled yet")
      check(page().modulesButton.visible && page().modulesButton.text === "Update" && panel.model.modulesStaleCount === 1, "one dressed theme has old look files, and the bar has Update")
      var old = root.tileOf(page().yoursGrid, "dressed:windows-sleighride")
      check(old.tipText.indexOf("The look files are out of date: choose “Update look files”.") >= 0, "its tip says what to do: " + old.tipText)
      check(old.menuRows.map(function(r) { return r.what }).join(",") === "use,modules,remove", "its menu offers the update, not the refresh that would do nothing: " + old.menuRows.map(function(r) { return r.what }).join(","))
      check(old.menuRows[1].text === "Update look files (all themes)", "and says it is for all of them: " + old.menuRows[1].text)
      var changed = root.tileOf(page().omarchyGrid, "source:frost")
      check(changed.menuRows.map(function(r) { return r.what }).join(",") === "use,refresh,remove", "a theme whose original changed keeps Refresh from the original")
    })
    root.grab("themes.png")
    // one key at a time, each waited for: two keys sent at once to a field that has just taken the keyboard can lose the second
    step("type n in the filter", function() { page().filterField.forceActiveFocus(); kt.keyClick("n") }, function() { return page().filterField.text === "n" }, null)
    step("type in the filter", function() { kt.keyClick("o") }, function() { return page().filterField.text === "no" }, function() {
      check(page().filterField.text === "no" && root.keysOf(page().omarchyGrid) === "source:nord" && !page().yoursGrid.visible, "\"no\" keeps Nord alone: " + root.keysOf(page().omarchyGrid))
    })
    root.grab("themes-filter.png")
    step("a filter that matches nothing", function() { page().filterField.text = "zzz" }, null, function() {
      check(page().emptyNote.visible && page().emptyNote.text === "No theme matches “zzz”." && !page().omarchyGrid.visible, "it says so: " + page().emptyNote.text)
    })
    step("clear it", function() { page().filterField.text = "" }, null, function() { check(page().yoursGrid.visible && page().omarchyGrid.entries.length === 4, "everything is back") })
    step("Down from the filter goes to the first grid", function() { page().filterField.forceActiveFocus(); kt.keyClick(Qt.Key_Down) }, null, function() { check(page().yoursGrid.activeFocus, "the first tile of your themes has the keyboard") })
    step("Right x3 and Enter use Sleighride, which is dressed", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Return) }, function() { return panel.model.acting }, null)
    step("it ends", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(root.last() === JSON.stringify(["omarchy", "theme", "set", "windows-sleighride"]), "it ran omarchy theme set windows-sleighride: " + root.last())
      check(page().yoursGrid.activeFocus && page().yoursGrid.cursorKey === "dressed:windows-sleighride", "the keyboard is back on that tile: " + page().yoursGrid.cursorKey)
    })
    step("Tab leaves the grid", function() { kt.keyClick(Qt.Key_Tab) }, null, function() { check(!page().yoursGrid.activeFocus, "one Tab") })
    action("use a theme that is not dressed (a click)", function() { root.tileOf(page().yoursGrid, "source:zen").activated(); return true }, ["omalook", "dress", "zen", "--use"])
    action("Get them ready", function() { page().newButton.clicked(); return true }, ["omalook", "dress", "--all"])
    action("Refresh the changed ones", function() { page().refreshButton.clicked(); return true }, ["omalook", "dress", "--refresh-stale"])
    action("Update the look files (the bar)", function() { page().modulesButton.clicked(); return true }, ["omalook", "dress", "--refresh-modules"])
    step("one gets old again", function() { root.restale("windows-sleighride") }, function() { return root.idle() && panel.model.modulesStaleCount === 1 }, null)
    action("Update the look files (the menu row)", function() { root.tileOf(page().yoursGrid, "dressed:windows-sleighride").menuAction("modules"); return true }, ["omalook", "dress", "--refresh-modules"])
    step("the update row is gone", null, null, function() { check(!page().modulesButton.visible && panel.model.modulesStaleCount === 0, "no dressed theme has old look files, so no row") })
    refused("update with nothing old", function() { return panel.model.refreshModules() })
    step("the bar is gone", null, null, function() { check(!page().newBar.visible, "nothing is new or changed any more") })
    step("a link that is no link", function() { page().urlField.text = "not a url" }, null, function() { check(!page().addButton.enabled, "Add is off") })
    action("Add from a link", function() { page().urlField.text = "https://github.com/erikrjohansson/omarchy-sleighride-theme"; page().addButton.clicked(); return true }, ["omalook", "dress", "--install", "https://github.com/erikrjohansson/omarchy-sleighride-theme"])
    step("Remove… on the page", function() { var t = root.tileOf(page().omarchyGrid, "source:nord"); t.menuAction("remove") }, function() { return panel.confirmRemove !== "" }, function() {
      check(panel.confirmRemove === "source:nord" && page().omarchyGrid.box.open, "the question opens under Omarchy's themes")
    })
    step("Escape closes the question, then the page", function() { check(panel.closeOne() === "question", "the question first") }, null, function() {
      check(panel.closeOne() === "page", "then the page")
    })
    step("back on the main page", null, function() { return panel.pages.progress === 0 }, function() { check(!panel.pages.drilled && panel.themesLink.activeFocus, "the keyboard is on All themes") })
  }

  function macos() {
    step("open", function() { panel.shown = true }, root.ready, function() {
      var m = panel.model
      check(m.status.look === "macos" && m.lookInstalled, "the current look is macos")
      check(m.canDress && m.canAccent, "macos can dress and set an accent, as omatosh reports now")
      check(m.dressed.length > 0 && m.available.length > 0 && m.accent !== null, "its dressed themes, available themes and accent were read")
    })
    step("its cards", null, null, function() {
      var p = panel.picker
      check(root.labels() === "macOS,Windows 11,Omarchy" && p.cardAt(0).selected && !p.cardAt(1).selected, "macOS is the look in use: " + root.labels())
      check(p.cardAt(0).scheme !== null && p.cardAt(1).scheme !== null, "both installed looks are drawn in their own colours")
      check(panel.caption === "macOS · Glassy", "the caption: " + panel.caption)
      check(panel.extrasLink.visible && panel.extrasLink.summaryText.text === "All off", "one extra, off: the Extras row says so: " + panel.extrasLink.summaryText.text)
    })
    grab("macos.png")
  }

  // A status read gives the picker new entries every time; the cards must stay the same cards (their hover and picture are not lost),
  // and still show what changed.
  function reread() {
    var cards = []
    var same = function() { for (var i = 0; i < cards.length; i++) if (panel.picker.cardAt(i) !== cards[i]) return false; return panel.picker.grid.children.length >= cards.length }
    step("open", function() { panel.shown = true }, root.ready, function() {
      for (var i = 0; i < panel.picker.entries.length; i++) cards.push(panel.picker.cardAt(i))
      check(cards.length === 3 && cards[0] && cards[1] && cards[2], "three cards to follow")
    })
    step("read again, nothing changed", function() { panel.picker.cursor = 1; panel.picker.pointer = true; panel.model.refresh() }, function() { return !panel.model.reading && root.idle() }, function() {
      check(same(), "the same cards after a read that changed nothing")
      check(panel.picker.cursor === 1 && panel.picker.cardAt(1).hasCursor, "the card under the pointer keeps its hover")
    })
    step("a look changes its words", function() {
      var data = JSON.parse(JSON.stringify(panel.model.status))
      data.looks[1].tagline = "Changed on the disk"
      statusFile.path = root.stateDir + "/status.json"
      statusFile.setText(JSON.stringify(data))
      statusFile.waitForJob()
      panel.model.refresh()
    }, function() { return !panel.model.reading && root.idle() && panel.picker.cardAt(1).tagline === "Changed on the disk" }, function() {
      check(same(), "the same cards after a read that changed one tagline")
      check(panel.picker.cardAt(1).tagline === "Changed on the disk" && panel.picker.cardAt(0).tagline !== "Changed on the disk", "only that card says it")
    })
    step("a look is added", function() {
      var data = JSON.parse(JSON.stringify(panel.model.status))
      var extra = JSON.parse(JSON.stringify(data.looks[0]))
      extra.name = "newlook"; extra.label = "New look"
      data.looks.push(extra)
      statusFile.setText(JSON.stringify(data))
      statusFile.waitForJob()
      panel.model.refresh()
    }, function() { return !panel.model.reading && root.idle() && panel.picker.entries.length === 4 }, function() {
      check(root.labels() === "macOS,Windows 11,New look,Omarchy", "the new look has a card, Omarchy stays last: " + root.labels())
    })
  }
  FileView { id: statusFile; blockLoading: true; printErrors: false; atomicWrites: false }

  function fail() {
    step("open", function() { panel.shown = true }, root.ready, null)
    action("a failing command", function() { return panel.model.setExtra("floating", false) }, ["omalook", "extras", "off", "floating"])
    step("what it left", null, null, function() {
      var m = panel.model
      check(m.lastCode === 3, "its exit status is kept: " + m.lastCode)
      check(m.logText.indexOf("stub omalook") >= 0, "its output is kept")
      check(m.lookInfo.extras.filter(function(x) { return x.name === "floating" })[0].state === "on", "the data was read again, and floating is still on")
    })
    step("ask to switch", function() { root.pressCard(0) }, function() { return panel.confirmLook === "macos" }, null)
    step("the next command fails", function() { root.failNext() }, null, null)
    action("switch, and fail", function() { return root.pressSwitch() }, ["omalook", "set", "macos", "--yes"])
    step("the failure stays in the footer", null, null, function() {
      var f = panel.footerLine
      check(f.visible && f.failed && f.text === "Couldn't switch to macOS", "it says what failed: " + f.text)
      check(f.detailsAvailable && f.toggle.visible, "Details is offered")
      check(panel.model.status.look === "windows", "the look did not change")
      check(panel.picker.enabled && panel.picker.activeFocus, "the cards work again and have the keyboard")
    })
    step("details", function() { panel.footerLine.toggle.clicked() }, null, function() {
      check(panel.outputShown && panel.footerLine.details.indexOf("Exit status 3") === 0 && panel.footerLine.details.indexOf("stub omalook: set macos --yes") >= 0, "Details shows the exit status and the output tail: " + panel.footerLine.details)
    })
    grab("failed.png")
    step("it stays", null, function() { return Date.now() - root.since > 300 }, function() { check(panel.footerLine.visible && panel.footerLine.failed, "still there") })
  }
  // The stub fails the next action with 3 when $PANEL_STATE/exit says so.
  function failNext() { exitFile.path = root.stateDir + "/exit"; exitFile.setText("3\n"); exitFile.waitForJob() }
  FileView { id: exitFile; blockLoading: true; printErrors: false; atomicWrites: false }

  function slow() {
    var late = 0
    step("the first read is pending", function() { panel.model.readTimeout = 500; panel.shown = true }, null, function() {
      check(panel.skeleton && !panel.errored && !panel.model.loaded, "grey blocks stand in for the page")
      check(!panel.picker.visible && !panel.footerLine.visible, "no cards, no footer yet")
    })
    grab("skeleton.png")
    step("open with a reader that is too slow", null, function() { return !panel.model.busy && panel.model.readError !== "" }, function() {
      check(panel.model.readError === "error.status" && !panel.model.loaded, "the watchdog gave up")
      late = Date.now()
    }, 6000)
    step("the late answer is not heard", null, function() { return Date.now() - late > 3000 }, function() {
      check(!panel.model.loaded && panel.model.status === null && panel.model.readError === "error.status" && !panel.model.busy, "the reader's late exit changed nothing")
    }, 8000)
  }

  // No look in use ("stock"): the same page and the same three cards as for any look, Omarchy's the one marked.
  function stockLook() {
    var p = panel.picker
    step("open", function() { panel.shown = true }, root.ready, function() {
      check(panel.stock && p.columns === 3 && p.entries.length === 3, "the usual page with three cards")
      check(root.labels() === "macOS,Windows 11,Omarchy", "the same cards in the same order: " + root.labels())
      check(p.cardAt(0).tagline === "Menu bar on top, dock, rounded glass" && p.cardAt(1).tagline === "Taskbar at the bottom, Start menu, snapping" && p.cardAt(2).tagline === "Omarchy's own style", "with their taglines")
      check(p.cardAt(2).selected && !p.cardAt(0).selected && !p.cardAt(1).selected, "Omarchy is the one marked")
      check(p.cardAt(0).scheme === null && p.cardAt(0).picture.colours.background.toString() === p.cardAt(0).picture.fallbacks["menubar-dock"].background, "not installed: drawn in fallback colours")
      check(panel.caption === "Omarchy · Tokyo Night", "the caption: " + panel.caption)
      check(p.visible && !panel.skeleton && !panel.errored, "no welcome page")
      check(panel.model.lookInfo === null && !panel.model.canDress && !panel.model.lookInstalled, "no look extras, nothing to dress")
      check(!panel.accentShown && !panel.accentRow.visible, "no accent row for stock")
      check(!panel.extrasLink.visible && panel.model.extras.length === 0, "no Extras row for stock: it has none")
    })
    step("the sections below the cards are empty", null, null, function() {
      var texts = []
      var walk = function(item) {
        if (!item || !item.visible) return
        if (item.text !== undefined && typeof item.text === "string" && item.text !== "" && item.width > 0) texts.push(item.text)
        for (var i = 0; i < item.children.length; i++) walk(item.children[i])
      }
      walk(panel.pages)
      var joined = texts.join("|")
      check(joined.indexOf("Choose a look for your desktop") < 0 && joined.toLowerCase().indexOf("dress") < 0 && joined.toLowerCase().indexOf("themes") < 0, "no welcome, dress or themes text: " + joined)
      check(joined.indexOf("Pick a look to change your windows, bar and shortcuts. Omarchy's own style is what you have now.") >= 0, "the help line for stock: " + joined)
      check(panel.model.status.look === "stock" && joined.indexOf("It takes about a minute") < 0, "not the help line of the other looks")
    })
    grab("stock.png")
    step("focus the cards", function() { p.forceActiveFocus() }, null, function() {
      check(p.activeFocus && p.cursor === 2 && p.cardAt(2).hasCursor, "the cursor starts on Omarchy")
    })
    step("arrows reach all three", function() { kt.keyClick(Qt.Key_Left); kt.keyClick(Qt.Key_Left) }, null, function() { check(p.cursor === 0 && p.cardAt(0).hasCursor, "Left, Left: macOS") })
    step("and back", function() { kt.keyClick(Qt.Key_Right) }, null, function() { check(p.cursor === 1, "Right: Windows 11") })
    step("Right to Omarchy, and no further", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right) }, null, function() { check(p.cursor === 2, "Omarchy is the last") })
    step("Enter on the active card does nothing", function() { kt.keyClick(Qt.Key_Return) }, null, function() { check(panel.confirmLook === "" && root.calls().length === 0, "asks nothing, runs nothing") })
    step("a click on the active card does nothing", function() { root.pressCard(2) }, null, function() { check(panel.confirmLook === "" && !p.box.open && root.calls().length === 0, "asks nothing, runs nothing") })
    step("ask for macOS", function() { root.pressCard(0) }, function() { return panel.picker.box.settled }, function() {
      check(p.box.note.indexOf("https://example.invalid/omatosh") >= 0 && p.box.title === "Switch to macOS?", "it names the source: " + p.box.note)
      check(p.box.body === "Your windows, bar, shortcuts and colours change. It takes about a minute.", "the usual text, not the Omarchy one: " + p.box.body)
    })
    grab("stock-confirm.png")
    step("Escape", function() { panel.closeOne() }, null, function() { check(panel.confirmLook === "" && root.calls().length === 0, "cancelled, nothing ran") })
    step("ask for Windows", function() { root.pressCard(1) }, function() { return panel.confirmLook === "windows" }, null)
    action("switch", function() { return root.pressSwitch() }, ["omalook", "set", "windows", "--yes"])
    step("now a look is in use", null, null, function() { check(!panel.stock && panel.picker.cardAt(1).selected && !panel.picker.cardAt(2).selected && panel.picker.entries.length === 3, "Windows is marked now") })
  }

  // One action at a time: everything else is dimmed and off, and the footer says what runs.
  function busyLook() {
    step("open", function() { panel.shown = true }, root.ready, null)
    step("ask", function() { root.pressCard(0) }, function() { return panel.confirmLook === "macos" }, null)
    step("switch", function() { root.pressSwitch() }, function() { return panel.model.acting && panel.pages.opacity < 0.5 && panel.footerLine.visible }, function() {
      check(panel.dimmed && !panel.picker.enabled && !panel.refreshButton.enabled, "the page is dimmed and its controls are off")
      check(panel.picker.cardAt(0).working && !panel.picker.cardAt(1).working, "the pressed card has the spinner")
      check(panel.footerLine.busy && panel.footerLine.text === "Switching to macOS… this can take a minute", "the footer says what runs: " + panel.footerLine.text)
      check(panel.model.setExtra("floating", false) === false && panel.model.setLook("stock") === false, "a second command is refused")
    })
    grab("busy.png")
    step("it ends", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(!panel.dimmed && panel.picker.enabled && panel.refreshButton.enabled, "everything is back")
      check(panel.picker.activeFocus, "the keyboard went back to the look cards")
    }, 12000)
    step("the result goes by itself", function() { panel.doneMs = 300 ; panel.noteResult() }, function() { return !panel.doneVisible }, function() { check(!panel.footerLine.visible, "the footer is empty again") })
  }

  // ---- any number of looks (fixtures tests/panel/fixtures/scale.looks.json: invented looks with and without a layout, an unknown
  // one, long names, one not installed, a preview that loads, one that is gone, one with almost nothing). scale1, scale4 and scale9 check
  // the cards; scroll9 shows the same nine through a short page and checks that the keyboard keeps the card in view.
  function rect(item, to) { var o = item.mapToItem(to, 0, 0); return { x: o.x, y: o.y, w: item.width, h: item.height } }
  function overlap(a, b) { return a.x < b.x + b.w - 0.5 && b.x < a.x + a.w - 0.5 && a.y < b.y + b.h - 0.5 && b.y < a.y + a.h - 0.5 }
  function scale() {
    var p = panel.picker
    var n = { scale1: 1, scale4: 4, scale9: 9, scroll9: 9 }[scenario]
    var names = { scale1: "harbor", scale4: "harbor,orchard,glass,ghost", scale9: "harbor,orchard,paper,glass,plain,ghost,snap,nopic,bare", scroll9: "harbor,orchard,paper,glass,plain,ghost,snap,nopic,bare" }[scenario]
    var all = names + ",Omarchy"
    function idx(name) { return p.entries.map(function(e) { return e.name }).indexOf(name) }
    function drawn(name) { return p.cardAt(idx(name)).picture.drawn }
    step("open", function() { panel.shown = true }, root.ready, function() {
      check(p.entries.length === n + 1, "a card for each of the " + n + " looks, and Omarchy's: " + p.entries.length)
      check(p.entries.map(function(e) { return e.name }).join(",") === all.replace("Omarchy", "stock"), "in the status' order, Omarchy last: " + p.entries.map(function(e) { return e.name }).join(","))
      check(p.cardAt(0).selected && p.cardAt(p.entries.length - 1).label === "Omarchy" && !p.cardAt(p.entries.length - 1).selected, "the look in use is marked, Omarchy is not")
    })
    // the geometry: three to a row, all one size, the row gap as the column gap, nothing outside the page, nothing over another
    step("the cards sit in rows of three", null, null, function() {
      var count = p.entries.length, gap = Style.spacing.lg, cw = Math.floor((p.width - 2 * gap) / 3)
      var r = [], bad = ""
      for (var i = 0; i < count; i++) r.push(root.rect(p.cardAt(i), panel))
      for (i = 0; i < count; i++) {
        var col = i % 3, row = Math.floor(i / 3)
        if (Math.abs(r[i].w - cw) > 1) bad += " width " + i + "=" + r[i].w
        if (Math.abs(r[i].x - r[0].x - col * (cw + gap)) > 1) bad += " x" + i + "=" + r[i].x
        if (row > 0 && Math.abs(r[i].y - (r[(row - 1) * 3].y + r[(row - 1) * 3].h + gap)) > 1) bad += " rowgap" + i
        if (col > 0 && Math.abs(r[i].y - r[i - 1].y) > 0.5) bad += " ragged" + i
        if (col > 0 && Math.abs(r[i].h - r[i - 1].h) > 0.5) bad += " height" + i
        if (r[i].x < -0.5 || r[i].x + r[i].w > panel.width + 0.5) bad += " outside" + i
        for (var j = 0; j < i; j++) if (root.overlap(r[i], r[j])) bad += " overlap" + i + "/" + j
      }
      check(bad === "", "three to a row, " + cw + " px wide, " + gap + " px apart, inside the page, none over another:" + bad)
      check(p.cardAt(count - 1).height > 0 && r[count - 1].y + r[count - 1].h <= p.mapToItem(panel, 0, 0).y + p.height + 0.5, "the picker is as tall as its rows")
    })
    if (n === 1) {
      step("one look and Omarchy", null, null, function() {
        check(p.entries.length === 2 && p.cardAt(0).width === Math.floor((p.width - 2 * Style.spacing.lg) / 3) && p.cardAt(1).width === p.cardAt(0).width, "two cards of the usual size, not stretched: " + p.cardAt(0).width + " of " + p.width)
        check(p.cardAt(1).x > p.cardAt(0).x && p.cardAt(1).x + p.cardAt(1).width < p.width - p.cardAt(1).width / 2, "they sit at the left, in the first two places: " + p.cardAt(1).x)
      })
    }
    if (n >= 4) {
      step("layouts and neutral cards", null, null, function() {
        check(drawn("harbor") === "taskbar-bottom" && drawn("orchard") === "menubar-dock" && drawn("ghost") === "tiled" && drawn("stock") === "tiled", "known layouts draw themselves: " + [drawn("harbor"), drawn("orchard"), drawn("ghost"), drawn("stock")].join(","))
        check(drawn("glass") === "neutral" && p.cardAt(idx("glass")).layout === "wobbly-islands", "an unknown layout draws a neutral card")
        check(p.cardAt(idx("glass")).picture.drawn !== "taskbar-bottom", "never the Windows one")
        check(p.cardAt(idx("harbor")).picture.colours.accent.toString() === "#4cc2ff" && p.cardAt(idx("ghost")).picture.colours.accent.toString() === p.cardAt(idx("ghost")).picture.fallbacks.tiled.accent, "an installed look in its own colours, one that is not in fallback colours")
        check(p.cardAt(idx("ghost")).needsDownload && !p.cardAt(idx("harbor")).needsDownload, "only the one not installed says it downloads first")
      })
      step("a long name and a long tagline", null, null, function() {
        var c = p.cardAt(idx("orchard"))
        check(c.nameItem.truncated && c.nameItem.lineCount === 1, "a long name is cut to one line: " + c.nameItem.lineCount)
        check(c.tip.text === c.label, "the full name is in the tooltip: " + c.tip.text)
        check(!p.cardAt(idx("harbor")).nameItem.truncated, "a short name is whole")
      })
    }
    if (n === 9) {
      step("the nine, one by one", null, null, function() {
        var t = p.cardAt(idx("paper"))
        check(t.taglineItem.lineCount === 2 && t.taglineItem.truncated, "a long tagline is two lines, then cut: " + t.taglineItem.lineCount)
        check(t.tip.text === t.tagline, "and whole in the tooltip")
        check(drawn("plain") === "neutral" && p.cardAt(idx("plain")).tagline === "", "a look with no layout and no tagline draws a neutral card")
        check(drawn("bare") === "neutral" && p.cardAt(idx("bare")).label === "bare" && p.cardAt(idx("bare")).needsDownload && p.cardAt(idx("bare")).picture.colours.accent.toString() === p.cardAt(idx("bare")).picture.fallbacks.neutral.accent, "a look with only a name: its name, a neutral card in fallback colours, taken as not installed")
        check(p.entries[idx("plain")].preview === "", "a preview that is not an absolute path is not loaded")
      })
      step("a preview that loads", null, function() { return p.cardAt(idx("snap")).picture.imageShown }, function() {
        check(p.cardAt(idx("snap")).picture.imageShown && drawn("snap") === "taskbar-bottom", "the screenshot shows; the drawing under it is its layout")
        check(!p.cardAt(idx("harbor")).picture.imageShown, "a look without one shows its drawing")
      })
      step("a preview that is gone", null, function() { return p.cardAt(idx("nopic")).picture.imageStatus === Image.Error }, function() {
        check(!p.cardAt(idx("nopic")).picture.imageShown && drawn("nopic") === "menubar-dock", "the file is not there: the drawing shows")
      })
    }
    root.grab(scenario + ".png")
    if (n === 4 || n === 9) {
      // the keyboard: reading order across rows, Up and Down by rows, Home and End
      step("focus the cards", function() { p.forceActiveFocus() }, null, function() { check(p.activeFocus && p.cursor === 0 && p.cardAt(0).hasCursor, "the cursor starts on the look in use") })
      step("Right through every card and on", function() { for (var i = 0; i < n + 3; i++) kt.keyClick(Qt.Key_Right) }, null, function() { check(p.cursor === n && p.cardAt(n).hasCursor, "Right visits them in reading order, rows wrapped, and stops at the last: " + p.cursor) })
      step("Left to the start of the second row", function() { for (var i = 0; i < n - 3; i++) kt.keyClick(Qt.Key_Left) }, null, function() { check(p.cursor === 3, "Left wraps back across the row end: " + p.cursor) })
      step("Left past the start", function() { for (var i = 0; i < 6; i++) kt.keyClick(Qt.Key_Left) }, null, function() { check(p.cursor === 0, "and stops at the first: " + p.cursor) })
      step("Up on the first row", function() { kt.keyClick(Qt.Key_Up) }, null, function() { check(p.cursor === 0, "Up from the first row stays") })
      step("Down a row, and again", function() { kt.keyClick(Qt.Key_Down) }, null, function() { check(p.cursor === 3, "Down goes a row: " + p.cursor) })
      step("Down to the last row", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Down) }, null, function() { check(p.cursor === (n === 4 ? 4 : 8), "Down from the third column: " + p.cursor) })
      if (n === 9) {
        step("Down from a column the last row lacks", function() { kt.keyClick(Qt.Key_Down) }, null, function() { check(p.cursor === 9, "goes to the last card: " + p.cursor) })
        step("Down on the last row", function() { kt.keyClick(Qt.Key_Down) }, null, function() { check(p.cursor === 9, "stays on the last row") })
        step("Up", function() { kt.keyClick(Qt.Key_Up) }, null, function() { check(p.cursor === 6, "Up goes a row: " + p.cursor) })
      }
      step("j and k", function() { kt.keyClick("k"); kt.keyClick("j") }, null, function() { check(p.cursor === (n === 9 ? 6 : 4), "k is Up, j is Down: " + p.cursor) })
      step("Home", function() { kt.keyClick(Qt.Key_Home) }, null, function() { check(p.cursor === 0 && p.cardAt(0).hasCursor && !p.cardAt(1).hasCursor, "Home") })
      step("End", function() { kt.keyClick(Qt.Key_End) }, null, function() { check(p.cursor === n && p.cardAt(n).hasCursor, "End: " + p.cursor) })
      step("Enter on the look in use", function() { kt.keyClick(Qt.Key_Home); kt.keyClick(Qt.Key_Return) }, null, function() { check(panel.confirmLook === "" && !p.box.open && root.calls().length === 0, "asks nothing and runs nothing") })
      step("Space on another look asks about it", function() { kt.keyClick(Qt.Key_Right); kt.keyClick(Qt.Key_Space) }, function() { return p.box.settled && panel.confirmLook !== "" }, function() {
        check(panel.confirmLook === "orchard" && p.box.title === "Switch to Orchard Terrace Edition with a very long name that cannot fit?", "the question names the look in full: " + p.box.title)
        check(p.box.note === "" && p.box.body.indexOf("It takes about a minute") >= 0, "an installed look: no download note")
      })
      step("Escape", function() { kt.keyClick(Qt.Key_Escape) }, null, function() { check(panel.confirmLook === "" && p.activeFocus && p.cursor === 1 && root.calls().length === 0, "cancelled, the cards keep the keyboard, nothing ran") })
      if (n === 4) {
        step("ask for the look that is not installed", function() { root.pressCard(idx("ghost")) }, function() { return p.box.settled && panel.confirmLook === "ghost" }, function() {
          check(p.box.title === "Switch to Ghost?", "its question: " + p.box.title)
          check(p.box.note.indexOf("https://example.invalid/ghost") >= 0, "it says where it is downloaded from: " + p.box.note)
        })
        step("Escape again", function() { panel.closeOne() }, null, null)
        step("ask for the look with the unknown layout", function() { root.pressCard(idx("glass")) }, function() { return p.box.settled && panel.confirmLook === "glass" }, null)
        action("switch", function() { return root.pressSwitch() }, ["omalook", "set", "glass"])
      }
    }
    if (n === 9) {
      // the page of a short card scrolls, and the keyboard keeps the card it is on in view
      step("the card in a short page", null, null, function() {
        if (root.viewport === 0) return
        var f = panel.scroller
        check(f.contentHeight > f.height && f.interactive, "the page scrolls: " + f.contentHeight + " in " + f.height)
      })
      step("Home and then End show the card", function() { p.forceActiveFocus(); kt.keyClick(Qt.Key_Home); kt.keyClick(Qt.Key_End) }, function() { return root.viewport === 0 || panel.scroller.contentY > 0 }, function() {
        var f = panel.scroller, c = root.rect(p.cardAt(9), f.contentItem)
        check(c.y >= f.contentY - 1 && c.y + c.h <= f.contentY + f.height + 1, "End: the last card is in view (card " + Math.round(c.y) + ".." + Math.round(c.y + c.h) + ", view " + Math.round(f.contentY) + ".." + Math.round(f.contentY + f.height) + ")")
      })
      step("Home scrolls back", function() { kt.keyClick(Qt.Key_Home) }, function() { return root.viewport === 0 || panel.scroller.contentY < root.rect(p.cardAt(0), panel.scroller.contentItem).y }, function() {
        var f = panel.scroller, c = root.rect(p.cardAt(0), f.contentItem)
        check(c.y >= f.contentY - 1 && c.y + c.h <= f.contentY + f.height + 1, "Home: the first card is in view again")
      })
    }
  }

  // The keyboard, with real key events sent to the window (QtTest): the look cards are one Tab stop, arrows move, Enter asks,
  // Escape cancels, and the keyboard comes back to the cards when a command ends.
  function keys() {
    var p = panel.picker
    step("open", function() { panel.shown = true }, root.ready, null)
    step("focus the cards", function() { p.forceActiveFocus() }, null, function() {
      check(p.activeFocus && p.cursor === 1, "the cursor starts on the look in use")
      check(p.cardAt(1).hasCursor && !p.cardAt(0).hasCursor && !p.cardAt(2).hasCursor, "one card shows it")
    })
    step("arrows", function() { kt.keyClick(Qt.Key_Right) }, null, function() { check(p.cursor === 2, "Right: 2") })
    step("Right at the end", function() { kt.keyClick(Qt.Key_Right) }, null, function() { check(p.cursor === 2, "Right at the end stays") })
    step("Left twice", function() { kt.keyClick(Qt.Key_Left); kt.keyClick(Qt.Key_Left) }, null, function() { check(p.cursor === 0 && p.cardAt(0).hasCursor && !p.cardAt(1).hasCursor, "Left, Left: 0, and the highlight moved") })
    step("l", function() { kt.keyClick("l") }, null, function() { check(p.cursor === 1, "l is Right") })
    step("Enter on the look in use", function() { kt.keyClick(Qt.Key_Return) }, null, function() { check(panel.confirmLook === "" && root.calls().length === 0, "asks nothing") })
    step("Tab leaves the group in one press", function() { kt.keyClick(Qt.Key_Tab) }, null, function() { check(!p.activeFocus, "Tab went to the next group, not to the next card") })
    step("Shift+Tab comes back", function() { kt.keyClick(Qt.Key_Backtab) }, null, function() { check(p.activeFocus && p.cursor === 1, "back on the cards, at the look in use") })
    step("Space on another look asks", function() { kt.keyClick(Qt.Key_Left); kt.keyClick(Qt.Key_Space) }, function() { return p.box.primary.activeFocus }, function() {
      check(panel.confirmLook === "macos", "the question is about macos")
      check(p.box.primary.activeFocus, "the keyboard is on its filled button")
    })
    step("Escape", function() { kt.keyClick(Qt.Key_Escape) }, null, function() {
      check(panel.confirmLook === "" && p.activeFocus && root.calls().length === 0 && root.closed === 0, "cancelled, the cards have the keyboard, nothing ran, the card stayed open")
    })
    step("Enter asks again", function() { kt.keyClick(Qt.Key_Return) }, function() { return p.box.primary.activeFocus }, null)
    step("Enter runs it", function() { kt.keyClick(Qt.Key_Return) }, function() { return panel.model.acting }, null)
    step("it ends", null, function() { return root.idle() && panel.pages.opacity === 1 }, function() {
      check(root.last() === JSON.stringify(["omalook", "set", "macos", "--yes"]), "it ran omalook set macos --yes: " + root.last())
      check(p.activeFocus && p.cursor === 0, "the cards have the keyboard, on the look now in use")
    }, 12000)
    step("Escape with nothing open closes the card", function() { kt.keyClick(Qt.Key_Escape) }, null, function() { check(root.closed === 1, "the card asked to close") })
  }

  // ---- actions run detached: they outlive the panel, and a new panel picks them up (what a plugin reload does to the real one)
  readonly property string jobDir: (Quickshell.env("XDG_RUNTIME_DIR") || "") + "/omalook-panel"
  Component { id: modelComp; Model {} }
  FileView { id: anyFile; blockLoading: true; printErrors: false; atomicWrites: false }
  function readFile(path) {
    anyFile.path = path
    anyFile.reload()
    anyFile.waitForJob()
    try { return String(anyFile.text() || "") } catch (e) { return "" }
  }
  function writeFile(path, text) { anyFile.path = path; anyFile.setText(text); anyFile.waitForJob() }
  // is this process running (and not a zombie)?
  function alive(pid) {
    var stat = root.readFile("/proc/" + pid + "/stat")
    return stat !== "" && stat.slice(stat.lastIndexOf(")") + 2, stat.lastIndexOf(")") + 3) !== "Z"
  }
  function stubPid() { return parseInt(root.readFile(root.stateDir + "/stub.pid")) || 0 }
  property var oldModel: null
  property int stubWas: 0

  function detach() {
    // adoptAfter 0: this model cleans a finished job up at once (the default waits for the panel that launched it)
    var fresh = function() { var m = modelComp.createObject(root, { adoptAfter: 0 }); m.refresh(); return m }
    var settled = function() { return root.oldModel.loaded && !root.oldModel.busy }
    step("a model reads", function() { root.oldModel = fresh() }, settled, function() { check(root.oldModel.loaded && root.oldModel.lastActivity === null, "it has read the data and has no earlier action") })
    step("a held action starts", function() {
      root.writeFile(root.stateDir + "/gate", "hold\n")
      check(root.oldModel.setExtra("floating", false) === true, "accepted")
    }, function() { return root.readFile(root.jobDir + "/job.json") !== "" && root.stubPid() > 0 && root.alive(root.stubPid()) && root.oldModel.following }, function() {
      var job = JSON.parse(root.readFile(root.jobDir + "/job.json"))
      check(Object.keys(job).sort().join(",") === "arg,argv,id,kind,label,pid,pidStart,startedAt", "job.json holds the label and the argv only: " + Object.keys(job).sort().join(","))
      check(job.kind === "extraOff" && job.arg === "floating" && JSON.stringify(job.argv) === JSON.stringify(["omalook", "extras", "off", "floating"]), "it names the action and its real command")
      check(root.oldModel.acting && root.oldModel.busy && root.oldModel.activity.kind === "extraOff", "the model is busy with it")
      root.stubWas = root.stubPid()
    })
    step("the panel is destroyed", function() { root.oldModel.destroy(); root.oldModel = null }, function() { return Date.now() - root.since > 800 }, function() {
      check(root.alive(root.stubWas), "the command still runs after the model (and its processes) went away")
    })
    step("a new model finds the job running", function() { root.oldModel = fresh() }, function() { return root.oldModel.acting }, function() {
      var m = root.oldModel
      check(m.busy && m.activity.kind === "extraOff" && m.activity.arg === "floating", "it is busy with the job of the first one")
      check(m.setExtra("floating", true) === false && m.setLook("stock") === false, "one action at a time holds across the reload")
      check(root.calls().length === 1, "nothing else ran")
    })
    step("it is destroyed too, and the command is released", function() { root.oldModel.destroy(); root.oldModel = null; root.writeFile(root.stateDir + "/gate", "go\n") }, function() { return !root.alive(root.stubWas) }, function() {
      check(!root.alive(root.stubWas), "the command ended by itself")
    })
    step("a new model reports what it left", function() { root.oldModel = fresh() }, settled, function() {
      var m = root.oldModel
      check(m.lastActivity !== null && m.lastActivity.kind === "extraOff" && m.lastCode === 0, "its result: code " + m.lastCode)
      check(m.logText.indexOf("stub omalook: extras off floating") >= 0 && m.logText.indexOf("stub warning on stderr") >= 0, "its output: " + m.logText)
      check(m.lookInfo.extras.filter(function(x) { return x.name === "floating" })[0].state === "off", "the data was read again: the command did its work")
      check(root.readFile(root.jobDir + "/job.json") === "", "the job files are gone")
    })
    step("and says it once", function() { root.oldModel.destroy(); root.oldModel = fresh() }, settled, function() {
      check(root.oldModel.lastActivity === null && root.calls().length === 1, "the next model has nothing to report, and nothing ran again")
    })
    step("done", function() { root.oldModel.destroy(); root.oldModel = null }, null, null)
  }

  // Two panels (a bar widget on each monitor) follow one job: both end in a state with no error, and none says Interrupted.
  property var modelB: null
  function twomodels() {
    var settledB = function() { return root.modelB.loaded && !root.modelB.busy }
    step("two models read", function() { root.oldModel = modelComp.createObject(root); root.oldModel.refresh(); root.modelB = modelComp.createObject(root); root.modelB.refresh() },
         function() { return root.oldModel.loaded && !root.oldModel.busy && root.modelB.loaded && !root.modelB.busy }, null)
    step("the first starts a held action, the second sees it", function() {
      root.writeFile(root.stateDir + "/gate", "hold\n")
      check(root.oldModel.setExtra("floating", false) === true, "accepted")
    }, function() { return root.oldModel.following }, function() { root.modelB.refresh() })
    step("the second follows it", null, function() { return root.modelB.acting && root.modelB.following }, function() {
      check(root.modelB.activity.kind === "extraOff" && root.modelB.setLook("stock") === false, "it is busy with the job of the first")
    })
    step("released", function() { root.writeFile(root.stateDir + "/gate", "go\n") }, function() {
      return !root.oldModel.busy && !root.modelB.busy && root.oldModel.lastActivity !== null
    }, function() {
      check(root.oldModel.lastCode === 0 && root.oldModel.lastActivity.kind === "extraOff", "the first reports the result")
      // the second reports it too, or, when the first cleaned the files before its next poll, reports nothing: never an error
      var b = root.modelB
      check(b.lastCode !== b.codeInterrupted && (b.lastActivity === null || (b.lastActivity.kind === "extraOff" && b.lastCode === 0)), "the second has no interruption: " + b.lastCode + " " + JSON.stringify(b.lastActivity))
      check(!b.following && !root.oldModel.following && root.calls().length === 1, "both stopped following, and the command ran once")
    }, 12000)
    step("done", function() { root.oldModel.destroy(); root.modelB.destroy(); root.oldModel = null; root.modelB = null }, null, null)
  }

  // A command that hangs is killed after the job timeout (run.sh sets it to one second) and reported as a failure.
  function timeout() {
    step("open", function() { panel.shown = true }, root.ready, null)
    step("hold the command", function() { root.writeFile(root.stateDir + "/gate", "hold\n") }, null, null)
    action("a hung command", function() { return panel.model.setExtra("floating", false) }, ["omalook", "extras", "off", "floating"])
    step("it was killed and reported", null, null, function() {
      var f = panel.footerLine
      check(panel.model.lastCode === 124, "its exit status is 124: " + panel.model.lastCode)
      check(f.visible && f.failed && f.text === "Timed out after 30 minutes: Turn off floating", "the footer says so: " + f.text)
      check(!root.alive(root.stubPid()), "the command is gone")
    })
  }

  // Job files a panel before this one left (run.sh made them before the shell started)
  function finished() {
    var before = null
    step("open", function() { panel.shown = true }, root.ready, function() {
      var m = panel.model
      check(m.lastActivity !== null && m.lastActivity.kind === "extraOff" && m.lastActivity.arg === "floating" && m.lastCode === 0, "the result of the job is reported")
      check(m.logText.indexOf("finished while the panel was gone") >= 0, "with its output: " + m.logText)
      check(panel.footerLine.visible && !panel.footerLine.failed && panel.footerLine.text === "floating is off", "the footer says so: " + panel.footerLine.text)
      check(root.calls().length === 0, "nothing ran again")
      before = m.lastActivity
    })
    step("read again", function() { panel.model.refresh() }, function() { return root.idle() && panel.model.loaded }, function() {
      check(panel.model.lastActivity === before, "it is reported once")
    })
  }

  function interrupted() {
    step("open", function() { panel.shown = true }, root.ready, function() {
      var m = panel.model
      check(m.lastActivity !== null && m.lastCode === m.codeInterrupted, "the job that stopped without an exit status is reported as interrupted")
      var f = panel.footerLine
      check(f.visible && f.failed && f.text === "Interrupted: Turn off floating", "the footer says so: " + f.text)
      check(f.detailsAvailable && f.details.indexOf("stopped before it finished") >= 0 && f.details.indexOf("partial output") >= 0 && f.details.indexOf("Exit status") < 0, "its details have the output and no exit status: " + f.details)
      check(root.calls().length === 0 && m.loaded, "nothing ran again, and the data was read")
    })
  }

  // A finished job that nobody looked at for ten minutes is only cleaned away.
  function old() {
    step("open", function() { panel.shown = true }, root.ready, function() {
      check(panel.model.lastActivity === null && !panel.footerLine.visible, "nothing is reported")
    })
  }

  function nobin() {
    step("open with no omalook", function() { panel.shown = true }, function() { return !panel.model.busy && panel.model.readError !== "" }, function() {
      check(panel.model.readError === "error.status" && !panel.model.loaded, "it says it could not read omalook")
    }, 6000)
    step("the error page", null, null, function() {
      check(panel.errored && !panel.skeleton && !panel.stock, "the first read failed: the error page replaces the page")
      check(panel.retryButton.visible && !panel.picker.visible, "Try again is there, the look cards are not")
    })
    step("details", function() { panel.errorDetailsShown = true }, null, null)
    grab("nobin.png")
    step("Try again reads again", function() { panel.retryButton.clicked() }, function() { return panel.model.busy }, function() {
      check(!panel.retryButton.enabled, "Try again is off while it reads")
    })
    step("and fails again", null, function() { return !panel.model.busy }, function() { check(panel.errored && panel.model.readError === "error.status", "still the error page") })
  }
}
