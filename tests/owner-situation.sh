#!/bin/bash
# The owner's real situation, with the real omadows and omatosh repos (their own install.sh and extras) in a scratch HOME
# with stub `omarchy`, `omarchy-shell`, `omarchy-hyprland-workspace-layout-default` and `gsettings`: Omadows active, its
# extras turned on by its own installers before omalook existed, omadows remembering glassy and omatosh remembering
# retro-82. `add` both, `set windows`, `set macos`, `set windows`, `set stock` must end on retro-82 with every extra back to
# its recorded value. Skipped when the two repos are not at ~/github (or OMADOWS_REPO / OMATOSH_REPO), or are too old to
# say "on ours" and `previous-theme`. Nothing outside a temporary folder is read or written; `omarchy theme set` is a stub.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
omadows=${OMADOWS_REPO:-$HOME/github/omadows}
omatosh=${OMATOSH_REPO:-$HOME/github/omatosh}
for r in "$omadows" "$omatosh"; do
  grep -q 'previous-theme' "$r/extras" 2>/dev/null || { echo "owner-situation: skipped ($r is missing or has no previous-theme in extras)"; exit 0; }
done
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

b=$scratch/bin
mkdir -p "$b" "$scratch/builtin"
cat >"$b/omarchy" <<'STUB'
#!/bin/bash
# stub: theme set NAME records the theme; plugin enable|disable ID keeps a file per enabled plugin
case "$1 $2" in
  "theme set") mkdir -p "$HOME/.local/state/omarchy/current"; echo "$3" >"$HOME/.local/state/omarchy/current/theme.name" ;;
  "plugin enable") mkdir -p "$HOME/enabled"; touch "$HOME/enabled/$3" ;;
  "plugin disable") rm -f "$HOME/enabled/$3" ;;
  *) exit 2 ;;
esac
STUB
cat >"$b/omarchy-shell" <<'STUB'
#!/bin/bash
if [[ $1 == shell && $2 == listPlugins ]]; then
  if [[ -e $HOME/enabled/io.github.bmaltais.glassy ]]; then echo '[{"id":"io.github.bmaltais.glassy","enabled":true}]'
  else echo '[{"id":"io.github.bmaltais.glassy","enabled":false}]'; fi
fi
STUB
cat >"$b/omarchy-hyprland-workspace-layout-default" <<'STUB'
#!/bin/bash
f=$HOME/layout
if (($# == 0)); then cat "$f" 2>/dev/null || echo dwindle; else echo "$1" >"$f"; fi
STUB
cat >"$b/gsettings" <<'STUB'
#!/bin/bash
# stub: org.gnome.desktop.interface kept as one file per key under $HOME/gs
f=$HOME/gs/$3
case $1 in get) cat "$f" ;; set) echo "$4" >"$f" ;; *) exit 2 ;; esac
STUB
cat >"$b/omarchy-theme-default" <<'STUB'
#!/bin/bash
echo "Tokyo Night"
STUB
chmod +x "$b"/*
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

new_home() { # new_home NAME ACTIVE-THEME LAYOUT
  home=$scratch/$1
  themes=$home/.config/omarchy/themes
  mkdir -p "$home/.local/state/omarchy/current" "$home/gs" "$home/.config/omarchy" "$themes"
  echo "$2" >"$home/.local/state/omarchy/current/theme.name"
  echo "$3" >"$home/layout"
  printf "'Adwaita'\n" >"$home/gs/gtk-theme"
  printf "'Adwaita'\n" >"$home/gs/icon-theme"
  printf "'default'\n" >"$home/gs/cursor-theme"
  printf "'Adwaita Sans 11'\n" >"$home/gs/font-name"
  echo '{"plugins":[{"id":"io.github.bmaltais.startbar","alignment":"left","opacity":1,"pins":["edge"]}]}' >"$home/.config/omarchy/shell.json"
  # The downloaded appearance assets, already there (the fetch is omadows' own test's business)
  local d
  for d in themes/Omadows-Light themes/Omadows-Dark icons/Omadows-Win11 icons/Omadows-Win11-dark icons/Omadows-Cursors fonts/omadows; do
    mkdir -p "$home/.local/share/$d"
    echo x >"$home/.local/share/$d/.omadows"
  done
  mkdir -p "$home/.local/share/themes/Omadows-Light/gtk-3.0" "$home/.local/share/themes/Omadows-Dark/gtk-3.0" "$home/.local/share/icons/Omadows-Cursors/cursors"
}
# (omadows' taskview extra is on by default in the look; with no pins file it says so and installs nothing: no network, status "taskview off")
run() { env -i PATH="$b:/usr/bin" HOME="$home" LANG=C.UTF-8 DBUS_SESSION_BUS_ADDRESS=stub OMALOOK_BUILTIN_DIR="$scratch/builtin" OMADOWS_TASKVIEW_CONF=/nonexistent "$@"; }
om() { run "$root/omalook" "$@"; }
active() { cat "$home/.local/state/omarchy/current/theme.name"; }
layout() { cat "$home/layout"; }
# only the extras this replay is about: a look's newer opt-in extras (omadows' redress hook) are not its business
extras() { run bash -c "cd '$1' && ./extras status" | grep -E '^(appearance|floating|taskview|taskbar|topbar|switcher|sounds|panel) ' | tr '\n' ' '; }
sb() { jq -c '.plugins[] | select(.id == "io.github.bmaltais.startbar") | [.alignment, .opacity, .position]' "$home/.config/omarchy/shell.json"; }

# ---- before omalook: the desktop the owner had (floating layout was the original; omatosh then omadows installed by hand)
new_home owner retro-82 floating
run "$omatosh/install.sh" --files-only >/dev/null 2>&1 || fail "omatosh install failed"
run omarchy theme set glassy
run "$omadows/install.sh" --files-only >/dev/null 2>&1 || fail "omadows install failed"
run "$omadows/extras" on floating taskbar appearance switcher >/dev/null 2>&1 || fail "omadows extras on failed"
run "$omatosh/extras" on panel >/dev/null 2>&1 || fail "omatosh extras on failed"
run omarchy theme set omadows
st=$home/.local/state
[[ $(cat "$st/omadows/previous-theme") == glassy && $(cat "$st/omatosh/previous-theme") == retro-82 ]] || fail "setup: the two previous-theme files are not glassy and retro-82"
[[ -f $st/omadows/previous-layout && -f $st/omadows/taskbar.json && -d $st/omadows/appearance ]] || fail "setup: omadows' own state files are not there"
[[ $(extras "$omadows") == "appearance on ours floating on ours taskview off taskbar on ours topbar off switcher on ours sounds off " ]] || fail "setup: omadows extras: $(extras "$omadows")"
[[ $(sb) == '["center",0.85,"bottom"]' ]] || fail "setup: the taskbar preset is not applied: $(sb)"
[[ $(cat "$home/gs/gtk-theme") == "'Omadows-Dark'" || $(cat "$home/gs/gtk-theme") == "'Adwaita'" ]] || fail "setup: gtk-theme is $(cat "$home/gs/gtk-theme")"

# ---- omalook arrives
om add "$omadows" >/dev/null 2>&1 || fail "add omadows failed"
om add "$omatosh" >/dev/null 2>&1 || fail "add omatosh failed"
om set windows >"$scratch/out" 2>&1 || { fail "set windows (1) failed"; cat "$scratch/out"; }
grep -q 'your earlier theme: retro-82' "$scratch/out" || fail "set windows: did not find retro-82: $(cat "$scratch/out")"
grep -q 'already on (yours)' "$scratch/out" && fail "set windows: took an extra the look turned on for the owner's"
[[ $(active) == omadows && $(extras "$omadows") == "appearance on ours floating on ours taskview off taskbar on ours topbar off switcher on ours sounds off " ]] || fail "set windows: theme $(active), extras $(extras "$omadows")"
[[ $(extras "$omatosh") == "panel off " ]] || fail "set windows: the macOS panel is still on: $(extras "$omatosh")"
sbset() { jq --arg k "$1" --argjson v "$2" '(.plugins[] | select(.id == "io.github.bmaltais.startbar"))[$k] = $v' "$home/.config/omarchy/shell.json" >"$home/shell.new" && mv "$home/shell.new" "$home/.config/omarchy/shell.json"; }
sbset alignment '"right"'                                       # a tweak in the Windows look
om set macos >"$scratch/out" 2>&1 || { fail "set macos failed"; cat "$scratch/out"; }
[[ $(active) == glassy && $(extras "$omatosh") == "panel on ours " ]] || fail "set macos: theme $(active), panel $(extras "$omatosh")"
[[ $(extras "$omadows") == "appearance off floating on taskview off taskbar off topbar off switcher off sounds off " ]] || fail "set macos: windows extras not off (floating stays on: it was the owner's own default): $(extras "$omadows")"
[[ $(layout) == floating && $(sb) == '["left",1,null]' && ! -e $st/omadows/taskbar.json ]] || fail "set macos: layout $(layout), StartBar $(sb)"
[[ ! -e $home/.config/omarchy/plugins/io.github.bmaltais.omadows-switcher ]] || fail "set macos: the Alt+Tab plugin is still installed"
[[ $(cat "$home/gs/gtk-theme") == "'Adwaita'" && $(cat "$home/gs/icon-theme") == "'Adwaita'" && $(cat "$home/gs/cursor-theme") == "'default'" ]] || fail "set macos: GTK values not back"
sbset alignment '"middle"'                                      # a different tweak in the macOS look
om set windows >"$scratch/out" 2>&1 || { fail "set windows (2) failed"; cat "$scratch/out"; }
[[ $(sb) == '["right",0.85,"bottom"]' ]] || fail "set windows (2): the Windows tweak is not back: $(sb)"
grep -q 'windows: your tweaks are back: alignment=right' "$scratch/out" || fail "set windows (2): not said: $(cat "$scratch/out")"
[[ $(active) == omadows && $(extras "$omatosh") == "panel off " ]] || fail "set windows (2): theme $(active), panel $(extras "$omatosh")"
[[ $(extras "$omadows") == "appearance on ours floating on taskview off taskbar on ours topbar off switcher on ours sounds off " ]] || fail "set windows (2): $(extras "$omadows")"
[[ $(jq -r .previousTheme "$st/omalook/state.json") == retro-82 ]] || fail "the recorded theme changed: $(jq -r .previousTheme "$st/omalook/state.json")"

# ---- stock
sbset alignment '"top"'                                         # and the Windows look is left again
om set stock >"$scratch/out" 2>&1 || { fail "set stock failed"; cat "$scratch/out"; }
grep -q 'switching back to retro-82 (' "$scratch/out" || fail "stock: does not say what it restores and why: $(cat "$scratch/out")"
[[ $(active) == retro-82 ]] || fail "stock: theme is $(active), not retro-82"
[[ $(extras "$omadows") == "appearance off floating on taskview off taskbar off topbar off switcher off sounds off " && $(extras "$omatosh") == "panel off " ]] || fail "stock: extras: $(extras "$omadows") $(extras "$omatosh")"
[[ $(layout) == floating && $(sb) == '["left",1,null]' && $(cat "$home/gs/gtk-theme") == "'Adwaita'" ]] || fail "stock: values not back"
[[ -f $themes/omadows/.omadows && -f $themes/glassy/.omatosh ]] || fail "stock: a theme was deleted"
[[ ! -e $st/omalook/state.json ]] || fail "stock: kept the state"
om set macos >/dev/null 2>&1
[[ $(sb) == '["middle",1,null]' ]] || fail "back in macOS: its tweak is not back: $(sb)"
om set stock >"$scratch/out" 2>&1 || fail "second stock failed"
[[ $(active) == retro-82 ]] || fail "second stock changed the theme to $(active)"

# ---- a fresh machine: no states at all, tokyo-night active
new_home fresh tokyo-night dwindle
run "$omadows/install.sh" --files-only >/dev/null 2>&1
rm -rf "$st/omadows"   # install.sh recorded tokyo-night; a fresh machine has no state at all
st=$home/.local/state
om add "$omadows" >/dev/null 2>&1
om set windows >/dev/null 2>&1 || fail "fresh: set windows failed"
[[ $(layout) == floating && $(active) == omadows ]] || fail "fresh: layout $(layout), theme $(active)"
om set stock >/dev/null 2>&1 || fail "fresh: stock failed"
[[ $(active) == tokyo-night && $(layout) == dwindle && $(extras "$omadows") == "appearance off floating off taskview off taskbar off topbar off switcher off sounds off " ]] || fail "fresh: theme $(active), layout $(layout), extras $(extras "$omadows")"

# ---- the owner's own floating default, no record of omadows: left alone
new_home own tokyo-night floating
run "$omadows/install.sh" --files-only >/dev/null 2>&1
om add "$omadows" >/dev/null 2>&1
om set windows --extras floating >"$scratch/out" 2>&1 || fail "own floating: set failed"
grep -q 'extra floating is already on (yours)' "$scratch/out" || fail "own floating: not reported as the owner's: $(cat "$scratch/out")"
[[ ! -e $home/.local/state/omadows/previous-layout ]] || fail "own floating: omadows recorded a layout for it"
om set stock >/dev/null 2>&1
[[ $(layout) == floating && $(active) == tokyo-night ]] || fail "own floating: layout $(layout), theme $(active)"

((failed == 0)) && echo "owner-situation tests: ok"
exit "$failed"
