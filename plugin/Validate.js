.pragma library

// What the panel checks before it runs anything. The panel has no other logic of its own: omalook decides, these only keep a
// value that was typed (or listed) from being taken for an option, or for something it is not.

// The reserved look name: Omarchy's own style, which is not a look of any manifest. The one place the panel names it.
var STOCK = "stock"
function isStock(name) { return name === STOCK }

// A look's preview picture as `omalook status --json` gives it: an absolute path with no `..` part and no control character,
// to a png, jpg or webp. "" when it is anything else, and then nothing is loaded. (omalook already keeps the path inside the
// look's folder and refuses links; this only keeps a wrong answer from becoming a file read.)
function previewPath(text) {
  if (typeof text !== "string" || text.length === 0 || text.length > 4096) return ""
  if (text[0] !== "/" || /[\u0000-\u001f\u007f]/.test(text) || !/\.(png|jpg|webp)$/i.test(text)) return ""
  var parts = text.split("/")
  for (var i = 1; i < parts.length; i++) if (parts[i] === "" || parts[i] === "." || parts[i] === "..") return ""
  return text
}

// A theme's preview picture: previewPath, and under one of `roots` (the folders omalook reads themes from: the user's
// ~/.config/omarchy/themes and $OMARCHY_PATH/themes). omalook gives the real path of the file, so a picture anywhere else is
// not a theme's: nothing is loaded and the tile draws its palette.
function themePreviewPath(text, roots) {
  var path = previewPath(text)
  if (path === "" || !roots || typeof roots.length !== "number") return ""
  for (var i = 0; i < roots.length; i++) {
    var root = typeof roots[i] === "string" ? roots[i].replace(/\/+$/, "") : ""
    if (root.length > 1 && root[0] === "/" && path.indexOf(root + "/") === 0) return path
  }
  return ""
}

// A theme's palette as `omalook dress --list|--available --json` gives it: { background, surface, foreground, accent, colors } with
// every colour checked by hexColor, or null when there is no palette, or no usable background. A colour that is not one becomes
// the background's, and colors keeps its valid entries (at most six), so a wrong answer cannot become a binding error.
function palette(value) {
  if (!value || typeof value !== "object") return null
  var background = hexColor(value.background)
  if (background === "" || typeof value.background !== "string") return null
  var pick = function(c) { var h = typeof c === "string" ? hexColor(c) : ""; return h === "" ? background : h }
  // (a list that came through a model's record is array-like, and Array.isArray says no to it)
  var list = value.colors && typeof value.colors.length === "number" ? Array.prototype.slice.call(value.colors, 0, 6) : []
  var colors = list.filter(function(c) { return typeof c === "string" && hexColor(c) !== "" }).map(function(c) { return hexColor(c) })
  return { background: background, surface: pick(value.surface), foreground: pick(value.foreground), accent: pick(value.accent), colors: colors }
}

// A word of the CLI's own vocabulary: a look or an extra (omalook.json allows letters, digits, dots, dashes, underscores).
function word(text) {
  var t = String(text)
  return /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/.test(t) ? t : ""
}

// An Omarchy theme folder name, as listed by the CLI or the file system: no leading dash (an option) or dot, no slash, no
// control character.
function themeName(text) {
  var t = String(text)
  if (t.length === 0 || t.length > 128) return ""
  if (t[0] === "-" || t[0] === "." || /[\/\u0000-\u001f\u007f]/.test(t)) return ""
  return t
}

// The name Omarchy shows for a theme folder ("tokyo-night" is "Tokyo Night"), by the rule of omarchy-theme-list.
function prettyName(text) {
  return String(text).replace(/(^|-)([a-z])/g, function(m, dash, letter) { return dash + letter.toUpperCase() }).replace(/-/g, " ")
}

// "#rrggbb", with or without the #, in any case; "" when it is not a colour.
function hexColor(text) {
  var t = String(text).trim()
  if (t[0] !== "#") t = "#" + t
  return /^#[0-9a-fA-F]{6}$/.test(t) ? t.toLowerCase() : ""
}

// The accent presets (the Windows accent grid; a panel constant, not omalook's). `key` names the string in i18n/en.json (accent.KEY).
var ACCENT_PRESETS = [
  { key: "blue", hex: "#0078d4" }, { key: "purple", hex: "#8764b8" }, { key: "pink", hex: "#e3008c" }, { key: "red", hex: "#e81123" },
  { key: "orange", hex: "#f7630c" }, { key: "yellow", hex: "#ffb900" }, { key: "green", hex: "#107c10" }, { key: "graphite", hex: "#69797e" }
]
// The contrast below which an accent is hard to read (WCAG AA for text): omalook's own list calls it low too.
var ACCENT_CONTRAST_MIN = 4.5

// Which chip of the accent row is the one in use, from `omalook accent --status --json`: "theme" (nothing set: each theme's own),
// "wallpaper", a preset's key, "custom" (a colour that is none of the presets), or "" when nothing was read.
function accentChoice(accent) {
  if (!accent || typeof accent !== "object") return ""
  if (accent.mode === "shipped") return "theme"
  if (accent.mode === "wallpaper") return "wallpaper"
  if (accent.mode !== "given") return ""
  var base = hexColor(accent.base)
  for (var i = 0; i < ACCENT_PRESETS.length; i++) if (ACCENT_PRESETS[i].hex === base) return ACCENT_PRESETS[i].key
  return base === "" ? "" : "custom"
}

// The themes whose accent is hard to read on their own background (a measured contrast below 4.5), as omalook lists them.
function lowContrastThemes(accent) {
  var list = accent && Array.isArray(accent.themes) ? accent.themes : []
  return list.filter(function(t) { return t && typeof t.accentContrast === "number" && t.accentContrast < ACCENT_CONTRAST_MIN })
}

// A git URL for `omalook dress --install`: a scheme or git@, no spaces, never a leading dash. Omarchy's own check is the gate;
// this keeps what is typed from being read as an option or split into words.
function gitUrl(text) {
  var t = String(text).trim()
  if (t.length === 0 || t.length > 500) return ""
  return /^(https?:\/\/|ssh:\/\/|git:\/\/|git@)[^\s\u0000-\u001f]+$/.test(t) ? t : ""
}

// The last `lines` lines of a command's output, at most `chars` characters, without the control characters of a terminal.
function tail(text, lines, chars) {
  var clean = String(text).replace(/\u001b\[[0-9;?]*[A-Za-z]/g, "").replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, "")
  var all = clean.split("\n")
  while (all.length > 0 && all[all.length - 1].trim() === "") all.pop()
  var out = all.slice(Math.max(0, all.length - lines)).join("\n")
  return out.length > chars ? out.slice(out.length - chars) : out
}

// JSON of a command's output, or null.
function parseJson(text) {
  try { return JSON.parse(String(text)) } catch (e) { return null }
}

// ---- the themes of a look that dresses them: one entry per source theme (what `dress --available --json` lists), plus a dressed
// theme whose source is gone (it can still be used). An entry is what a ThemeTile draws:
//   key, source, label (the pretty name), origin ("user" or "omarchy"), preview, palette, dressed, useName (the dressed theme's
//   folder, "" when not dressed yet), active, isNew (yours and not dressed yet), blocked + reason (cannot be dressed), stale (the
//   original changed), gone (the original is not installed), links (broken wallpaper links), modulesStale, own (false here).
function themeEntries(available, dressed, activeTheme) {
  activeTheme = typeof activeTheme === "string" ? activeTheme : ""
  var byName = Object.create(null)
  var used = Object.create(null)
  var list = []
  dressed.forEach(function(d) { byName[d.name] = d })
  var build = function(key, source, origin, a, d, useName) {
    var canDress = a ? a.canDress !== false : false
    var dressedNow = useName !== ""
    // in use: the theme the status names (a dressed theme by its folder, a plain one by its own name)
    var active = activeTheme !== "" && (useName === activeTheme || (!dressedNow && source === activeTheme))
    return {
      key: key, source: source, label: prettyName(source), origin: origin,
      preview: (a && a.preview) || (d && d.preview) || null, palette: (a && a.palette) || (d && d.palette) || null,
      dressed: dressedNow, useName: useName, canDress: canDress, active: active, own: false,
      blocked: !dressedNow && !canDress, reason: a && a.reason ? String(a.reason) : "",
      isNew: origin === "user" && !dressedNow && canDress,
      stale: d !== null && d.sourceUpdated === true, gone: d !== null && d.sourceInstalled === false,
      links: d !== null && Number(d.brokenLinks) > 0 ? Number(d.brokenLinks) : 0, modulesStale: d !== null && d.modulesStale === true
    }
  }
  available.forEach(function(a) {
    var as = typeof a.dressedAs === "string" && themeName(a.dressedAs) !== "" ? a.dressedAs : ""
    if (as !== "") used[as] = true
    list.push(build("source:" + a.name, a.name, a.origin === "user" ? "user" : "omarchy", a, as !== "" && byName[as] ? byName[as] : null, as))
  })
  dressed.forEach(function(d) {
    if (used[d.name]) return
    list.push(build("dressed:" + d.name, typeof d.source === "string" && themeName(d.source) !== "" ? d.source : d.name, "user", null, d, d.name))
  })
  return list
}

// in use first, then dressed (ready), then yours and new, then the rest, then a dressed one whose original is gone, then the ones
// that cannot be used; by name inside each
function themeRank(e) { return e.active ? 0 : (e.gone ? 4 : (e.dressed ? 1 : (e.blocked ? 5 : (e.isNew ? 2 : 3)))) }
function sortThemes(list) {
  return list.slice().sort(function(a, b) { return themeRank(a) - themeRank(b) || a.label.toLowerCase().localeCompare(b.label.toLowerCase()) })
}

// The tiles of the main page: the look's own (given first), then the theme in use, then the best of the others, `max` in all.
function mainTiles(own, themes, max) {
  var out = own.slice(0, max)
  return out.concat(sortThemes(themes).slice(0, Math.max(0, max - out.length)))
}

// does a theme match what was typed in the filter (its name, or the folder it is made from)
function themeMatches(entry, query) {
  var q = String(query).trim().toLowerCase()
  return q === "" || entry.label.toLowerCase().indexOf(q) >= 0 || entry.source.toLowerCase().indexOf(q) >= 0
}

// The direction word of an arrow, Home or End key (a Qt.Key_ value), or "".
function keyDirection(key) {
  switch (key) {
    case Qt.Key_Left: return "left"
    case Qt.Key_Right: return "right"
    case Qt.Key_Up: return "up"
    case Qt.Key_Down: return "down"
    case Qt.Key_Home: return "home"
    case Qt.Key_End: return "end"
  }
  return ""
}

// Where a cursor goes in a grid of `count` items, `columns` to a row, for "left", "right", "up", "down", "home" or "end"; -1 when
// the word is none of them. Down from a column the last row lacks goes to the last item.
function gridMove(dir, cursor, count, columns) {
  var last = count - 1
  switch (dir) {
    case "left": return Math.max(0, cursor - 1)
    case "right": return Math.min(last, cursor + 1)
    case "up": return cursor - columns >= 0 ? cursor - columns : cursor
    case "down": return cursor + columns <= last ? cursor + columns : (Math.floor(cursor / columns) < Math.floor(last / columns) ? last : cursor)
    case "home": return 0
    case "end": return last
  }
  return -1
}

// ---- extras
// An extra the user set up themselves: on, and neither turned on by omalook nor recorded by it. It stays as it is.
function extraIsYours(extra) { return extra.state === "on" && extra.ours !== true && extra.managed !== true }
// What an extra is called: the look's plain label, else its name.
function extraLabel(extra) { return typeof extra.label === "string" && extra.label.trim() !== "" ? extra.label : extra.name }
