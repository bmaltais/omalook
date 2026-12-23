import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "omalook-panel"

// The panel's card, loaded in a scratch shell (tests/panel/run.sh) with a stub omalook, offscreen: a scenario of steps (PANEL_SCENARIO)
// that calls the model the way the buttons do and checks what was run (the stub records every argv) and what the model then
// knows. Prints "TEST ok|FAIL: ..." lines and "TEST DONE". With PANEL_OUT set it also saves pictures of the card.
ShellRoot {
  id: root

  readonly property string scenario: Quickshell.env("PANEL_SCENARIO") || "windows"
  readonly property string stateDir: Quickshell.env("PANEL_STATE") || ""
  readonly property string outDir: Quickshell.env("PANEL_OUT") || ""
  property int failures: 0

  FloatingWindow {
    id: win
    implicitWidth: 460
    implicitHeight: 1400
    color: Commons.Color.background
    Content {
      id: panel
      anchors.fill: parent
      anchors.margins: 12
      foreground: Commons.Color.foreground
    }
  }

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
  function grab(file) {
    step("picture " + file, function() {
      root.grabbed = false
      if (root.outDir === "") { root.grabbed = true; return }
      panel.grabToImage(function(result) { result.saveToFile(root.outDir + "/" + file); root.grabbed = true })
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

  Component.onCompleted: {
    if (scenario === "windows") windows()
    else if (scenario === "one") one()
    else if (scenario === "macos") macos()
    else if (scenario === "fail") fail()
    else if (scenario === "nobin") nobin()
    else if (scenario === "slow") slow()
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
      check(names(m.undressed) === "aether,broken-theme,zen", "the themes you installed that are not dressed: " + names(m.undressed))
      check(m.undressedReady === 2 && m.canDressAll, "two of them can be dressed, so Dress all is offered")
      check(m.installable.join(",") === "rose-pine,tokyo-night", "Omarchy's own themes that are not dressed are in the list: " + m.installable.join(","))
      check(m.staleCount === 1, "one dressed theme has an updated source")
      var redress = m.lookInfo.extras.filter(function(x) { return x.name === "redress" })[0]
      check(redress && redress.state === "off" && redress.description.indexOf("windows-THEME") >= 0, "the redress extra comes with its description")
    })
    grab("windows.png")
    step("a confirmation", function() { panel.confirmLook = "macos"; panel.outputShown = true }, null, null)
    grab("windows-confirm.png")
    step("close the confirmation", function() { panel.confirmLook = "" }, null, null)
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
    action("a look that is not installed asks for --yes", function() { return panel.model.setLook("macos") }, ["omalook", "set", "macos", "--yes"])
    step("the look is macos now", null, null, function() { check(panel.model.status.look === "macos" && panel.model.canDress, "macos can dress, as omatosh reports now") })
    action("an installed look needs no --yes", function() { return panel.model.setLook("windows") }, ["omalook", "set", "windows"])
    action("stock", function() { return panel.model.setLook("stock") }, ["omalook", "set", "stock"])
    action("back to windows", function() { return panel.model.setLook("windows") }, ["omalook", "set", "windows"])

    // what is typed or listed never becomes an option or a command
    refused("a theme that starts with a dash", function() { return panel.model.dressTheme("-x") })
    refused("a theme with a slash", function() { return panel.model.useTheme("a/b") })
    refused("remove of a dotted name", function() { return panel.model.removeTheme(".hidden") })
    refused("a URL that is an option", function() { return panel.model.installTheme("--help") })
    refused("a URL with a space", function() { return panel.model.installTheme("https://x.invalid/y z") })
    refused("a URL with a newline", function() { return panel.model.installTheme("https://x.invalid/y\n--no-switch") })
    refused("an accent that is no colour", function() { return panel.model.applyAccent("red") })
    refused("an accent with a second option", function() { return panel.model.applyAccent("#e81123 --reset") })
    refused("a look with a space", function() { return panel.model.setLook("a b") })
    refused("an extra with a semicolon", function() { return panel.model.setExtra("x;y", true) })
    refused("re-dress of a theme whose source is gone", function() { return panel.model.redress(panel.model.dressed[1]) })
    action("a theme name full of shell syntax stays one argument", function() { return panel.model.dressTheme("$(touch pwned) ; `id` 'q'") }, ["omalook", "dress", "$(touch pwned) ; `id` 'q'"])
    action("use", function() { return panel.model.useTheme("windows-nord") }, ["omarchy", "theme", "set", "windows-nord"])
    action("re-dress", function() { return panel.model.redress(panel.model.dressed[0]) }, ["omalook", "dress", "frost"])
    action("remove", function() { return panel.model.removeTheme("windows-nord") }, ["omalook", "dress", "--remove", "windows-nord"])
    action("install", function() { return panel.model.installTheme("  https://github.com/erikrjohansson/omarchy-sleighride-theme  ") }, ["omalook", "dress", "--install", "https://github.com/erikrjohansson/omarchy-sleighride-theme"])
    refused("a theme named like an option", function() { return panel.model.dressTheme("--all") })
    action("dress one undressed theme", function() { return panel.model.dressTheme("zen") }, ["omalook", "dress", "zen"])
    step("it was read again", null, null, function() {
      var m = panel.model
      check(m.undressed.map(function(r) { return r.name }).join(",") === "aether,broken-theme", "zen is dressed now: " + m.undressed.length + " left")
      check(m.undressedReady === 1 && !m.canDressAll, "one theme is left to dress, so Dress all is hidden")
    })
    refused("Dress all with one theme left", function() { return panel.model.dressAll() })
    action("update the dressed themes", function() { return panel.model.refreshStale() }, ["omalook", "dress", "--refresh-stale"])
    step("the update was read again", null, null, function() { check(panel.model.staleCount === 0 && panel.model.dressed[0].sourceUpdated === false, "no dressed theme has an updated source") })
    refused("update with nothing to update", function() { return panel.model.refreshStale() })
    step("two themes to dress again", function() { root.undress("zen") }, function() { return root.idle() }, function() {
      check(panel.model.canDressAll, "Dress all is offered again")
    })
    grab("windows-undressed.png")
    action("dress all", function() { return panel.model.dressAll() }, ["omalook", "dress", "--all"])
    step("dress all was read again", null, null, function() {
      var m = panel.model
      check(m.undressed.map(function(r) { return r.name }).join(",") === "broken-theme" && m.undressedReady === 0 && !m.canDressAll, "only the theme that cannot be dressed is left: " + m.undressed.length)
    })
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
  FileView { id: undressFile; blockLoading: true; printErrors: false; atomicWrites: false }

  // One theme that can be dressed, one that cannot: Dress all is not offered, and the button of a theme runs its own command.
  function one() {
    step("open", function() { panel.shown = true }, root.ready, function() {
      var m = panel.model
      check(m.undressed.map(function(r) { return r.name }).join(",") === "aether,broken-theme", "aether and broken-theme are not dressed")
      check(m.undressedReady === 1 && !m.canDressAll, "one can be dressed, Dress all is hidden")
      check(m.undressed[1].canDress === false && m.undressed[1].reason.indexOf("colors.toml") >= 0, "the other one says why it cannot")
    })
    grab("undressed-one.png")
    refused("Dress all with one theme", function() { return panel.model.dressAll() })
    action("dress the one", function() { return panel.model.dressTheme("aether") }, ["omalook", "dress", "aether"])
    step("it was read again", null, null, function() {
      check(panel.model.undressed.map(function(r) { return r.name }).join(",") === "broken-theme" && panel.model.undressedReady === 0, "aether is dressed now")
    })
  }

  function macos() {
    step("open", function() { panel.shown = true }, root.ready, function() {
      var m = panel.model
      check(m.status.look === "macos" && m.lookInstalled, "the current look is macos")
      check(m.canDress && m.canAccent, "macos can dress and set an accent, as omatosh reports now")
      check(m.dressed.length > 0 && m.available.length > 0 && m.accent !== null, "its dressed themes, available themes and accent were read")
    })
    grab("macos.png")
  }

  function fail() {
    step("open", function() { panel.shown = true }, root.ready, null)
    action("a failing command", function() { return panel.model.setExtra("floating", false) }, ["omalook", "extras", "off", "floating"])
    step("what it left", null, null, function() {
      var m = panel.model
      check(m.lastCode === 3, "its exit status is kept: " + m.lastCode)
      check(m.logText.indexOf("stub omalook") >= 0, "its output is kept")
      check(m.lookInfo.extras.filter(function(x) { return x.name === "floating" })[0].state === "on", "the data was read again, and floating is still on")
    })
    step("the panel is usable again", function() { panel.outputShown = true }, null, function() { check(!panel.model.busy, "not busy") })
    grab("failed.png")
  }

  function slow() {
    var late = 0
    step("open with a reader that is too slow", function() { panel.model.readTimeout = 500; panel.shown = true }, function() { return !panel.model.busy && panel.model.readError !== "" }, function() {
      check(panel.model.readError === "error.status" && !panel.model.loaded, "the watchdog gave up")
      late = Date.now()
    }, 6000)
    step("the late answer is not heard", null, function() { return Date.now() - late > 3000 }, function() {
      check(!panel.model.loaded && panel.model.status === null && panel.model.readError === "error.status" && !panel.model.busy, "the reader's late exit changed nothing")
    }, 8000)
  }

  function nobin() {
    step("open with no omalook", function() { panel.shown = true }, function() { return !panel.model.busy && panel.model.readError !== "" }, function() {
      check(panel.model.readError === "error.status" && !panel.model.loaded, "it says it could not read omalook")
    }, 6000)
    grab("nobin.png")
  }
}
