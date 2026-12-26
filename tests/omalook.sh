#!/bin/bash
# omalook against fake looks (tests/fixtures/look) in scratch homes, with stub `omarchy`: nothing outside a temporary
# folder is read or written, and `omarchy theme set` is never run for real. Prompts are answered through a real pty
# (tests/pty-answer.py). Prints a FAIL line per problem; exits 1 on any. scripts/check runs it.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

mkdir -p "$scratch/bin" "$scratch/builtin"
cat >"$scratch/bin/omarchy" <<'STUB'
#!/bin/bash
# stub: `omarchy theme set NAME` records NAME as the active theme (fails when FAIL_THEME is set). The plugin commands
# (`plugin enable|disable|list`, `bar put`) are only written to $HOME/shellcalls; FAIL_SHELL makes them fail.
case "$1 $2" in
  "theme set")
    [[ -z ${FAIL_THEME:-} ]] || exit 1
    mkdir -p "$HOME/.local/state/omarchy/current"
    echo "$3" >"$HOME/.local/state/omarchy/current/theme.name"
    echo "theme $3" >>"$HOME/calls"
    ;;
  "plugin list") echo "$PANEL_LIST" ;;
  "plugin enable" | "plugin disable" | "bar put")
    [[ -z ${FAIL_SHELL:-} ]] || exit 1
    echo "$*" >>"$HOME/shellcalls"
    ;;
  *) exit 2 ;;
esac
STUB
cat >"$scratch/bin/omarchy-shell" <<'STUB'
#!/bin/bash
# stub: records its arguments in $HOME/shellcalls (fails when FAIL_SHELL is set); `shell toggle` answers $TOGGLE_ANSWER
[[ -z ${FAIL_SHELL:-} ]] || exit 1
echo "shell: $*" >>"$HOME/shellcalls"
[[ $2 != toggle ]] || echo "${TOGGLE_ANSWER:-true}"
STUB
chmod +x "$scratch/bin/omarchy" "$scratch/bin/omarchy-shell"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

# mk_look NAME [nodress]: a fake look as a git repo in $scratch/repos/NAME, pinned as a built-in entry (nodress: its manifest has no dress key)
mk_look() {
  local name=$1 repo=$scratch/repos/$1 f
  mkdir -p "$repo"
  for f in omalook.json install.sh uninstall.sh extras dress accent; do
    sed -e "s/@NAME@/$name/g" -e "s#@URL@#file://$repo#g" "$root/tests/fixtures/look/$f" >"$repo/$f"
  done
  chmod +x "$repo/install.sh" "$repo/uninstall.sh" "$repo/extras" "$repo/dress" "$repo/accent"
  if [[ ${2:-} == nodress ]]; then jq 'del(.dress, .label, .tagline, (.extras.available[] | .label, .summary))' "$repo/omalook.json" >"$repo/omalook.json.new" && mv "$repo/omalook.json.new" "$repo/omalook.json"; fi
  git -C "$repo" init -q -b main && git -C "$repo" add -A && git -C "$repo" commit -q -m "$name"
  OMALOOK_BUILTIN_DIR=$scratch/builtin "$root/scripts/pin" "$name" "$repo" >/dev/null
}
mk_look one
mk_look two
mk_look plain nodress
commit_one=$(git -C "$scratch/repos/one" rev-parse HEAD)

new_home() {
  home=$scratch/$1
  themes=$home/.config/omarchy/themes
  state=$home/.local/state/omalook/state.json
  mkdir -p "$home/.local/state/omarchy/current" "$themes"
  echo "${2:-tokyo-night}" >"$home/.local/state/omarchy/current/theme.name"
  rm -f "$home/calls"
}
run() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 OMALOOK_BUILTIN_DIR="${builtin:-$scratch/builtin}" "$@"; }
om() { run "$root/omalook" "$@"; }
# status_pin NAME: the text of `omalook status` is exactly tests/fixtures/status/NAME.want (the JSON is a second view of it)
status_pin() {
  om status >"$scratch/status.txt" 2>&1
  cmp -s "$scratch/status.txt" "$root/tests/fixtures/status/$1.want" || fail "status text changed ($1): $(diff "$root/tests/fixtures/status/$1.want" "$scratch/status.txt")"
}
# status_json: omalook status --json is one JSON object on stdout and nothing on stderr
status_json() {
  om status --json >"$scratch/status.json" 2>"$scratch/status.err"; local rc=$?
  { [[ $rc == 0 && ! -s $scratch/status.err ]] && jq -e 'type == "object"' "$scratch/status.json" >/dev/null; } || fail "status --json: exit $rc, stderr $(cat "$scratch/status.err"), stdout $(cat "$scratch/status.json")"
}
ompty() { local answer=$1; shift; run python3 -I "$root/tests/pty-answer.py" "$answer" "$root/omalook" "$@"; }
active() { cat "$home/.local/state/omarchy/current/theme.name"; }
calls() { cat "$home/calls" 2>/dev/null || true; }
extras_on() { run bash -c "cd '$scratch/repos/$1' && ./extras status" | sed -n 's/ on\( ours\)\{0,1\}$//p' | tr '\n' ' '; }
st() { jq -c "$1" "$state"; }

# ---- set on an installed look: extras on (defaults only), the theme, the earlier theme recorded
new_home installed
run "$scratch/repos/one/install.sh" --files-only
: >"$home/calls"
om set one >"$scratch/out" 2>&1 || { fail "set on an installed look failed"; cat "$scratch/out"; }
[[ $(active) == one ]] || fail "set: theme is $(active), not one"
[[ $(extras_on one) == "alpha beta " ]] || fail "set: extras on are '$(extras_on one)', not the defaults alpha beta"
[[ $(st .previousTheme) == '"tokyo-night"' && $(st .current) == '"one"' && $(st '.managed.one') == '["alpha","beta"]' ]] || fail "set: state is $(cat "$state")"
[[ $(calls | tail -1) == "theme one" ]] || fail "set: the theme was not the last step"
: >"$home/calls"   # installed by hand, so the first set installed it again: only then is its version known
om set one --yes >/dev/null 2>&1 || fail "set again failed"
! grep -q 'one install' "$home/calls" || fail "set twice: reinstalled an up-to-date look"
[[ $(st .managed.one) == '["alpha","beta"]' ]] || fail "set twice: managed list changed: $(st .managed.one)"

# ---- the earlier theme is recorded on the first switch only; the old look's extras go off, the new one's on
run "$scratch/repos/two/install.sh" --files-only
om set two >/dev/null 2>&1 || fail "set two failed"
[[ $(st .previousTheme) == '"tokyo-night"' ]] || fail "second switch recorded a look's theme as the original: $(st .previousTheme)"
[[ $(extras_on one) == "" && $(extras_on two) == "alpha beta " ]] || fail "switch: extras are one='$(extras_on one)' two='$(extras_on two)'"
[[ $(st '.managed | keys') == '["two"]' ]] || fail "switch: managed is $(st .managed)"
om set one --mode light >/dev/null 2>&1 || fail "set one --mode light failed"
[[ $(active) == one-light ]] || fail "--mode light: theme is $(active)"
[[ $(st .previousTheme) == '"tokyo-night"' ]] || fail "third switch changed the recorded theme"

# ---- stock: the earlier theme back, every extra off, no theme file deleted
om set stock >"$scratch/out" 2>&1 || { fail "set stock failed"; cat "$scratch/out"; }
[[ $(active) == tokyo-night ]] || fail "stock: theme is $(active)"
[[ $(extras_on one) == "" && $(extras_on two) == "" ]] || fail "stock: extras left on: one='$(extras_on one)' two='$(extras_on two)'"
[[ -f $themes/one/.one && -f $themes/one-light/.one && -f $themes/two/.two && -f $themes/two-light/.two ]] || fail "stock: deleted theme files"
[[ ! -e $state ]] || fail "stock: left the state"
om set stock >"$scratch/out" 2>&1 || fail "stock twice failed"
grep -q 'nothing to restore' "$scratch/out" || fail "stock twice: no message"
# a new switch after stock records the (restored) theme again
echo nord >"$home/.local/state/omarchy/current/theme.name"
om set one >/dev/null 2>&1
[[ $(st .previousTheme) == '"nord"' ]] || fail "after stock the next switch did not record the theme"
om set stock >/dev/null 2>&1

# ---- a look that is not installed: asked first; n changes nothing, y installs, --yes does not ask
new_home missing
ompty n set one >"$scratch/out" 2>&1; rc=$?
((rc == 1)) || fail "answer n: exit $rc, not 1"
grep -q "one is not installed (source: file://$scratch/repos/one @ ${commit_one:0:12}). Install it, with alpha beta? \[y/N\]" "$scratch/out" ||
  { fail "answer n: the prompt is not the expected one"; cat "$scratch/out"; }
[[ -z $(ls "$themes") && ! -e $state && ! -e $home/calls ]] || fail "answer n: changed something"
[[ ! -e $home/.local/share/omalook/looks/one ]] || fail "answer n: fetched the source"
[[ $(active) == tokyo-night ]] || fail "answer n: switched theme"
ompty y set one >"$scratch/out" 2>&1 || { fail "answer y failed"; cat "$scratch/out"; }
[[ -f $themes/one/.one && -f $themes/one-light/.one ]] || fail "answer y: not installed"
[[ $(active) == one && $(extras_on one) == "alpha beta " ]] || fail "answer y: theme $(active), extras '$(extras_on one)'"
[[ $(git -C "$home/.local/share/omalook/looks/one" rev-parse HEAD) == "$commit_one" ]] || fail "answer y: the clone is not at the pinned commit"
new_home yes
om set one --yes >/dev/null 2>&1 || fail "--yes failed"
[[ -f $themes/one/.one && $(active) == one ]] || fail "--yes: not installed or not switched"
new_home yesextras
om set one --yes --extras gamma >/dev/null 2>&1 || fail "--extras gamma failed"
[[ $(extras_on one) == "gamma " ]] || fail "--extras gamma: on are '$(extras_on one)'"
new_home yesnone
om set one --yes --extras none >/dev/null 2>&1 || fail "--extras none failed"
[[ $(extras_on one) == "" && $(st .managed) == '{}' ]] || fail "--extras none: on are '$(extras_on one)'"
new_home yesall
om set one --yes --extras all >/dev/null 2>&1 || fail "--extras all failed"
[[ $(extras_on one) == "alpha beta gamma " ]] || fail "--extras all: on are '$(extras_on one)'"
om set one --extras delta >"$scratch/out" 2>&1 && fail "accepted an extra the look does not have"
grep -q 'has no extra delta' "$scratch/out" || fail "unknown extra: no message"

# ---- no terminal and no --yes: nothing changes, and the exact command is printed
new_home notty
om set one </dev/null >"$scratch/out" 2>&1; rc=$?
((rc == 2)) || fail "no tty: exit $rc, not 2"
grep -qx '  omalook set one --yes' "$scratch/out" || fail "no tty: the command to run is not printed"
[[ -z $(ls "$themes") && ! -e $state && ! -e $home/calls && ! -e $home/.local/share/omalook ]] || fail "no tty: changed something"
om set one --mode light --extras alpha </dev/null >"$scratch/out" 2>&1
grep -qx '  omalook set one --yes --mode light --extras alpha' "$scratch/out" || fail "no tty: the printed command lost the options"

# ---- a foreign folder of a theme's name: refuse, even with --yes, touch nothing
new_home foreign
mkdir -p "$themes/one-light" && echo mine >"$themes/one-light/colors.toml"
om set one --yes >"$scratch/out" 2>&1 && fail "foreign: set succeeded"
grep -q "not a one theme" "$scratch/out" || fail "foreign: no message"
[[ $(cat "$themes/one-light/colors.toml") == mine && ! -e $themes/one && ! -e $state && ! -e $home/calls ]] || fail "foreign: changed something"

# ---- offline or a bad source: nothing changes
new_home offline
mkdir -p "$scratch/offline-builtin"
jq '.source.git = "file:///nonexistent/repo"' "$scratch/builtin/one.json" >"$scratch/offline-builtin/one.json"
builtin=$scratch/offline-builtin om set one --yes >"$scratch/out" 2>&1 && fail "offline: set succeeded"
grep -q 'could not fetch' "$scratch/out" || fail "offline: no message"
grep -q 'gh auth' "$scratch/out" || fail "offline: no gh hint for a private repo"
[[ -z $(ls "$themes") && ! -e $state && ! -e $home/calls && -z $(find "$home/.local/share" -mindepth 2 2>/dev/null) ]] || fail "offline: changed something: $(find "$home/.local/share" "$themes" 2>/dev/null | tr '\n' ' ')"
jq '.source.commit = "0000000000000000000000000000000000000000"' "$scratch/builtin/one.json" >"$scratch/offline-builtin/one.json"
builtin=$scratch/offline-builtin om set one --yes >"$scratch/out" 2>&1 && fail "wrong commit: set succeeded"
[[ -z $(ls "$themes") && ! -e $state && ! -e $home/calls && -z $(find "$home/.local/share" -mindepth 2 2>/dev/null) ]] || fail "wrong commit: changed something"
jq '.title = "changed"' "$scratch/builtin/one.json" >"$scratch/offline-builtin/one.json"
builtin=$scratch/offline-builtin om set one --yes >"$scratch/out" 2>&1 && fail "manifest drift: set succeeded"
grep -q 'differs from the registered one' "$scratch/out" || fail "manifest drift: no message"
[[ -z $(ls "$themes") && ! -e $state ]] || fail "manifest drift: changed something"

# ---- the owner's own extras are not omalook's to turn off; a failing or stuck extra is reported, the rest goes on
new_home own
run "$scratch/repos/one/install.sh" --files-only
mkdir -p "$home/fake/one" && touch "$home/fake/one/alpha"
om set one >"$scratch/out" 2>&1 || fail "set with an extra already on failed"
[[ $(st .managed.one) == '["beta"]' ]] || fail "owner's extra: managed is $(st .managed.one)"
om set stock >/dev/null 2>&1
[[ $(extras_on one) == "alpha " ]] || fail "stock: turned off the owner's own extra: '$(extras_on one)'"
new_home flaky
run "$scratch/repos/one/install.sh" --files-only
om set one --extras all >/dev/null 2>&1 && true
run FAKE_FAIL=beta FAKE_STUCK=gamma "$root/omalook" set two --yes >"$scratch/out" 2>&1 || fail "a failing extra stopped the switch"
[[ $(active) == two && $(extras_on two) == "alpha " && $(st .managed.two) == '["alpha"]' ]] || fail "failing extra: theme $(active), on '$(extras_on two)', managed $(st .managed.two)"
grep -q 'extra beta did not turn on' "$scratch/out" || fail "failing extra: no message"

# ---- stock when the theme cannot be set: extras are off, the state stays so that it can be retried
new_home stockfail
om set one --yes >/dev/null 2>&1
run FAIL_THEME=1 "$root/omalook" set stock >/dev/null 2>&1 && fail "stock succeeded although the theme switch failed"
[[ $(extras_on one) == "" && -f $state ]] || fail "stock failure: extras '$(extras_on one)', state kept: $([[ -f $state ]] && echo yes || echo no)"
om set stock >/dev/null 2>&1 || fail "stock retry failed"
[[ $(active) == tokyo-night && ! -e $state ]] || fail "stock retry: theme $(active)"

# ---- unknown look, list, status
new_home info
om set nope >"$scratch/out" 2>&1 && fail "unknown look: succeeded"
grep -q 'Known looks: one plain two, stock' "$scratch/out" || fail "unknown look: does not list the known looks: $(cat "$scratch/out")"
om list >"$scratch/out" 2>&1
grep -qE '^one +missing' "$scratch/out" || fail "list: one is not shown as missing"
status_pin fresh
status_json
jq -e '.look == "stock" and .switched == false and .previousTheme == null and .activeTheme == "tokyo-night" and ([.looks[].installState] | all(. == "missing" or . == "installed"))' "$scratch/status.json" >/dev/null || fail "status --json: a fresh desktop: $(cat "$scratch/status.json")"
om set one --yes >/dev/null 2>&1
om status >"$scratch/out" 2>&1
for want in 'look: one' 'alpha on' 'gamma off'; do grep -q "$want" "$scratch/out" || fail "status: no '$want'"; done
status_pin info
status_json
jq -e '.look == "one" and .switched == true and .previousTheme == "tokyo-night" and .activeTheme == "one" and .activeThemeInfo == {dressed: false, look: null, source: null, sourceInstalled: null}' "$scratch/status.json" >/dev/null || fail "status --json: top level: $(cat "$scratch/status.json")"
jq -e '[.looks[].name] == ["one", "plain", "two"] and (.looks[] | select(.name == "one") | .title == "Fake look one" and .installState == "installed")' "$scratch/status.json" >/dev/null || fail "status --json: looks: $(jq -c .looks "$scratch/status.json")"
jq -e '.looks[] | select(.name == "one") | .extras == [{name: "alpha", state: "on", ours: true, managed: true, description: "the first extra", default: true, label: "Alpha thing", summary: "Does the first thing."}, {name: "beta", state: "on", ours: true, managed: true, description: "the second extra", default: true, label: "beta", summary: "the second extra"}, {name: "gamma", state: "off", ours: false, managed: false, description: "off unless asked for", default: false, label: "gamma", summary: "off unless asked for"}]' "$scratch/status.json" >/dev/null || fail "status --json: one's extras: $(jq -c '.looks[] | select(.name == "one") | .extras' "$scratch/status.json")"
jq -e '.looks[] | select(.name == "two") | .installState == "missing" and ([.extras[] | .state] == ["off", "off", "off"]) and ([.extras[].ours] == [false, false, false])' "$scratch/status.json" >/dev/null || fail "status --json: an uninstalled look: $(jq -c '.looks[] | select(.name == "two")' "$scratch/status.json")"
om status --bogus >/dev/null 2>&1 && fail "status: an unknown flag was accepted"
om status --json --bogus >/dev/null 2>&1 && fail "status: --json with an unknown flag was accepted"
om status extra >/dev/null 2>&1 && fail "status: a stray argument was accepted"
om list | grep -qE '^one +installed' || fail "list: one is not shown as installed"

# ---- add: a folder (development), a git URL, and a bad manifest
new_home add
mkdir -p "$scratch/builtin-empty"
dev=$scratch/repos/dev
mkdir -p "$dev"
for f in omalook.json install.sh uninstall.sh extras; do sed -e "s/@NAME@/dev/g" -e "s#@URL@#file://$dev#g" "$root/tests/fixtures/look/$f" >"$dev/$f"; done
chmod +x "$dev"/install.sh "$dev"/uninstall.sh "$dev"/extras
builtin=$scratch/builtin-empty om add "$dev" >/dev/null 2>&1 || fail "add a folder failed"
builtin=$scratch/builtin-empty om set dev --yes >/dev/null 2>&1 || fail "set on a look added from a folder failed"
[[ $(active) == dev && -f $themes/dev/.dev ]] || fail "folder look: not installed and switched"
sed -i 's/"extras": {/"extras": { "x": 1,/' "$dev/omalook.json"
builtin=$scratch/builtin-empty om list >/dev/null 2>&1 || fail "list with a changed manifest failed"
git -C "$scratch/repos/two" tag v1
new_home addgit
builtin=$scratch/builtin-empty om add "file://$scratch/repos/two" >"$scratch/out" 2>&1 || { fail "add a git URL failed"; cat "$scratch/out"; }
[[ $(jq -r .source.commit "$home/.local/share/omalook/registry/two.json") == "$(git -C "$scratch/repos/two" rev-parse HEAD)" ]] || fail "add: commit not pinned"
builtin=$scratch/builtin-empty om set two --yes >/dev/null 2>&1 || fail "set on a look added from a URL failed"
[[ $(active) == two ]] || fail "URL look: not switched"
builtin=$scratch/builtin-empty om add "file:///nonexistent/none" >/dev/null 2>&1 && fail "add of a missing repo succeeded"
bad=$scratch/repos/bad
mkdir -p "$bad" && jq '.themes.dark = "../evil" | .name = "stock"' "$scratch/repos/two/omalook.json" >"$bad/omalook.json"
om validate "$bad" >"$scratch/out" 2>&1 && fail "validate accepted a bad manifest"
grep -q 'themes must be' "$scratch/out" || fail "validate: the theme name problem is not listed"
grep -q 'reserved' "$scratch/out" || fail "validate: the reserved name is not reported"
om validate "$scratch/repos/two" >/dev/null 2>&1 || fail "validate rejected a good manifest"

# ---- remove: asks, goes through stock when it is the current look, then runs the look's uninstaller
new_home remove
om set one --yes >/dev/null 2>&1
ompty n remove one >/dev/null 2>&1 && fail "remove: went ahead on n"
[[ -f $themes/one/.one && $(extras_on one) == "alpha beta " ]] || fail "remove, answer n: changed something"
om remove one </dev/null >/dev/null 2>&1; rc=$?
((rc == 2)) || fail "remove with no tty: exit $rc, not 2"
om remove one --yes >"$scratch/out" 2>&1 || { fail "remove --yes failed"; cat "$scratch/out"; }
[[ ! -e $themes/one && ! -e $themes/one-light && $(active) == tokyo-night && ! -e $state ]] || fail "remove: theme $(active), files left"
[[ -e $home/.local/share/omalook/looks/one ]] || fail "remove: deleted the source"

# ---- the owner's situation: a look's theme is active from before omalook, and its extras were turned on by the look's own
# installer. The earlier theme is found through the looks' own records (one -> two -> nord); every extra the looks hold a
# record of goes back off at stock; an extra with no record is left alone.
cat >"$scratch/bin/omarchy-theme-default" <<'STUB'
#!/bin/bash
echo "Tokyo Night"
STUB
chmod +x "$scratch/bin/omarchy-theme-default"
new_home chain one
run "$scratch/repos/one/install.sh" --files-only
run "$scratch/repos/two/install.sh" --files-only
mkdir -p "$home/fake/one" "$home/fake/two"
echo two >"$home/fake/one-previous-theme"
echo nord >"$home/fake/two-previous-theme"
echo ours >"$home/fake/one/alpha" && echo ours >"$home/fake/one/beta" && echo ours >"$home/fake/two/gamma"
touch "$home/fake/two/alpha"                                  # two's alpha is somebody's own: no record
om set one >"$scratch/out" 2>&1 || { fail "chain: set failed"; cat "$scratch/out"; }
[[ $(st .previousTheme) == '"nord"' ]] || fail "chain: recorded $(st .previousTheme), not nord"
grep -q 'your earlier theme: nord' "$scratch/out" || fail "chain: the earlier theme is not announced"
[[ $(extras_on two) == "alpha " ]] || fail "chain: two's extras on are '$(extras_on two)' (gamma, the look's, should be off; alpha, the owner's, on)"
[[ $(extras_on one) == "alpha beta " ]] || fail "chain: one's extras on are '$(extras_on one)'"
om set two --extras gamma >/dev/null 2>&1 || fail "chain: set two failed"
om set one >/dev/null 2>&1
om set stock >"$scratch/out" 2>&1 || fail "chain: stock failed"
[[ $(active) == nord ]] || fail "chain: stock went to $(active), not nord"
grep -q 'switching back to nord (' "$scratch/out" || fail "chain: stock does not say why: $(cat "$scratch/out")"
[[ $(extras_on one) == "" && $(extras_on two) == "alpha " ]] || fail "chain: after stock one='$(extras_on one)' two='$(extras_on two)'"
[[ -f $themes/one/.one && -f $themes/two/.two && ! -e $state ]] || fail "chain: theme files or state wrong after stock"
om set stock >"$scratch/out" 2>&1 || fail "chain: second stock failed"
grep -q 'nothing to restore' "$scratch/out" || fail "chain: a second stock is not harmless: $(cat "$scratch/out")"
[[ $(active) == nord ]] || fail "chain: a second stock changed the theme to $(active)"

# a state-less stock on a look's theme (the first omalook run that forgot it) finds the same way back
new_home nostate one
run "$scratch/repos/one/install.sh" --files-only
mkdir -p "$home/fake/one" && echo nord >"$home/fake/one-previous-theme" && echo ours >"$home/fake/one/alpha"
om set stock >"$scratch/out" 2>&1 || { fail "stock with no state failed"; cat "$scratch/out"; }
[[ $(active) == nord && $(extras_on one) == "" && ! -e $state ]] || fail "stock with no state: theme $(active), extras '$(extras_on one)'"

# a loop, or a look with no record, ends in Omarchy's default theme, and says so
new_home loop one
run "$scratch/repos/one/install.sh" --files-only
run "$scratch/repos/two/install.sh" --files-only
mkdir -p "$home/fake" && echo two >"$home/fake/one-previous-theme" && echo one >"$home/fake/two-previous-theme"
om set two >"$scratch/out" 2>&1 || fail "loop: set failed"
[[ $(st .previousTheme) == '"tokyo-night"' ]] || fail "loop: recorded $(st .previousTheme), not the default tokyo-night"
grep -q "Omarchy's default theme" "$scratch/out" || fail "loop: the fallback is not announced: $(cat "$scratch/out")"
om set stock >"$scratch/out" 2>&1
[[ $(active) == tokyo-night ]] || fail "loop: stock went to $(active)"
grep -q "switching back to tokyo-night (" "$scratch/out" || fail "loop: stock: $(cat "$scratch/out")"
new_home norecord one
run "$scratch/repos/one/install.sh" --files-only
om set one >/dev/null 2>&1
[[ $(st .previousTheme) == '"tokyo-night"' ]] || fail "no record: recorded $(st .previousTheme)"
om set stock >/dev/null 2>&1

# a fresh machine: the active theme is the one to come back to
new_home fresh nord
om set one --yes >/dev/null 2>&1
[[ $(st .previousTheme) == '"nord"' ]] || fail "fresh: recorded $(st .previousTheme)"
om set stock >/dev/null 2>&1
[[ $(active) == nord ]] || fail "fresh: stock went to $(active)"

# an older look (extras say only "on"): every extra that is on is the owner's, as before
new_home legacy
run "$scratch/repos/one/install.sh" --files-only
mkdir -p "$home/fake/one" && touch "$home/fake/one/beta"
om set one >/dev/null 2>&1
om set stock >/dev/null 2>&1
[[ $(extras_on one) == "beta " ]] || fail "legacy: stock turned off an extra with no record: '$(extras_on one)'"

# ---- dressed themes: a user theme folder with the look's marker and a .dressed {look, source}. It belongs to the look named
# in .dressed (generic: any look, the marker comes from the manifest); `stock` goes back to its source theme.
dress() { # dress NAME LOOK SOURCE [MARKER]: a dressed theme folder in $themes (MARKER: the look's marker file, default none)
  mkdir -p "$themes/$1"
  jq -n --arg l "$2" --arg s "$3" '{look: $l, source: $s, mode: "dark"}' >"$themes/$1/.dressed"
  [[ -z ${4:-} ]] || touch "$themes/$1/$4"
}
new_home dressed frost
run "$scratch/repos/one/install.sh" --files-only
run "$scratch/repos/two/install.sh" --files-only
mkdir -p "$themes/frost" "$themes/harbor"
dress one-frost one frost .one
dress two-harbor two harbor .two
dress stray-frost one frost                   # .dressed of look one but no marker: not claimed
dress other-frost two frost .one              # marker of one, .dressed of two (marker is not two's): not claimed
mkdir -p "$themes/own-theme" && echo '{"look":"one","source":"frost"}' >"$themes/own-theme/.dressed"   # a foreign folder
dress gone-frost one nowhere .one             # source theme is gone
mkdir -p "$themes/one-bad" && touch "$themes/one-bad/.one" && echo '{ not json' >"$themes/one-bad/.dressed"
# recognised (seen through status: the look is the one `current_look` falls back to when no switch was recorded)
echo one-frost >"$home/.local/state/omarchy/current/theme.name"
om status >"$scratch/out" 2>&1
grep -q 'active theme: one-frost (dressed theme of the one look, made from frost)' "$scratch/out" || { fail "dressed: status does not name the dressed theme and its source"; cat "$scratch/out"; }
status_pin dressed
status_json
jq -e '.look == "one" and .switched == false and .activeTheme == "one-frost" and .activeThemeInfo == {dressed: true, look: "one", source: "frost", sourceInstalled: true}' "$scratch/status.json" >/dev/null || fail "status --json: a dressed active theme: $(cat "$scratch/status.json")"
echo gone-frost >"$home/.local/state/omarchy/current/theme.name"
om status 2>&1 | grep -q 'dressed theme of the one look, made from nowhere - not installed' || fail "dressed: status does not say the source is gone"
status_pin dressed-gone
status_json
jq -e '.activeThemeInfo == {dressed: true, look: "one", source: "nowhere", sourceInstalled: false}' "$scratch/status.json" >/dev/null || fail "status --json: a dressed theme with no source: $(jq -c .activeThemeInfo "$scratch/status.json")"
for t in stray-frost other-frost own-theme; do
  echo "$t" >"$home/.local/state/omarchy/current/theme.name"
  om status 2>&1 | grep -q 'dressed theme' && fail "dressed: $t was claimed by a look"
done
echo one-bad >"$home/.local/state/omarchy/current/theme.name"
om status 2>&1 | grep -q 'active theme: one-bad$' || fail "dressed: a corrupt .dressed is not ignored"
status_pin dressed-bad
status_json
jq -e '.activeTheme == "one-bad" and .activeThemeInfo.dressed == false' "$scratch/status.json" >/dev/null || fail "status --json: a corrupt .dressed: $(jq -c .activeThemeInfo "$scratch/status.json")"
# a theme name with spaces, quotes and a backslash arrives exact
odd='Tokyo Night "x" \ y'
dress "$odd" one "frost bite" .one
echo "$odd" >"$home/.local/state/omarchy/current/theme.name"
status_json
jq -e --arg t "$odd" '.activeTheme == $t and .activeThemeInfo == {dressed: true, look: "one", source: "frost bite", sourceInstalled: false}' "$scratch/status.json" >/dev/null || fail "status --json: an odd theme name: $(cat "$scratch/status.json")"
rm -rf "${themes:?}/$odd"

# set stock from a dressed theme with no state (omalook never ran): back to the source, not a look's record or the default
echo one-frost >"$home/.local/state/omarchy/current/theme.name"
mkdir -p "$home/fake" && echo nord >"$home/fake/one-previous-theme"
om set stock >"$scratch/out" 2>&1 || { fail "dressed: stock with no state failed"; cat "$scratch/out"; }
[[ $(active) == frost ]] || fail "dressed: stock with no state went to $(active), not frost"
grep -q 'switching back to frost' "$scratch/out" || fail "dressed: stock does not name the source: $(cat "$scratch/out")"
[[ -d $themes/one-frost ]] || fail "dressed: stock deleted the dressed theme"

# first switch from a dressed theme records its source as the earlier theme (and the look's record is not consulted)
echo one-frost >"$home/.local/state/omarchy/current/theme.name"
om set two >"$scratch/out" 2>&1 || { fail "dressed: set two failed"; cat "$scratch/out"; }
[[ $(st .previousTheme) == '"frost"' ]] || fail "dressed: first switch recorded $(st .previousTheme), not frost"
grep -q 'your earlier theme: frost' "$scratch/out" || fail "dressed: the earlier theme is not announced: $(cat "$scratch/out")"
# leaving the look for a dressed theme of another look still works, and stock goes to that dressed theme's source
echo two-harbor >"$home/.local/state/omarchy/current/theme.name"
om set stock >"$scratch/out" 2>&1 || fail "dressed: stock from a dressed theme with a state failed"
[[ $(active) == harbor ]] || fail "dressed: stock from two-harbor went to $(active), not harbor"
[[ ! -e $state ]] || fail "dressed: stock left the state"

# set <other look> from a dressed theme: no break, the other look's own theme
echo one-frost >"$home/.local/state/omarchy/current/theme.name"
om set two --yes >"$scratch/out" 2>&1 || { fail "dressed: set other look from a dressed theme failed"; cat "$scratch/out"; }
[[ $(active) == two && $(st .current) == '"two"' && $(st .previousTheme) == '"frost"' ]] || fail "dressed: set two: theme $(active), state $(cat "$state")"
om set stock >/dev/null 2>&1
[[ $(active) == frost ]] || fail "dressed: stock after set two went to $(active)"

# a dressed theme whose source is gone: as before (the look's own record, else the default)
new_home dressedgone gone-frost
run "$scratch/repos/one/install.sh" --files-only
mkdir -p "$themes/frost" "$home/fake"
dress gone-frost one nowhere .one
echo nord >"$home/fake/one-previous-theme"
om set stock >"$scratch/out" 2>&1 || { fail "dressed gone: stock failed"; cat "$scratch/out"; }
[[ $(active) == nord ]] || fail "dressed gone: stock went to $(active), not the look's record nord"
new_home dressedgone2 gone-frost
run "$scratch/repos/one/install.sh" --files-only
dress gone-frost one nowhere .one
om set two --yes >/dev/null 2>&1
[[ $(st .previousTheme) == '"tokyo-night"' ]] || fail "dressed gone: first switch recorded $(st .previousTheme), not the default"
# a state that recorded another earlier theme: the dressed source still wins at stock; with the source gone, the record
new_home dressedrec frost
run "$scratch/repos/one/install.sh" --files-only
mkdir -p "$themes/frost" "$themes/harbor"
dress one-harbor one harbor .one
om set one --yes >/dev/null 2>&1
echo one-harbor >"$home/.local/state/omarchy/current/theme.name"
om set stock >/dev/null 2>&1
[[ $(active) == harbor ]] || fail "dressed: stock from one-harbor went to $(active), not its source harbor"
new_home dressedrec2 frost
run "$scratch/repos/one/install.sh" --files-only
mkdir -p "$themes/frost"
dress one-harbor one harbor .one
om set one --yes >/dev/null 2>&1
echo one-harbor >"$home/.local/state/omarchy/current/theme.name"
om set stock >/dev/null 2>&1
[[ $(active) == frost ]] || fail "dressed: stock from one-harbor (source gone) went to $(active), not the recorded frost"

# ---- your tweaks, per look: one is the Windows look (its extra alpha sets StartBar keys), two the macOS look (sets none), and
# stock. A tweak made in a look comes back in that look and in no other; pins and the like are global.
sb=io.github.bmaltais.startbar
sbget() { jq -c --arg id "$sb" --arg k "$1" '.plugins[] | select(.id == $id) | if has($k) then .[$k] else "unset" end' "$home/.config/omarchy/shell.json"; }
sbset() { jq --arg id "$sb" --arg k "$1" --argjson v "$2" '(.plugins[] | select(.id == $id))[$k] = $v' "$home/.config/omarchy/shell.json" >"$home/shell.new" && mv "$home/shell.new" "$home/.config/omarchy/shell.json"; }
sbdel() { jq --arg id "$sb" --arg k "$1" '(.plugins[] | select(.id == $id)) |= del(.[$k])' "$home/.config/omarchy/shell.json" >"$home/shell.new" && mv "$home/shell.new" "$home/.config/omarchy/shell.json"; }
sbis() { [[ $(sbget alignment)/$(sbget opacity) == "$1/$2" ]]; } # sbis '"left"' 1
mem_home() { # mem_home NAME [THEME]: both looks installed, StartBar with its own settings, one's alpha sets alignment, opacity, showTray
  new_home "$1" ${2:+"$2"}
  run "$scratch/repos/one/install.sh" --files-only
  run "$scratch/repos/two/install.sh" --files-only
  echo '{"plugins":[{"id":"io.github.bmaltais.other","alignment":"x"},{"id":"io.github.bmaltais.startbar","alignment":"left","opacity":1,"pins":["edge"]}]}' >"$home/.config/omarchy/shell.json"
  mkdir -p "$home/fake"
  echo '{"alpha":{"alignment":"center","opacity":0.85,"showTray":true}}' >"$home/fake/one-keys.json"
}
memfile() { echo "$home/.local/state/omalook/looks/$1.json"; }

# the plain preset on the first visit; windows -> stock -> windows keeps the tweak, the pins stay global
mem_home m1
om set one >"$scratch/out" 2>&1 || fail "memory: set one failed"
sbis '"center"' 0.85 && [[ $(sbget showTray) == true ]] || fail "memory: first visit is not the plain preset: $(sbget alignment) $(sbget opacity)"
grep -q 'tweaks are back' "$scratch/out" && fail "memory: first visit said tweaks are back"
sbset alignment '"right"'; sbset opacity 0.6; sbset pins '["x"]'
om set stock >"$scratch/out" 2>&1 || fail "memory: set stock failed"
sbis '"left"' 1 && [[ $(sbget showTray) == '"unset"' && $(sbget pins) == '["x"]' ]] || fail "memory: stock does not have its own StartBar: $(sbget alignment) $(sbget opacity) $(sbget showTray)"
[[ $(jq -c 'keys' "$(memfile one)") == '["alignment","opacity","showTray"]' ]] || fail "memory: the snapshot has other keys than the look's: $(cat "$(memfile one)")"
[[ $(jq -c '.alignment' "$(memfile one)") == '{"present":true,"value":"right"}' ]] || fail "memory: wrong snapshot: $(cat "$(memfile one)")"
om set one >"$scratch/out" 2>&1 || fail "memory: set one (2) failed"
sbis '"right"' 0.6 && [[ $(sbget showTray) == true && $(sbget pins) == '["x"]' ]] || fail "memory: windows lost its tweak: $(sbget alignment) $(sbget opacity)"
grep -q 'one: your tweaks are back: alignment=right, opacity=0.6' "$scratch/out" || fail "memory: no line says what is back: $(cat "$scratch/out")"
[[ -z $(find "$home/.local/state/omalook" "$home/.config/omarchy" -name '.snap.*' -o -name 'shell.json.*') ]] || fail "memory: left a temporary file"
[[ $(st '.snapped') == '""' ]] || fail "memory: the in-flight mark stayed: $(cat "$state")"
# set to the same look: the tweak stays, the snapshot is the same
cp "$(memfile one)" "$scratch/snap"
om set one >/dev/null 2>&1 || fail "memory: set one again failed"
sbis '"right"' 0.6 || fail "memory: set to the same look lost the tweak"
om set one >/dev/null 2>&1
[[ $(jq -cS . "$(memfile one)") == "$(jq -cS . "$scratch/snap")" || $(jq -c '.alignment' "$(memfile one)") == '{"present":true,"value":"right"}' ]] || fail "memory: the same look changed the snapshot"
# a key deleted in the look is a tweak too
sbdel opacity
om set stock >/dev/null 2>&1; om set one >/dev/null 2>&1
[[ $(sbget opacity) == '"unset"' && $(sbget alignment) == '"right"' ]] || fail "memory: a deleted key came back: $(sbget opacity)"
om memory >"$scratch/out" 2>&1
for want in '^omalook: one: .*alignment=right' 'opacity=unset' '^omalook: stock: '; do grep -q "$want" "$scratch/out" || fail "memory: omalook memory does not list '$want': $(cat "$scratch/out")"; done
om memory one 2>&1 | grep -q 'alignment=right' || fail "memory: omalook memory one"
om memory nope >/dev/null 2>&1 && fail "memory: an unknown look was accepted"

# windows, macOS and stock each keep their own, through a rotation; pins are global
mem_home m2
om set one >/dev/null 2>&1
sbset alignment '"w-right"'
om set two --yes >"$scratch/out" 2>&1 || fail "rotation: set two failed"
sbis '"left"' 1 || fail "rotation: macOS first visit is not the plain StartBar: $(sbget alignment)/$(sbget opacity)"
grep -q 'tweaks are back' "$scratch/out" && fail "rotation: macOS first visit said tweaks are back"
sbset alignment '"m-middle"'; sbset opacity 0.3; sbset pins '["from-macos"]'
om set stock >/dev/null 2>&1 || fail "rotation: stock failed"
sbis '"left"' 1 || fail "rotation: stock got macOS's tweak: $(sbget alignment)/$(sbget opacity)"
sbset alignment '"s-top"'
om set one >/dev/null 2>&1 || fail "rotation: set one (2) failed"
[[ $(sbget alignment) == '"w-right"' && $(sbget opacity) == 0.85 ]] || fail "rotation: windows is not its own: $(sbget alignment)/$(sbget opacity)"
om set two >/dev/null 2>&1
[[ $(sbget alignment) == '"m-middle"' && $(sbget opacity) == 0.3 ]] || fail "rotation: macOS is not its own: $(sbget alignment)/$(sbget opacity)"
om set stock >/dev/null 2>&1
[[ $(sbget alignment) == '"s-top"' && $(sbget opacity) == 1 ]] || fail "rotation: stock is not its own: $(sbget alignment)/$(sbget opacity)"
om set one >/dev/null 2>&1; om set two >/dev/null 2>&1; om set one >/dev/null 2>&1
[[ $(sbget alignment) == '"w-right"' && $(sbget pins) == '["from-macos"]' ]] || fail "rotation: second turn: $(sbget alignment), pins $(sbget pins)"
[[ $(jq -c 'has("pins")' "$(memfile one)" "$(memfile two)" "$(memfile stock)" | sort -u) == false ]] || fail "rotation: pins went into a snapshot"
[[ $(jq -r '.other' <<<"$(jq -c '.plugins[0]' "$home/.config/omarchy/shell.json" | jq -c '{other: .alignment}')") == x ]] || fail "rotation: touched another plugin's entry"
# stock: a tweak made in stock before any look was ever used is stock's from the first switch
mem_home m3
sbset alignment '"stock-own"'
om set one >/dev/null 2>&1
[[ $(sbget alignment) == '"center"' ]] || fail "stock first: the preset was not applied"
om set stock >/dev/null 2>&1
[[ $(sbget alignment) == '"stock-own"' ]] || fail "stock first: stock lost its own tweak: $(sbget alignment)"

# the desktop is in the Windows look from before omalook: a tweak made in macOS never shows up in stock's first visit (its baseline
# is what the first look found, once Windows has put it back)
mem_home m3b one
run bash -c "cd '$scratch/repos/one' && ./extras on alpha"
sbset alignment '"w"'
om set two >/dev/null 2>&1 || fail "baseline: set two failed"
sbis '"left"' 1 || fail "baseline: macOS first visit is not the original StartBar: $(sbget alignment)/$(sbget opacity)"
sbset alignment '"m"'
om set one >/dev/null 2>&1
[[ $(sbget alignment) == '"w"' ]] || fail "baseline: windows did not get its own tweak back: $(sbget alignment)"
om set stock >/dev/null 2>&1
sbis '"left"' 1 || fail "baseline: stock's first visit carries macOS's tweak: $(sbget alignment)/$(sbget opacity)"
om memory 2>&1 | grep -q '_baseline' && fail "baseline: shown by omalook memory"
om memory _baseline >/dev/null 2>&1 && fail "baseline: accepted as a look name"
om set two >/dev/null 2>&1
[[ $(sbget alignment) == '"m"' ]] || fail "baseline: macOS lost its tweak: $(sbget alignment)"

# a failed stock keeps the snapshot of the look it was leaving; the retry does not replace it with the put-back values
mem_home m4
om set one >/dev/null 2>&1
sbset alignment '"kept"'
run FAIL_THEME=1 "$root/omalook" set stock >/dev/null 2>&1 && fail "memory: stock succeeded although the theme failed"
om set stock >/dev/null 2>&1 || fail "memory: stock retry failed"
om set one >/dev/null 2>&1
[[ $(sbget alignment) == '"kept"' ]] || fail "memory: the snapshot was lost by the failed stock: $(sbget alignment)"

# forget: one look, then everything; a look with extras that set no keys leaves its snapshot alone
mem_home m5
om set one >/dev/null 2>&1; sbset alignment '"r"'
om set one --extras none >/dev/null 2>&1
sbis '"left"' 1 || fail "gating: with the extra off, the look's keys were written: $(sbget alignment)"
om set stock >/dev/null 2>&1
om set one >/dev/null 2>&1
[[ $(sbget alignment) == '"r"' ]] || fail "gating: a visit with the extra off lost the snapshot: $(sbget alignment)"
om set stock >/dev/null 2>&1
om forget one >"$scratch/out" 2>&1 || fail "forget one failed"
[[ ! -e $(memfile one) && -e $(memfile stock) ]] || fail "forget one: files are $(ls "$home/.local/state/omalook/looks")"
om set one >/dev/null 2>&1
[[ $(sbget alignment) == '"center"' ]] || fail "forget: the forgotten tweak came back"
om set stock >/dev/null 2>&1
om forget one >/dev/null 2>&1
om forget one 2>&1 | grep -q 'nothing was remembered' || fail "forget twice: no message"
om forget >/dev/null 2>&1 && fail "forget with no look was accepted"
om forget nope >/dev/null 2>&1 && fail "forget of an unknown look was accepted"
om forget all >/dev/null 2>&1 || fail "forget all failed"
[[ ! -e $home/.local/state/omalook/looks ]] || fail "forget all left the folder"
om memory 2>&1 | grep -q 'nothing remembered' || fail "memory after forget all: not empty"
# removing a look forgets its tweaks, stock's stay
mem_home m6
om set one >/dev/null 2>&1; sbset alignment '"gone"'
om set stock >/dev/null 2>&1
om remove one --yes >/dev/null 2>&1 || fail "remove failed"
[[ ! -e $(memfile one) && -e $(memfile stock) ]] || fail "remove: files are $(ls "$home/.local/state/omalook/looks")"

# a corrupt, odd or missing snapshot is ignored with a message; a key StartBar does not support is neither set nor overlaid
mem_home m7
om set one >/dev/null 2>&1; om set stock >/dev/null 2>&1
mkdir -p "$(dirname "$(memfile one)")"; echo 'not json {' >"$(memfile one)"
om set one >"$scratch/out" 2>&1 || fail "corrupt: set failed"
grep -q 'cannot be read' "$scratch/out" || fail "corrupt: no message"
sbis '"center"' 0.85 || fail "corrupt: the preset was not applied"
om set stock >/dev/null 2>&1
[[ $(jq -c .alignment "$(memfile one)") == '{"present":true,"value":"center"}' ]] || fail "corrupt: the next leave did not replace it with a good one"
echo '{"alignment":{"present":true,"value":5},"bogus":{"present":true,"value":1},"opacity":{"present":true,"value":0.7},"showTray":"yes"}' >"$(memfile one)"
om set one >/dev/null 2>&1 || fail "odd: set failed"
[[ $(sbget alignment) == '"center"' && $(sbget opacity) == 0.7 && $(sbget bogus) == '"unset"' && $(sbget showTray) == true ]] || fail "odd: wrong-typed, unknown or malformed entries were not ignored: $(sbget alignment) $(sbget opacity) $(sbget bogus) $(sbget showTray)"
om set stock >/dev/null 2>&1
rm -f "$(memfile stock)"; rm -f "$(memfile one)"
echo showTray >"$home/fake/one-unsupported"                    # an older StartBar: the key is not the preset's
om set one >/dev/null 2>&1
[[ $(sbget showTray) == '"unset"' ]] || fail "support: an unsupported key was set"
sbset showTray false
om set stock >/dev/null 2>&1
[[ $(jq -c 'has("showTray")' "$(memfile one)") == false ]] || fail "support: an unsupported key was saved"
rm -f "$home/fake/one-unsupported"                             # StartBar is updated: the new key follows the preset
om set one >/dev/null 2>&1
[[ $(sbget showTray) == true ]] || fail "support: the new key did not follow the preset (an old absence was overlaid)"
om set stock >/dev/null 2>&1
sbdel showTray
echo '{"showTray":{"present":true,"value":false},"alignment":{"present":true,"value":"x"}}' >"$(memfile one)"
echo showTray >"$home/fake/one-unsupported"
om set one >/dev/null 2>&1
[[ $(sbget showTray) == '"unset"' && $(sbget alignment) == '"x"' ]] || fail "support: a remembered value of an unsupported key was written: $(sbget showTray)"
# no StartBar entry, or no shell.json: nothing to do, nothing lost
om set stock >/dev/null 2>&1; rm -f "$home/fake/one-unsupported"
rm -f "$home/.config/omarchy/shell.json"
om set one >"$scratch/out" 2>&1 || fail "no shell.json: set failed"
[[ ! -e $home/.config/omarchy/shell.json ]] || fail "no shell.json: created the file"
om set stock >/dev/null 2>&1
[[ $(jq -c .alignment "$(memfile one)") == '{"present":true,"value":"x"}' ]] || fail "no shell.json: lost the snapshot: $(cat "$(memfile one)")"

# the memory file omadows kept before omalook took it over is the windows snapshot, once, then it is gone
mk_look windows
mkdir -p "$scratch/builtin-win" && mv "$scratch/builtin/windows.json" "$scratch/builtin-win/"
mem_home m8
run "$scratch/repos/windows/install.sh" --files-only
echo '{"alpha":{"alignment":"center","opacity":0.85}}' >"$home/fake/windows-keys.json"
mkdir -p "$home/.local/state/omadows"
echo '{"alignment":{"present":true,"value":"legacy"}}' >"$home/.local/state/omadows/taskbar-memory.json"
builtin=$scratch/builtin-win om set windows --yes >"$scratch/out" 2>&1 || fail "migration: set failed"
[[ ! -e $home/.local/state/omadows/taskbar-memory.json ]] || fail "migration: the old file stayed"
[[ $(sbget alignment) == '"legacy"' && $(sbget opacity) == 0.85 ]] || fail "migration: the old tweak did not come back: $(sbget alignment)/$(sbget opacity)"
grep -q 'took over what omadows remembered' "$scratch/out" || fail "migration: not said"
# an old file next to a snapshot omalook already has is dropped, the snapshot wins
sbset alignment '"new"'
echo '{"alignment":{"present":true,"value":"stale"}}' >"$home/.local/state/omadows/taskbar-memory.json"
builtin=$scratch/builtin-win om set stock >/dev/null 2>&1
builtin=$scratch/builtin-win om set windows >/dev/null 2>&1
[[ ! -e $home/.local/state/omadows/taskbar-memory.json && $(sbget alignment) == '"new"' ]] || fail "migration: a stale file won over the snapshot: $(sbget alignment)"
echo 'junk' >"$home/.local/state/omadows/taskbar-memory.json"
builtin=$scratch/builtin-win om memory >"$scratch/out" 2>&1
[[ ! -e $home/.local/state/omadows/taskbar-memory.json ]] || fail "migration: a junk file stayed"
rm -rf "$scratch/repos/windows"

# ---- dress and accent: the look's own commands, run from its source folder with our argv untouched
new_home dress
run "$scratch/repos/one/install.sh" --files-only
om set one >/dev/null 2>&1 || fail "dress: set one failed"
dcalls() { cat "$home/dresscalls" 2>/dev/null || true; }
om dress sleighride --light --accent '#e81123' >"$scratch/out" 2>&1 || { fail "dress THEME failed"; cat "$scratch/out"; }
[[ $(dcalls) == $'dress:one:4\nsleighride\n--light\n--accent\n\\#e81123' ]] || fail "dress THEME: the look got: $(dcalls)"
grep -q 'one dress ran in one' "$scratch/out" || fail "dress: not run in the look's source folder: $(cat "$scratch/out")"
rm -f "$home/dresscalls"
om dress --install https://example.invalid/t.git --no-switch >/dev/null 2>&1 || fail "dress --install failed"
[[ $(dcalls) == $'dress:one:3\n--install\nhttps://example.invalid/t.git\n--no-switch' ]] || fail "dress --install: the look got: $(dcalls)"
rm -f "$home/dresscalls"
for a in --list --refresh-modules; do om dress "$a" >/dev/null 2>&1 || fail "dress $a failed"; done
om dress --remove sleighride >/dev/null 2>&1 || fail "dress --remove failed"
[[ $(dcalls) == $'dress:one:1\n--list\ndress:one:1\n--refresh-modules\ndress:one:2\n--remove\nsleighride' ]] || fail "dress --list/--refresh-modules/--remove: the look got: $(dcalls)"
rm -f "$home/dresscalls"
rm -f "$home/dresscalls"
om dress --list --json >"$scratch/out" 2>&1 || fail "dress --list --json failed"
[[ $(dcalls) == $'dress:one:2\n--list\n--json' ]] || fail "dress --list --json: the look got: $(dcalls)"
[[ $(<"$scratch/out") == *"one dress ran in one"* ]] || fail "dress --list --json: not run in the look: $(cat "$scratch/out")"
rm -f "$home/dresscalls"
om accent --status --json >/dev/null 2>&1 || fail "accent --status --json failed"
[[ $(dcalls) == $'accent:one:2\n--status\n--json' ]] || fail "accent --status --json: the look got: $(dcalls)"
rm -f "$home/dresscalls"
for a in '#e81123' --from-wallpaper --reset --status; do om accent "$a" >/dev/null 2>&1 || fail "accent $a failed"; done
[[ $(dcalls) == $'accent:one:1\n\\#e81123\naccent:one:1\n--from-wallpaper\naccent:one:1\n--reset\naccent:one:1\n--status' ]] || fail "accent: the look got: $(dcalls)"
# every argument arrives as it was typed: spaces, quotes, a glob, a command substitution, empty, a dash, a newline
rm -f "$home/dresscalls"
# shellcheck disable=SC2016  # the single quotes are the point: nothing may expand them
nasty=('a b' '$(touch pwned)' ';' '*' "it's" '' '-x' $'two\nlines' '`id`' '--look-not')
om dress "${nasty[@]}" >/dev/null 2>&1 || fail "dress with awkward arguments failed"
[[ $(dcalls) == "$({ echo "dress:one:${#nasty[@]}"; printf '%q\n' "${nasty[@]}"; })" ]] || fail "dress awkward arguments: the look got: $(dcalls)"
[[ ! -e pwned && ! -e $scratch/repos/one/pwned && ! -e $home/.local/share/omalook/looks/one/pwned ]] || fail "dress: an argument was run by a shell"
# --look NAME picks the look (and is not passed on); the look must be installed
rm -f "$home/dresscalls"
om dress t --look two >"$scratch/out" 2>&1 && fail "dress --look of an uninstalled look succeeded"
grep -q 'not installed' "$scratch/out" || fail "dress --look two (not installed): $(cat "$scratch/out")"
run "$scratch/repos/two/install.sh" --files-only
om dress --look two t --dark >/dev/null 2>&1 || fail "dress --look two failed"
om accent --look two --status >/dev/null 2>&1 || fail "accent --look two failed"
[[ $(dcalls) == $'dress:two:2\nt\n--dark\naccent:two:1\n--status' ]] || fail "--look two: the looks got: $(dcalls)"
# the look's exit status is ours
env_run() { run env FAKE_DRESS_EXIT=3 "$root/omalook" "$@"; }
env_run dress t >/dev/null 2>&1; [[ $? == 3 ]] || fail "dress: the look's exit status 3 was lost"
env_run accent --status >/dev/null 2>&1; [[ $? == 3 ]] || fail "accent: the look's exit status 3 was lost"
# errors, with nothing run
rm -f "$home/dresscalls"
run "$scratch/repos/plain/install.sh" --files-only
om dress t --look plain >"$scratch/out" 2>&1 && fail "dress on a look with no dress key succeeded"
grep -q 'the plain look cannot dress themes yet' "$scratch/out" || fail "dress, no dress key: $(cat "$scratch/out")"
om accent '#fff' --look plain >"$scratch/out" 2>&1 && fail "accent on a look with no dress key succeeded"
grep -q 'the plain look cannot set an accent yet' "$scratch/out" || fail "accent, no dress key: $(cat "$scratch/out")"
om dress t --look nonesuch >"$scratch/out" 2>&1 && fail "dress --look of an unknown look succeeded"
grep -q "unknown look 'nonesuch'" "$scratch/out" || fail "dress, unknown look: $(cat "$scratch/out")"
om dress >"$scratch/out" 2>&1 && fail "dress with nothing to dress succeeded"
grep -q 'needs a THEME' "$scratch/out" || fail "dress with no argument: $(cat "$scratch/out")"
om accent >"$scratch/out" 2>&1 && fail "accent with no argument succeeded"
om dress --look >"$scratch/out" 2>&1 && fail "dress --look with no name succeeded"
om --install https://example.invalid/t.git >/dev/null 2>&1 && fail "omalook --install (not after dress) was accepted"
[[ -z $(dcalls) ]] || fail "dress errors still ran the look: $(dcalls)"
new_home dressstock
om dress t >"$scratch/out" 2>&1 && fail "dress with the current look stock succeeded"
grep -q 'current look is stock' "$scratch/out" || fail "dress on stock: $(cat "$scratch/out")"
[[ ! -e $home/dresscalls ]] || fail "dress on stock ran a look"
# a look pinned at a commit that lacks its dress command says so
new_home dressold
run "$scratch/repos/one/install.sh" --files-only
om set one >/dev/null 2>&1
git -C "$home/.local/share/omalook/looks/one" rm -q --cached dress >/dev/null 2>&1; rm -f "$home/.local/share/omalook/looks/one/dress"
git -C "$home/.local/share/omalook/looks/one" checkout -q --detach HEAD 2>/dev/null
om dress t >"$scratch/out" 2>&1 && fail "dress with the command missing from the source succeeded"
grep -q 'does not have it yet' "$scratch/out" || fail "dress, missing command: $(cat "$scratch/out")"
# help lists them
om help >"$scratch/out" 2>&1 || fail "omalook help failed"
grep -q 'omalook dress' "$scratch/out" || fail "help: dress is not listed"
grep -q 'omalook accent' "$scratch/out" || fail "help: accent is not listed"
# the manifest: dress is optional; command (and accentCommand) are commands like extras.command
vd=$scratch/repos/vd
mkdir -p "$vd"
good() { jq "$1" "$scratch/repos/one/omalook.json" >"$vd/omalook.json"; om validate "$vd" >"$scratch/out" 2>&1; }
good '.' || fail "validate rejected a manifest with dress and accentCommand"
good 'del(.dress.accentCommand)' || fail "validate rejected a dress with no accentCommand"
good 'del(.dress)' || fail "validate rejected a manifest with no dress"
for edit in '.dress = "./dress"' '.dress = {}' '.dress.command = "./dress"' '.dress.command = []' '.dress.command = [1]' \
  '.dress.command = ["dress"]' '.dress.command = ["./../dress"]' '.dress.accentCommand = "./accent"' '.dress.accentCommand = ["/bin/sh"]' \
  '.dress.extra = 1' '.dress = null'; do
  good "$edit" && fail "validate accepted dress: $edit"
  grep -q 'dress' "$scratch/out" || fail "validate: no dress problem for $edit: $(cat "$scratch/out")"
done

# ---- status --json says which looks can dress and set an accent, their themes and where they come from (the text is pinned by status_pin)
new_home sj
status_json
jq -e '(.looks[] | select(.name == "one") | .dress == true and .accent == true and .themes == {dark: "one", light: "one-light"} and (.source.git | startswith("file://")) and (.source.commit | test("^[0-9a-f]{40}$")))
  and (.looks[] | select(.name == "plain") | .dress == false and .accent == false)' "$scratch/status.json" >/dev/null || fail "status --json: dress, accent, themes, source: $(jq -c '.looks' "$scratch/status.json")"

# ---- status --json for a panel: label, tagline (from the manifest, or the title and nothing), ownThemes from colors.toml, extras label and summary
new_home pd
status_json
jq -e '(.looks[] | select(.name == "two") | .label == "Fake two OS" and .tagline == "Plain words about two" and .ownThemes == null and .installState == "missing")
  and (.looks[] | select(.name == "plain") | .label == "Fake look plain" and .tagline == "" and .ownThemes == null
       and ([.extras[] | .label == .name and .summary == .description] | all))' "$scratch/status.json" >/dev/null || fail "status --json: label, tagline of a look that is not installed: $(jq -c .looks "$scratch/status.json")"
run "$scratch/repos/one/install.sh" --files-only
status_json
jq -e '.looks[] | select(.name == "one") | .ownThemes == {dark: {name: "one", palette: {background: null, surface: null, foreground: null, accent: null, colors: [null, null, null, null, null, null]}},
  light: {name: "one-light", palette: {background: null, surface: null, foreground: null, accent: null, colors: [null, null, null, null, null, null]}}}' "$scratch/status.json" >/dev/null || fail "status --json: ownThemes with a bare colors.toml: $(jq -c '.looks[] | select(.name == "one") | .ownThemes' "$scratch/status.json")"
cat >"$themes/one/colors.toml" <<'TOML'
mode = "dark"
# a comment
accent = "#E85260"
background = "#202020"   # trailing comment
lighter_background = '#2b2b2b'
dark_background = "#1c1c1c"
foreground = F3F3F3
red = "#f1707b"
color3 = "#f5c342"
green = "not a colour"
cyan = "$(touch pwned)"
blue = "#4aa3f0"
magenta = "#c58af0"
TOML
status_json
jq -e '.looks[] | select(.name == "one") | .ownThemes.dark.palette == {background: "#202020", surface: "#2b2b2b", foreground: "#f3f3f3", accent: "#e85260",
  colors: ["#f1707b", "#f5c342", null, null, "#4aa3f0", "#c58af0"]}' "$scratch/status.json" >/dev/null || fail "status --json: palette parsing: $(jq -c '.looks[] | select(.name == "one") | .ownThemes.dark' "$scratch/status.json")"
[[ ! -e pwned && ! -e $home/pwned && ! -e $themes/one/pwned ]] || fail "status --json: a colors.toml value was run"
rm "$themes/one-light/colors.toml"
status_json
jq -e '.looks[] | select(.name == "one") | .ownThemes.light == {name: "one-light", palette: null}' "$scratch/status.json" >/dev/null || fail "status --json: a missing colors.toml is not a null palette: $(jq -c '.looks[] | select(.name == "one") | .ownThemes' "$scratch/status.json")"

# ---- the manifest's optional layout and preview: validated (an unknown layout is a warning, a bad path an error), and in status --json
pv=$scratch/repos/pv
mkdir -p "$pv/img" "$scratch/outside"
printf 'png' >"$pv/img/shot.png"
printf 'secret' >"$scratch/outside/secret.png"
jq '.name = "pv" | .title = "Fake pv" | .marker = ".pv" | .themes = {dark: "pv", light: "pv-light"} | .layout = "taskbar-bottom" | .preview = "img/shot.png" | del(.source)' \
  "$scratch/repos/one/omalook.json" >"$pv/omalook.json"
vman() { jq "$@" "$pv/omalook.json" >"$vd/omalook.json"; om validate "$vd" >"$scratch/out" 2>&1; }
vman '.' || fail "validate rejected a manifest with layout and preview: $(cat "$scratch/out")"
vclean() { vman "$@" && ! grep -q warning "$scratch/out"; }   # valid, and nothing to warn about
for layout in taskbar-bottom menubar-dock tiled; do
  vclean ".layout = \"$layout\"" || fail "validate: layout $layout was not clean: $(cat "$scratch/out")"
done
vclean 'del(.layout, .preview)' || fail "validate: a manifest with neither layout nor preview: $(cat "$scratch/out")"
vman '.layout = "floating-islands"' || fail "validate: an unknown layout must not be an error: $(cat "$scratch/out")"
grep -q 'warning: layout "floating-islands" is not one omalook knows' "$scratch/out" || fail "validate: an unknown layout gave no warning: $(cat "$scratch/out")"
for edit in '.layout = 5' '.layout = null' '.layout = ["tiled"]'; do
  vman "$edit" && fail "validate accepted $edit"
  grep -q 'layout must be text' "$scratch/out" || fail "validate: no layout problem for $edit: $(cat "$scratch/out")"
done
# a preview that is not a safe path (or not text) is a warning, never an error: the look stays valid and has no picture
# shellcheck disable=SC2016  # '$(x)' is a path to refuse, and $p is jq's
for path in '../x.png' 'img/../../x.png' '/etc/x.png' './img/shot.png' 'img//shot.png' 'img/shot.txt' 'img/' '' 'img/shot.png/..' 'a\\b.png' 'a$(x).png' '-x.gif' 'preview@2x.png'; do
  vman --arg p "$path" '.preview = $p' || fail "validate refused the preview path '$path' (a warning only): $(cat "$scratch/out")"
  grep -q 'warning: preview .* is ignored' "$scratch/out" || fail "validate: no preview warning for '$path': $(cat "$scratch/out")"
done
for edit in '.preview = 5' '.preview = null' '.preview = ["a.png"]' '.preview = {"png": "a.png"}'; do
  vman "$edit" || fail "validate refused $edit (a warning only): $(cat "$scratch/out")"
  grep -q 'warning: preview .* is ignored' "$scratch/out" || fail "validate: no preview warning for $edit: $(cat "$scratch/out")"
done
vclean '.preview = "a/b c/d.WEBP"' || fail "validate: a plain nested preview path was not clean: $(cat "$scratch/out")"
vclean '.preview = "shot.jpg"' || fail "validate: a jpg preview was not clean: $(cat "$scratch/out")"
# status --json: `layout` is the text or null; `preview` is the absolute path only for an installed look, whose file is a regular one
# reached through no link
new_home pv
om add "$pv" >/dev/null 2>&1 || fail "add of a look with layout and preview failed"
# pv_is KEY WANT WHAT: status --json says KEY of the look pv is WANT (JSON)
pv_is() {
  status_json
  local got
  got=$(jq -c --arg k "$1" '.looks[] | select(.name == "pv") | .[$k]' "$scratch/status.json")
  [[ $got == "$2" ]] || fail "status --json: $3: $1 is $got, wanted $2"
}
pv_edit() { jq "$@" "$pv/omalook.json" >"$pv/omalook.new" && mv "$pv/omalook.new" "$pv/omalook.json"; }
pv_is layout '"taskbar-bottom"' "a look that is not installed"
pv_is preview null "a look that is not installed"
mkdir -p "$themes/pv" "$themes/pv-light" && : >"$themes/pv/.pv" && : >"$themes/pv-light/.pv"
pv_is preview "\"$pv/img/shot.png\"" "an installed look"
rm "$pv/img/shot.png"
pv_is preview null "a missing preview file"
ln -s "$scratch/outside/secret.png" "$pv/img/shot.png"
pv_is preview null "a preview that is a link out of the folder"
rm "$pv/img/shot.png"
printf 'png' >"$pv/img/real.png"
ln -s real.png "$pv/img/shot.png"
pv_is preview null "a preview that is a link inside the folder"
rm "$pv/img/shot.png"
mv "$pv/img" "$scratch/outside/img" && ln -s "$scratch/outside/img" "$pv/img" && printf 'png' >"$scratch/outside/img/shot.png"
pv_is preview null "a preview behind a linked folder"
rm "$pv/img"
mkdir -p "$pv/img/shot.png"
pv_is preview null "a folder in place of the picture"
rm -r "$pv/img"
# a bad preview (a path that leaves the folder, an odd file name, not text) is a null preview, and status --json still lists every look
mkdir -p "$pv/img" && printf 'png' >"$pv/img/shot.png" && printf 'png' >"$pv/img/preview@2x.png"
for edit in '.preview = "../outside/secret.png"' '.preview = "img/preview@2x.png"' '.preview = {"png": "img/shot.png"}' '.preview = 5' '.preview = null'; do
  pv_edit "$edit"
  pv_is preview null "a bad preview ($edit)"
  jq -e '.looks | length >= 2' "$scratch/status.json" >/dev/null || fail "status --json lost looks over $edit: $(jq -c '[.looks[].name]' "$scratch/status.json")"
done
rm -r "$pv/img"
pv_edit '.preview = "img/shot.png" | del(.layout)'
mkdir -p "$pv/img" && printf 'png' >"$pv/img/shot.png"
pv_is layout null "a look with no layout"
pv_is preview "\"$pv/img/shot.png\"" "a look with no layout"
pv_edit 'del(.preview)'
pv_is preview null "a look with no preview"
pv_edit '.layout = "floating-islands"'
pv_is layout '"floating-islands"' "an unknown layout is passed on as it is"
jq -e '[.looks[] | select(.name != "pv") | [.layout, .preview]] | all(. == [null, null])' "$scratch/status.json" >/dev/null || fail "status --json: looks with neither key: $(jq -c '[.looks[] | [.name, .layout, .preview]]' "$scratch/status.json")"

# ---- dress --available --json and --list --json: preview and palette added, dressedAs and active on available, the rest passed through
new_home pe
run "$scratch/repos/one/install.sh" --files-only
om set one >/dev/null 2>&1 || fail "enrich: set one failed"
omarchy_themes=$scratch/omarchy-share/themes
mkdir -p "$omarchy_themes/frost" "$omarchy_themes/plain" "$themes/my theme" "$themes/one-frost" "$themes/linked" "$themes/one-nord" "$home/elsewhere"
printf 'accent = "#111111"\nbackground = "#222222"\nred = "#333333"\n' >"$omarchy_themes/frost/colors.toml"
echo png >"$omarchy_themes/frost/preview.png"
printf 'accent = "#aaaaaa"\nbackground = "#bbbbbb"\n' >"$themes/my theme/colors.toml"
echo jpg >"$themes/my theme/preview.jpg"
echo secret >"$home/elsewhere/secret.png"
ln -s "$home/elsewhere/secret.png" "$themes/linked/preview.png"
printf 'accent = "#999999"\n' >"$themes/one-frost/colors.toml"
ln -s "$omarchy_themes/frost/preview.png" "$themes/one-frost/preview.png"
cat >"$home/dress-available.json" <<'JSON'
[{"name":"frost","origin":"omarchy","mode":"dark","dressed":true,"canDress":true,"reason":null},
 {"name":"my theme","origin":"user","mode":"light","dressed":false,"canDress":true,"reason":null},
 {"name":"linked","origin":"user","mode":null,"dressed":false,"canDress":true,"reason":null},
 {"name":"plain","origin":"omarchy","mode":null,"dressed":false,"canDress":true,"reason":null},
 {"name":"..","origin":"user","mode":null,"dressed":false,"canDress":false,"reason":"odd"}]
JSON
cat >"$home/dress-list.json" <<'JSON'
[{"name":"one-frost","source":"frost","mode":"dark","sourceUpdated":false,"active":false},
 {"name":"one-nord","source":"ghost","mode":"light","sourceUpdated":true,"active":false}]
JSON
echo one-frost >"$home/.local/state/omarchy/current/theme.name"
run env OMARCHY_PATH="$scratch/omarchy-share" "$root/omalook" dress --available --json >"$scratch/out" 2>"$scratch/err" || fail "enrich: dress --available --json failed: $(cat "$scratch/err")"
jq -e --arg d "$omarchy_themes" --arg h "$themes" '
  (.[] | select(.name == "frost")) as $f | (.[] | select(.name == "my theme")) as $m
  | length == 5 and ($f.preview == $d + "/frost/preview.png") and $f.palette.accent == "#111111" and $f.palette.surface == "#222222" and $f.palette.colors[0] == "#333333"
  and $f.dressedAs == "one-frost" and $f.active == true and $f.origin == "omarchy" and $f.canDress == true
  and $m.preview == $h + "/my theme/preview.jpg" and $m.palette.accent == "#aaaaaa" and $m.dressedAs == null and $m.active == false
  and ((.[] | select(.name == "linked")) | .preview == null and .palette == null)
  and ((.[] | select(.name == "plain")) | .preview == null and .palette == null)
  and ((.[] | select(.name == "..")) | .preview == null and .palette == null and .dressedAs == null)' "$scratch/out" >/dev/null || fail "enrich: dress --available --json: $(cat "$scratch/out") $(cat "$scratch/err")"
echo "my theme" >"$home/.local/state/omarchy/current/theme.name"
om dress --available --json >"$scratch/out" 2>/dev/null
jq -e '[.[] | select(.active) | .name] == ["my theme"]' "$scratch/out" >/dev/null || fail "enrich: active is not the active theme's own name: $(jq -c '[.[] | {name, active}]' "$scratch/out")"
# --list: the dressed folder's own regular picture, else the source theme's; its palette from the dressed folder; the look's fields stay
run env OMARCHY_PATH="$scratch/omarchy-share" "$root/omalook" dress --list --json >"$scratch/out" 2>"$scratch/err" || fail "enrich: dress --list --json failed"
jq -e --arg d "$omarchy_themes" '
  .[0].name == "one-frost" and .[0].source == "frost" and .[0].sourceUpdated == false and .[0].mode == "dark"
  and .[0].preview == $d + "/frost/preview.png" and .[0].palette.accent == "#999999" and (.[0] | has("dressedAs") | not)' "$scratch/out" >/dev/null || fail "enrich: dress --list --json: $(cat "$scratch/out")"
jq -e '.[1].name == "one-nord" and .[1].palette == null and .[1].preview == null and .[1].sourceUpdated == true' "$scratch/out" >/dev/null || fail "enrich: dress --list --json, a folder that is not there: $(jq -c '.[1]' "$scratch/out")"
# output that is not an array of records, and the look's own exit status, pass through
echo 'not json {' >"$home/dress-list.json"
om dress --list --json >"$scratch/out" 2>&1 || fail "enrich: non-JSON output failed"
[[ $(<"$scratch/out") == 'not json {' ]] || fail "enrich: non-JSON output was changed: $(cat "$scratch/out")"
echo '{"name":"x"}' >"$home/dress-list.json"
om dress --list --json >"$scratch/out" 2>&1
[[ $(jq -c . "$scratch/out") == '{"name":"x"}' ]] || fail "enrich: a JSON object (not an array) was changed: $(cat "$scratch/out")"
echo '[{"source":"x"},{"name":"y"}]' >"$home/dress-list.json"
om dress --list --json >"$scratch/out" 2>&1
[[ $(jq -c . "$scratch/out") == '[{"source":"x"},{"name":"y"}]' ]] || fail "enrich: records without a name were changed: $(cat "$scratch/out")"
run env FAKE_DRESS_EXIT=3 "$root/omalook" dress --list --json >"$scratch/out" 2>&1; rc=$?
[[ $rc == 3 ]] || fail "enrich: the look's exit status 3 became $rc"
# without --json nothing is touched: the look's output, byte for byte
om dress --list >"$scratch/out" 2>&1
[[ $(<"$scratch/out") == "one dress ran in one" ]] || fail "dress --list without --json was changed: $(cat "$scratch/out")"

# ---- dress THEME --use: dress (or reuse a fresh copy), then omarchy theme set the dressed theme the look's own list names
new_home use
run "$scratch/repos/one/install.sh" --files-only
om set one >/dev/null 2>&1 || fail "use: set one failed"
: >"$home/calls"
echo '[{"name":"one-keep","source":"frost","sourceUpdated":false},{"name":"one-old","source":"nord","sourceUpdated":true}]' >"$home/dress-list.json"
dcalls() { cat "$home/dresscalls" 2>/dev/null || true; }
rm -f "$home/dresscalls"
om dress frost --use >"$scratch/out" 2>&1 || fail "use: a fresh dressed theme failed: $(cat "$scratch/out")"
[[ $(active) == one-keep && $(calls | tail -1) == "theme one-keep" ]] || fail "use: the active theme is $(active), not one-keep"
[[ $(dcalls | grep -c '^dress:one:1$') == 0 ]] || fail "use: a fresh copy was dressed again: $(dcalls)"
# a stale copy is dressed again, and the name comes from the list afterwards
echo '[{"name":"zz-nord","source":"nord","sourceUpdated":true}]' >"$home/dress-list.json"
echo '[{"name":"zz-nord","source":"nord","sourceUpdated":false}]' >"$home/dress-list.after.json"
rm -f "$home/dresscalls"
om dress nord --use >"$scratch/out" 2>&1 || fail "use: a stale dressed theme failed: $(cat "$scratch/out")"
[[ $(dcalls | grep -c '^dress:one:1$') == 1 && $(dcalls) == *$'\nnord\n'* && $(active) == zz-nord ]] || fail "use: a stale copy was not dressed again, or the theme is $(active): $(dcalls)"
# a flag asks for a new dressing even when the copy is fresh; the flags reach the look, --use does not
rm -f "$home/dresscalls"
om dress nord --use --light --accent '#e81123' >"$scratch/out" 2>&1 || fail "use with flags failed: $(cat "$scratch/out")"
[[ $(dcalls) == *$'dress:one:4\nnord\n--light\n--accent\n\\#e81123'* ]] || fail "use with flags: the look got: $(dcalls)"
# a theme with a space in its name
echo '[]' >"$home/dress-list.json"
echo '[{"name":"one-my theme","source":"my theme","sourceUpdated":false}]' >"$home/dress-list.after.json"
om dress 'my theme' --use >"$scratch/out" 2>&1 || fail "use: a name with a space failed: $(cat "$scratch/out")"
[[ $(active) == "one-my theme" ]] || fail "use: a name with a space: the theme is $(active)"
# step 1 fails: nothing is switched, the step is named, the look's status is ours
: >"$home/calls"
echo '[]' >"$home/dress-list.json"
rm -f "$home/dress-list.after.json"
run env FAKE_DRESS_EXIT=3 "$root/omalook" dress nord --use >"$scratch/out" 2>&1; rc=$?
[[ $rc == 3 && -z $(calls) && $(<"$scratch/out") == *"dressing nord failed"* ]] || fail "use: the dress step failing: exit $rc, calls '$(calls)', out: $(cat "$scratch/out")"
# the dress step passes, but the look lists nothing made from the theme
om dress nord --use >"$scratch/out" 2>&1; rc=$?
[[ $rc != 0 && -z $(calls) && $(<"$scratch/out") == *"lists no dressed theme made from it"* ]] || fail "use: no dressed theme found: exit $rc, calls '$(calls)', out: $(cat "$scratch/out")"
# step 2 fails: omarchy theme set
echo '[{"name":"one-nord","source":"nord","sourceUpdated":false}]' >"$home/dress-list.json"
run env FAIL_THEME=1 "$root/omalook" dress nord --use >"$scratch/out" 2>&1; rc=$?
[[ $rc != 0 && $(<"$scratch/out") == *"omarchy theme set one-nord failed"* ]] || fail "use: the theme step failing: exit $rc, out: $(cat "$scratch/out")"
# usage errors change nothing
: >"$home/calls"
for bad in "--use" "a b --use" "nord --use --list" "nord --use --json" "nord --use --remove x" "nord --use --all"; do
  # shellcheck disable=SC2086  # the words are the test
  om dress $bad >"$scratch/out" 2>&1 && fail "use: accepted: dress $bad"
done
[[ -z $(calls) ]] || fail "use: a refused command switched a theme: $(calls)"

# ---- extras on|off: one extra of the current look, by the same rules as set
new_home ex
run "$scratch/repos/one/install.sh" --files-only
om extras on alpha >"$scratch/out" 2>&1 && fail "extras: worked with no look switched to (stock)"
grep -q 'current look is stock' "$scratch/out" || fail "extras on stock: $(cat "$scratch/out")"
om set one >/dev/null 2>&1 || fail "extras: set one failed"
om extras >"$scratch/out" 2>&1 && fail "extras: no action was accepted"
om extras sideways alpha >/dev/null 2>&1 && fail "extras: a wrong action was accepted"
om extras on >/dev/null 2>&1 && fail "extras on: no name was accepted"
: >"$home/calls"
om extras on nonesuch >"$scratch/out" 2>&1 && fail "extras: an unknown extra was accepted"
grep -q 'has no extra nonesuch' "$scratch/out" || fail "extras, unknown name: $(cat "$scratch/out")"
om extras off alpha nonesuch >/dev/null 2>&1 && fail "extras: one unknown name among known ones was accepted"
[[ -z $(calls) && $(extras_on one) == "alpha beta " ]] || fail "extras: an unknown name still changed something: '$(extras_on one)'"
om extras off alpha >"$scratch/out" 2>&1 || { fail "extras off alpha failed"; cat "$scratch/out"; }
[[ $(extras_on one) == "beta " && $(st .managed.one) == '["beta"]' ]] || fail "extras off: on='$(extras_on one)' managed=$(st .managed.one)"
om extras off alpha >"$scratch/out" 2>&1 || fail "extras off twice failed"
grep -q 'already off' "$scratch/out" || fail "extras off twice: $(cat "$scratch/out")"
om extras on alpha gamma >"$scratch/out" 2>&1 || { fail "extras on alpha gamma failed"; cat "$scratch/out"; }
[[ $(extras_on one) == "alpha beta gamma " && $(st .managed.one) == '["alpha","beta","gamma"]' ]] || fail "extras on: on='$(extras_on one)' managed=$(st .managed.one)"
om extras on alpha >"$scratch/out" 2>&1 || fail "extras on twice failed"
grep -q 'already on' "$scratch/out" || fail "extras on twice: $(cat "$scratch/out")"
[[ $(grep -c 'one on alpha' "$home/calls") == 1 ]] || fail "extras on twice ran the extra twice: $(calls)"
status_json
jq -e '.looks[] | select(.name == "one") | [.extras[] | select(.state == "on" and .ours)] | length == 3' "$scratch/status.json" >/dev/null || fail "status --json after extras: $(jq -c '.looks[0].extras' "$scratch/status.json")"
# leaving the look still turns off what extras turned on
om set stock >/dev/null 2>&1 || fail "extras: set stock failed"
[[ $(extras_on one) == "" ]] || fail "extras: stock left extras on: '$(extras_on one)'"
# an extra that is the owner's (on, with no record) is left alone, on or off
new_home exy
run "$scratch/repos/one/install.sh" --files-only
om set one --extras none >/dev/null 2>&1 || fail "extras: set one --extras none failed"
mkdir -p "$home/fake/one" && echo mine >"$home/fake/one/gamma"
om extras on gamma >"$scratch/out" 2>&1 || fail "extras on of an owner's extra failed"
grep -q 'yours' "$scratch/out" || fail "extras on, yours: $(cat "$scratch/out")"
[[ $(st '.managed // {}') == '{}' ]] || fail "extras on took the owner's extra: $(cat "$state")"
om extras off gamma >"$scratch/out" 2>&1 && fail "extras off turned off an owner's extra"
[[ -f $home/fake/one/gamma && $(cat "$home/fake/one/gamma") == mine ]] || fail "extras off touched an owner's extra"
# a failing extra is reported with exit 1 and not recorded; a look that is not installed is refused
run env FAKE_FAIL=alpha "$root/omalook" extras on alpha >"$scratch/out" 2>&1 && fail "extras on of a failing extra succeeded"
[[ $(extras_on one) == "gamma " && $(st '.managed // {}') == '{}' ]] || fail "extras on of a failing extra was recorded: $(extras_on one) $(cat "$state")"
printf '%s\n' '{"previousTheme":"x","current":"two","managed":{}}' >"$state"
om extras on alpha >"$scratch/out" 2>&1 && fail "extras of a look that is not installed succeeded"
grep -q 'not installed' "$scratch/out" || fail "extras, not installed: $(cat "$scratch/out")"
# your StartBar tweaks of an extra's keys survive turning it off and on
mem_home exm
om set one >/dev/null 2>&1 || fail "extras memory: set one failed"
sbset alignment '"right"'
om extras off alpha >/dev/null 2>&1 || fail "extras memory: off failed"
sbis '"left"' 1 || fail "extras memory: off did not put the earlier values back: $(sbget alignment) $(sbget opacity)"
om extras on alpha >"$scratch/out" 2>&1 || fail "extras memory: on failed"
sbis '"right"' 0.85 || fail "extras memory: the tweak did not come back: $(sbget alignment) $(sbget opacity)"
grep -q 'tweaks are back' "$scratch/out" || fail "extras memory: no word about it: $(cat "$scratch/out")"

# managed: what omalook turned on, even when the look never says "ours" (a plain "on" in its status); an owner's extra is not
new_home exg
run "$scratch/repos/one/install.sh" --files-only
om set one --extras alpha >/dev/null 2>&1 || fail "managed: set one failed"
echo plain >"$home/fake/one/alpha"   # as a look that never says "ours" would report it
mkdir -p "$home/fake/one" && echo mine >"$home/fake/one/gamma"
status_json
jq -e '.looks[] | select(.name == "one") | (.extras[] | select(.name == "alpha") | .state == "on" and .ours == false and .managed == true) and (.extras[] | select(.name == "gamma") | .state == "on" and .managed == false)' "$scratch/status.json" >/dev/null || fail "status --json: managed: $(jq -c '.looks[] | select(.name == "one") | .extras' "$scratch/status.json")"
om extras off alpha >/dev/null 2>&1 || fail "extras off of a managed extra that reads plain on failed"
[[ ! -e $home/fake/one/alpha ]] || fail "extras off did not turn off a managed extra that reads plain on"

# a look installed by hand before omalook (its theme active, no state file): the first thing that writes the state records
# the owner's earlier theme, extras as set does, so that stock goes back to it
new_home exo
run "$scratch/repos/one/install.sh" --files-only
echo one >"$home/.local/state/omarchy/current/theme.name"
mkdir -p "$home/fake" && echo nord >"$home/fake/one-previous-theme"
[[ ! -e $state ]] || fail "test setup: a state file exists"
om extras on alpha >"$scratch/out" 2>&1 || { fail "extras on from a hand-installed look failed"; cat "$scratch/out"; }
[[ $(st .previousTheme) == '"nord"' ]] || fail "extras first: the earlier theme was not recorded: $(cat "$state")"
: >"$home/calls"
om set stock >/dev/null 2>&1 || fail "extras first: set stock failed"
[[ $(active) == nord ]] || fail "extras first, then stock: went to $(active), not nord"

# ---- panel install|remove|open|status: a copy of plugin/ with a marker, enabled through omarchy; only ever its own folder
new_home pn
pdest=$home/.config/omarchy/plugins/io.github.bmaltais.omalook-panel
pid=io.github.bmaltais.omalook-panel
om panel status >"$scratch/out" 2>&1 || fail "panel status failed"
grep -q 'not installed' "$scratch/out" || fail "panel status before install: $(cat "$scratch/out")"
om panel open >"$scratch/out" 2>&1 && fail "panel open before install succeeded"
om panel remove >"$scratch/out" 2>&1 || fail "panel remove before install failed"
grep -q 'not installed' "$scratch/out" || fail "panel remove before install: $(cat "$scratch/out")"
[[ ! -e $pdest && ! -e $home/shellcalls ]] || fail "panel remove before install changed something"
om panel install >"$scratch/out" 2>&1 || { fail "panel install failed"; cat "$scratch/out"; }
[[ -f $pdest/manifest.json && -f $pdest/Panel.qml && -f $pdest/i18n/en.json && -f $pdest/.omalook ]] || fail "panel install: the plugin is not in $pdest: $(ls -A "$pdest")"
diff -r -q -x .omalook "$root/plugin" "$pdest" >/dev/null || fail "panel install: the copy differs from plugin/"
[[ $(jq -r .id "$pdest/manifest.json") == "$pid" ]] || fail "panel install: wrong manifest"
[[ -z $(find "$home/.config/omarchy/plugins" -name '.io.github*') ]] || fail "panel install: left a temporary folder"
grep -qx "shell: -q shell rescanPlugins" "$home/shellcalls" || fail "panel install: the shell was not told to rescan: $(cat "$home/shellcalls")"
grep -q reloadPlugins "$home/shellcalls" && fail "a first panel install reloaded the plugins"
grep -qx "bar put $pid --section right" "$home/shellcalls" || fail "panel install: the widget was not put on the bar: $(cat "$home/shellcalls")"
run env PANEL_LIST="[{\"id\":\"$pid\",\"enabled\":true}]" "$root/omalook" panel status >"$scratch/out" 2>&1
grep -q 'installed, up to date.*; enabled in the shell' "$scratch/out" || fail "panel status after install: $(cat "$scratch/out")"
# again: the same result, the folder replaced (also a stale file of ours)
echo stale >"$pdest/stale.txt"
: >"$home/shellcalls"
om panel install >/dev/null 2>&1 || fail "panel install twice failed"
grep -qx "shell: -q shell reloadPlugins" "$home/shellcalls" || fail "panel install over an installed copy: the shell was not told to reload: $(cat "$home/shellcalls")"
[[ ! -e $pdest/stale.txt && -f $pdest/.omalook ]] || fail "panel install twice: did not replace the folder"
echo changed >"$pdest/Panel.qml"
om panel status 2>&1 | grep -q 'differs' || fail "panel status: a changed copy is not noticed"
om panel install >/dev/null 2>&1
# open: the toggle, by id; a "false" answer is an error
: >"$home/shellcalls"
om panel open >/dev/null 2>&1 || fail "panel open failed"
grep -qx "shell: shell toggle $pid" "$home/shellcalls" || fail "panel open: wrong call: $(cat "$home/shellcalls")"
run env TOGGLE_ANSWER=false "$root/omalook" panel open >"$scratch/out" 2>&1 && fail "panel open with a false answer succeeded"
run env FAIL_SHELL=1 "$root/omalook" panel open >/dev/null 2>&1 && fail "panel open with no shell succeeded"
# install with no shell running still installs, and says what is left to do
rm -rf "$pdest"
run env FAIL_SHELL=1 "$root/omalook" panel install >"$scratch/out" 2>&1 || fail "panel install with no shell failed"
[[ -f $pdest/.omalook ]] || fail "panel install with no shell: nothing installed"
grep -q 'omarchy bar put' "$scratch/out" || fail "panel install with no shell did not say what is left: $(cat "$scratch/out")"
# remove: disables, deletes the folder, nothing else
mkdir -p "$home/.config/omarchy/plugins/io.github.other" && echo x >"$home/.config/omarchy/plugins/io.github.other/manifest.json"
echo '{"keep":1}' >"$home/.config/omarchy/shell.json"
: >"$home/shellcalls"
om panel remove >"$scratch/out" 2>&1 || fail "panel remove failed"
[[ ! -e $pdest ]] || fail "panel remove: the folder is still there"
grep -qx "plugin disable $pid" "$home/shellcalls" || fail "panel remove: not disabled: $(cat "$home/shellcalls")"
[[ $(cat "$home/.config/omarchy/plugins/io.github.other/manifest.json") == x && $(cat "$home/.config/omarchy/shell.json") == '{"keep":1}' ]] || fail "panel remove touched something else"
om panel remove >/dev/null 2>&1 || fail "panel remove twice failed"
# a folder of that name that is not ours, or a link: refused by install, remove and status, left as it is
for kind in folder link; do
  rm -rf "$pdest"
  if [[ $kind == folder ]]; then mkdir -p "$pdest" && echo mine >"$pdest/manifest.json"; else mkdir -p "$home/elsewhere" && echo mine >"$home/elsewhere/manifest.json" && ln -s "$home/elsewhere" "$pdest"; fi
  : >"$home/shellcalls"
  om panel install >/dev/null 2>&1 && fail "panel install over a foreign $kind succeeded"
  om panel remove >/dev/null 2>&1 && fail "panel remove of a foreign $kind succeeded"
  om panel status 2>&1 | grep -q 'not an omalook panel' || fail "panel status of a foreign $kind"
  [[ $(cat "$pdest/manifest.json") == mine && ! -f $pdest/.omalook && -z $(cat "$home/shellcalls") ]] || fail "panel: touched a foreign $kind"
done
[[ -L $pdest ]] || fail "panel: the foreign link is gone"
om panel bogus >/dev/null 2>&1 && fail "panel with a wrong action succeeded"
om help >"$scratch/out" 2>&1
grep -q 'omalook panel' "$scratch/out" || fail "help: panel is not listed"
grep -q 'omalook extras' "$scratch/out" || fail "help: extras is not listed"

# ---- install.sh: a link in ~/.local/bin, refused over somebody else's file, removed only when ours
new_home inst
run "$root/install.sh" >"$scratch/out" 2>&1 || { fail "install.sh failed"; cat "$scratch/out"; }
[[ -L $home/.local/bin/omalook && $(readlink -f "$home/.local/bin/omalook") == "$root/omalook" ]] || fail "install.sh: no link to omalook"
run "$home/.local/bin/omalook" list >/dev/null 2>&1 || fail "install.sh: the link does not run"
run "$root/install.sh" >/dev/null 2>&1 || fail "install.sh twice failed"
run "$root/install.sh" --uninstall >/dev/null 2>&1 || fail "install.sh --uninstall failed"
[[ ! -e $home/.local/bin/omalook && ! -L $home/.local/bin/omalook ]] || fail "install.sh --uninstall left the link"
run "$root/install.sh" --uninstall >/dev/null 2>&1 || fail "install.sh --uninstall twice failed"
echo mine >"$home/.local/bin/omalook"
run "$root/install.sh" >"$scratch/out" 2>&1 && fail "install.sh replaced a foreign file"
run "$root/install.sh" --uninstall >/dev/null 2>&1 && fail "install.sh --uninstall removed a foreign file"
[[ $(cat "$home/.local/bin/omalook") == mine ]] || fail "install.sh changed a foreign file"
rm -f "$home/.local/bin/omalook" && ln -s /usr/bin/true "$home/.local/bin/omalook"
run "$root/install.sh" >/dev/null 2>&1 && fail "install.sh replaced a foreign link"
[[ $(readlink "$home/.local/bin/omalook") == /usr/bin/true ]] || fail "install.sh changed a foreign link"

# ---- scripts/check-pins: a look repo on this machine must hold the pinned commit, and its omalook.json must match the entry
"$root/scripts/check-pins" "$scratch/builtin" "$scratch/repos/one" >"$scratch/out" 2>&1 || fail "check-pins failed on a matching pin: $(cat "$scratch/out")"
"$root/scripts/check-pins" "$scratch/builtin" "$scratch/nowhere" >"$scratch/out" 2>&1 || fail "check-pins failed when the look's repo is not on this machine: $(cat "$scratch/out")"
mkdir -p "$scratch/pins"
jq '.source.commit = "0123456789abcdef0123456789abcdef01234567"' "$scratch/builtin/one.json" >"$scratch/pins/one.json"
"$root/scripts/check-pins" "$scratch/pins" "$scratch/repos/one" >"$scratch/out" 2>&1 && fail "check-pins passed a pin whose commit is not in the repo"
grep -q 'FAIL: one: the pin 0123456789abcdef0123456789abcdef01234567 is not in' "$scratch/out" || fail "check-pins: no loud message for a missing commit: $(cat "$scratch/out")"
jq '.tagline = "changed"' "$scratch/builtin/one.json" >"$scratch/pins/one.json"
"$root/scripts/check-pins" "$scratch/pins" "$scratch/repos/one" >"$scratch/out" 2>&1 && fail "check-pins passed an entry that differs from the repo's omalook.json"
grep -q 'differs from omalook.json' "$scratch/out" || fail "check-pins: no message for a differing entry: $(cat "$scratch/out")"

# ... and warns (exit 0) when the repo's origin/main is ahead of the pin or does not hold it; offline (no remote) it says so
"$root/scripts/check-pins" "$scratch/builtin" "$scratch/repos/one" >"$scratch/out" 2>&1
grep -q '^note: one: could not reach the remote' "$scratch/out" || fail "check-pins: no 'could not reach the remote' with no remote: $(cat "$scratch/out")"
grep -q '^warn' "$scratch/out" && fail "check-pins: warned with no remote: $(cat "$scratch/out")"
git clone -q "file://$scratch/repos/one" "$scratch/clones/one" 2>/dev/null || fail "check-pins: scratch clone failed"
"$root/scripts/check-pins" "$scratch/builtin" "$scratch/clones/one" >"$scratch/out" 2>&1 || fail "check-pins failed on an equal pin: $(cat "$scratch/out")"
[[ ! -s $scratch/out ]] || fail "check-pins: output for a pin equal to main: $(cat "$scratch/out")"
echo more >"$scratch/repos/one/more.txt" && git -C "$scratch/repos/one" add -A && git -C "$scratch/repos/one" commit -q -m more
"$root/scripts/check-pins" "$scratch/builtin" "$scratch/clones/one" >"$scratch/out" 2>&1 || fail "check-pins failed (not just warned) on a pin behind main: $(cat "$scratch/out")"
grep -q "^warn: one main is 1 commit ahead of its pin (${commit_one:0:7}.*): run scripts/pin one $scratch/clones/one\$" "$scratch/out" || fail "check-pins: no warning for a pin behind main: $(cat "$scratch/out")"
echo more2 >>"$scratch/repos/one/more.txt" && git -C "$scratch/repos/one" commit -q -am more2
"$root/scripts/check-pins" "$scratch/builtin" "$scratch/clones/one" >"$scratch/out" 2>&1 || fail "check-pins failed on a pin 2 behind main"
grep -q '^warn: one main is 2 commits ahead' "$scratch/out" || fail "check-pins: plural warning missing: $(cat "$scratch/out")"
# the pin is a commit main does not hold (main was rewritten): a warning naming it, still exit 0
git -C "$scratch/repos/one" checkout -q --orphan rewritten && git -C "$scratch/repos/one" commit -q -m rewritten && git -C "$scratch/repos/one" branch -q -M main
"$root/scripts/check-pins" "$scratch/builtin" "$scratch/clones/one" >"$scratch/out" 2>&1 || fail "check-pins failed on a diverged pin: $(cat "$scratch/out")"
grep -q "^warn: one: the pin $commit_one is not in the history of one main" "$scratch/out" || fail "check-pins: no warning for a diverged pin: $(cat "$scratch/out")"

((failed == 0)) && echo "omalook tests: ok"
exit "$failed"
