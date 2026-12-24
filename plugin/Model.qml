import QtQuick
import Quickshell
import Quickshell.Io
import "Validate.js" as Validate

// What the panel knows and does. It has no logic of its own: everything it shows is read from omalook's JSON
// (`status --json`, `dress --list --json`, `dress --available --json`, `accent --status --json`) and every action is one omalook command, run as an argv
// array (no shell, so a theme name or a URL that was typed cannot become a command). One command at a time; after each, the
// JSON is read again.
//
// The reads are children of the panel. An action is not: the shell destroys the panel when it reloads its plugins, which an action
// often causes (a look's own panel extra, the taskview), and a child would die half way through a switch. Actions run through
// run-detached (a wrapper in its own session that keeps the output and the exit status in files), and this model follows
// that job: a new panel after a reload finds it again, shows it running, and reports its result.
Item {
  id: root
  visible: false

  readonly property string homeDir: Quickshell.env("HOME") || ""
  // The shell does not always have ~/.local/bin (where omalook's install.sh puts it) on its PATH.
  readonly property string searchPath: homeDir + "/.local/bin:" + (Quickshell.env("PATH") || "/usr/local/bin:/usr/bin:/bin")

  // ---- what omalook said
  property var status: null
  property var dressed: []
  property var available: []           // installed themes that could be dressed (dress --available --json), dressed or not
  property var accent: null
  property string readError: ""        // a key of i18n/en.json, or ""
  property bool loaded: false

  readonly property var lookInfo: {
    if (!status) return null
    for (var i = 0; i < status.looks.length; i++) if (status.looks[i].name === status.look) return status.looks[i]
    return null
  }
  readonly property bool lookInstalled: lookInfo !== null && lookInfo.installState === "installed"
  // The look's extras (label and summary are the look's own plain words); [] for stock and for a look that is not installed.
  readonly property var extras: lookInstalled && Array.isArray(lookInfo.extras) ? lookInfo.extras : []
  readonly property bool canDress: lookInstalled && lookInfo.dress === true
  readonly property bool canAccent: canDress && lookInfo.accent === true

  // The themes of a look that dresses them, one entry per source theme (see Validate.themeEntries); [] for a look that does not.
  readonly property var themes: canDress ? Validate.themeEntries(available, dressed, status ? status.activeTheme : "") : []
  // Themes of yours that are not dressed yet and can be: what `dress --all` styles.
  readonly property int newCount: themes.filter(function(e) { return e.isNew }).length
  // The folders a theme's preview picture may be in (omalook gives the real path of the file; a picture anywhere else is not loaded).
  readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || (homeDir + "/.local/share/omarchy")
  readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")
  readonly property var themeRoots: [configDir + "/omarchy/themes", omarchyPath + "/themes"]
  // Dressed themes whose look files (the bar's and the windows' settings) are older than the look's.
  readonly property int modulesStaleCount: dressed.filter(function(r) { return r.modulesStale === true }).length
  // Dressed themes whose source theme changed since.
  readonly property int staleCount: dressed.filter(function(r) { return r.sourceUpdated === true }).length

  // ---- what is running
  property bool reading: false          // the JSON is being read
  property bool acting: false           // an action runs, and then the JSON is read again
  readonly property bool busy: reading || acting
  property var activity: null           // { kind, arg } of the action that runs now
  // The last action: what it was, its exit status, the tail of its output.
  property var lastActivity: null
  property int lastCode: 0
  property string logText: ""
  // lastCode of a job that stopped without an exit status (its wrapper was killed): the panel says Interrupted, not an exit status.
  readonly property int codeInterrupted: -2

  // The wrapper of the actions (a script beside this file; run through bash, so it needs no executable bit). It finds its job
  // folder itself, so the panel and the tests only differ by XDG_RUNTIME_DIR.
  readonly property string wrapper: decodeURIComponent(Qt.resolvedUrl("run-detached").toString().replace(/^file:\/\//, ""))
  property bool following: false        // a job is running and is polled
  property int pollFailures: 0
  property int pollInterval: 500
  property bool ownJob: false           // this model launched the job it follows: it cleans the job's files up
  // A job that ended is cleaned up by the panel that launched it, or by any panel once it is this many seconds old (the
  // launcher polls every pollInterval, so one that is still there has reported it by then).
  property int adoptAfter: 5
  property string seenJobId: ""         // the last job this model reported, so one that was left in place is reported once

  // One command, its output and exit status. `finished` comes once, when the process has ended and both streams are read.
  component Runner: Process {
    id: runner
    property string outText: ""
    property string errText: ""
    property int code: -1
    property bool outDone: false
    property bool errDone: false
    property bool ended: false
    property bool reported: false
    property int generation: 0   // root.generation when it started: after the watchdog gave up, what it reports is not wanted
    signal finished(int code, string out, string err)

    environment: ({ "PATH": root.searchPath })

    function start(argv) {
      outText = ""; errText = ""; code = -1; outDone = false; errDone = false; ended = false; reported = false
      generation = root.generation
      command = argv
      running = true
      startCheck.restart()
    }
    function report() {
      if (reported) return
      reported = true
      if (generation !== root.generation) return
      finished(code, outText, errText)
    }
    function check() { if (outDone && errDone && ended) report() }

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: { runner.outText = text; runner.outDone = true; runner.check() }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: { runner.errText = text; runner.errDone = true; runner.check() }
    }
    onExited: function(exitCode) {
      runner.code = exitCode
      runner.ended = true
      runner.check()
      grace.restart()
    }
    // A command that could not start (no such program) never exits: Quickshell only logs it. That is a failure as well.
    property Timer startCheck: Timer {
      interval: 300
      onTriggered: if (!runner.running && !runner.ended && !runner.reported) { runner.code = 127; runner.outDone = true; runner.errDone = true; runner.ended = true; runner.report() }
    }
    // A stream that never says it ended must not keep the panel waiting.
    property Timer grace: Timer { interval: 400; onTriggered: if (runner.ended) runner.report() }
  }

  Runner { id: statusRun; onFinished: function(code, out) { root.statusRead(code, out) } }
  Runner { id: dressRun; onFinished: function(code, out) { root.dressRead(code, out) } }
  Runner { id: availableRun; onFinished: function(code, out) { root.availableRead(code, out) } }
  Runner { id: accentRun; onFinished: function(code, out) { root.accentRead(code, out) } }
  Runner { id: launchRun; onFinished: function(code, out, err) { root.launched(code, err) } }
  Runner { id: pollRun; onFinished: function(code, out, err) { root.polled(code, out, err) } }
  Runner { id: cleanRun; onFinished: function() { root.startReads() } }

  property int readsLeft: 0
  // Raised when the watchdog gives up on the readers: one that was killed (or is only slow) and exits later is not heard.
  property int generation: 0
  property int readTimeout: 20000

  // Look at the job folder first: an action that a panel before this one started may still run, or have finished unseen.
  function refresh() {
    if (busy) return
    reading = true
    pollRun.start(wrapperArgv(["poll"]))
  }

  function wrapperArgv(args) { return ["bash", wrapper].concat(args) }

  function startReads() {
    reading = true
    readsLeft = 1
    watchdog.restart()
    statusRun.start(["omalook", "status", "--json"])
  }

  function readDone() {
    readsLeft--
    if (readsLeft > 0) return
    watchdog.stop()
    reading = false
    acting = false
    activity = null
  }

  function statusRead(code, out) {
    var data = Validate.parseJson(out)
    if (code !== 0 || !data || !Array.isArray(data.looks) || typeof data.look !== "string") {
      readError = "error.status"
      readDone()
      return
    }
    readError = ""
    status = data
    loaded = true
    readsLeft = 1 + (canDress ? 2 : 0) + (canAccent ? 1 : 0)
    if (canDress) {
      dressRun.start(["omalook", "dress", "--list", "--json"])
      availableRun.start(["omalook", "dress", "--available", "--json"])
    } else {
      dressed = []
      available = []
    }
    if (canAccent) accentRun.start(["omalook", "accent", "--status", "--json"])
    else accent = null
    readDone()
  }

  function dressRead(code, out) {
    var data = Validate.parseJson(out)
    if (code === 0 && Array.isArray(data)) {
      dressed = data.filter(function(r) { return r && typeof r.name === "string" && Validate.themeName(r.name) !== "" })
    } else {
      dressed = []
      readError = "error.dress"
    }
    readDone()
  }

  function availableRead(code, out) {
    var data = Validate.parseJson(out)
    if (code === 0 && Array.isArray(data)) {
      available = data.filter(function(r) { return r && typeof r.name === "string" && Validate.themeName(r.name) !== "" })
    } else {
      available = []
      readError = "error.available"
    }
    readDone()
  }

  function accentRead(code, out) {
    var data = Validate.parseJson(out)
    if (code === 0 && data && typeof data === "object" && Array.isArray(data.themes)) accent = data
    else { accent = null; readError = "error.accent" }
    readDone()
  }

  // Nothing may leave the panel waiting for ever on a command that cannot start (no omalook on the PATH).
  Timer {
    id: watchdog
    interval: root.readTimeout
    onTriggered: {
      root.generation++
      statusRun.running = false
      dressRun.running = false
      availableRun.running = false
      accentRun.running = false
      if (!root.loaded) root.readError = "error.status"
      root.readsLeft = 0
      root.readDone()
    }
  }

  // ---- the actions: one omalook command each, run detached (see the top)
  // act(kind, arg, argv): false when something runs already (the panel disables its buttons then too).
  function act(kind, arg, argv) {
    if (busy) return false
    activity = { kind: kind, arg: arg }
    acting = true
    launchRun.start(wrapperArgv(["start", kind, arg, "--"].concat(argv)))
    return true
  }

  // The wrapper has started the job (code 0) or could not (a job runs already, no setsid, a job folder that is not ours).
  function launched(code, err) {
    if (code !== 0) {
      jobEnded(activity, code, err, "", false)
      return
    }
    pollFailures = 0
    ownJob = true
    following = true
    pollTimer.restart()
    pollNow()
  }

  function pollNow() {
    if (!pollRun.running) pollRun.start(wrapperArgv(["poll"]))
  }

  Timer {
    id: pollTimer
    interval: root.pollInterval
    repeat: true
    onTriggered: root.pollNow()
  }

  function polled(code, out, err) {
    var d = Validate.parseJson(out)
    if (code !== 0 || !d || typeof d.state !== "string") {
      // A poll that cannot run is retried; a few in a row end the wait (nothing may keep the panel busy for ever).
      if (following && ++pollFailures >= 6) jobEnded(activity, 1, err, "", ownJob)
      else if (!following) startReads()
      return
    }
    pollFailures = 0
    var job = d.job && typeof d.job === "object" ? d.job : null
    var seen = job && typeof job.kind === "string" ? { kind: job.kind, arg: typeof job.arg === "string" ? job.arg : "" } : null
    var id = job && typeof job.id === "string" ? job.id : ""
    var log = typeof d.log === "string" ? d.log : ""
    if (d.state === "running" && seen) {
      // A job of an earlier panel, or of another one: busy until it ends.
      if (!following) { activity = seen; acting = true; reading = false; following = true; pollTimer.restart() }
    } else if ((d.state === "done" || d.state === "interrupted") && seen) {
      if (!following && id !== "" && id === seenJobId) { startReads(); return }   // reported already
      var done = d.state === "done"
      jobEnded(seen, done ? (typeof d.code === "number" ? d.code : 1) : codeInterrupted, log, id,
               ownJob || !done || (typeof d.age === "number" && d.age >= adoptAfter))
    } else {
      // No job: another panel reported and cleaned it first, or there never was one. That is not an interruption (only the
      // state "interrupted" is): read the data and show nothing.
      following = false
      ownJob = false
      pollTimer.stop()
      startReads()
    }
  }

  // The job is over: keep what it said, clean its files when this model should (a failed start has none), and read the data again.
  function jobEnded(job, code, log, id, clean) {
    following = false
    pollTimer.stop()
    ownJob = false
    if (id !== "") seenJobId = id
    lastActivity = job
    lastCode = code
    logText = Validate.tail(String(log).replace(/\n+$/, ""), 14, 3000)
    if (clean) cleanRun.start(wrapperArgv(["clean"]))
    else startReads()
  }

  function lookState(name) {
    if (!status) return ""
    for (var i = 0; i < status.looks.length; i++) if (status.looks[i].name === name) return status.looks[i].installState
    return ""
  }

  // Switch the whole desktop. A look that is not installed is installed first; the panel has asked for that (the CLI would
  // ask on a terminal, and there is none here).
  function setLook(name) {
    if (!Validate.isStock(name) && Validate.word(name) === "") return false
    var argv = ["omalook", "set", name]
    if (!Validate.isStock(name) && lookState(name) !== "installed") argv.push("--yes")
    return act("look", name, argv)
  }

  // `label` is what the footer calls it (the extra's plain name); the command gets `name`.
  function setExtra(name, on, label) {
    if (Validate.word(name) === "") return false
    return act(on ? "extraOn" : "extraOff", label ? label : name, ["omalook", "extras", on ? "on" : "off", name])
  }

  // Style the themes of yours that are not styled yet (the panel shows the button when there are any).
  function dressAll() {
    if (newCount === 0) return false
    return act("dressAll", "", ["omalook", "dress", "--all"])
  }

  // Dress again every dressed theme whose source theme changed.
  function refreshStale() {
    if (staleCount === 0) return false
    return act("refreshStale", "", ["omalook", "dress", "--refresh-stale"])
  }

  // Bring the look files of every dressed theme up to date (it takes no theme: omalook does them all).
  function refreshModules() {
    if (modulesStaleCount === 0) return false
    return act("refreshModules", "", ["omalook", "dress", "--refresh-modules"])
  }

  // The three things a tile does. `entry` is a tile's entry (Validate.themeEntries, or one of the look's own themes); the
  // activity's `arg` is the name to show ("Nord is in use"), and the command gets the folder names.
  // Use: a dressed theme is set; one that is not dressed yet is dressed and set in one command.
  function useEntry(entry) {
    if (!entry) return false
    if (entry.useName !== "") {
      if (Validate.themeName(entry.useName) === "") return false
      return act("use", entry.label, ["omarchy", "theme", "set", entry.useName])
    }
    if (entry.canDress !== true || Validate.themeName(entry.source) === "") return false
    return act("use", entry.label, ["omalook", "dress", entry.source, "--use"])
  }

  // Dress it again from the theme it was made from.
  function refreshEntry(entry) {
    if (!entry || !entry.dressed || entry.gone || Validate.themeName(entry.source) === "") return false
    return act("redress", entry.label, ["omalook", "dress", entry.source])
  }

  function removeEntry(entry) {
    if (!entry || !entry.dressed || entry.active || entry.own || Validate.themeName(entry.useName) === "") return false
    return act("remove", entry.label, ["omalook", "dress", "--remove", entry.useName])
  }

  function installTheme(url) {
    var clean = Validate.gitUrl(url)
    if (clean === "") return false
    return act("install", clean, ["omalook", "dress", "--install", clean])
  }

  function applyAccent(text) {
    var color = Validate.hexColor(text)
    if (color === "") return false
    return act("accent", color, ["omalook", "accent", color])
  }

  function accentFromWallpaper() { return act("accentWallpaper", "", ["omalook", "accent", "--from-wallpaper"]) }
  function accentReset() { return act("accentReset", "", ["omalook", "accent", "--reset"]) }
}
