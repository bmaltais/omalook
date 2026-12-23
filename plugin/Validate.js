.pragma library

// What the panel checks before it runs anything. The panel has no other logic of its own: omalook decides, these only keep a
// value that was typed (or listed) from being taken for an option, or for something it is not.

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
