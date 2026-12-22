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
# stub: `omarchy theme set NAME` records NAME as the active theme (fails when FAIL_THEME is set)
[[ $1 == theme && $2 == set ]] || exit 2
[[ -z ${FAIL_THEME:-} ]] || exit 1
mkdir -p "$HOME/.local/state/omarchy/current"
echo "$3" >"$HOME/.local/state/omarchy/current/theme.name"
echo "theme $3" >>"$HOME/calls"
STUB
chmod +x "$scratch/bin/omarchy"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

# mk_look NAME: a fake look as a git repo in $scratch/repos/NAME, pinned as a built-in entry
mk_look() {
  local name=$1 repo=$scratch/repos/$1 f
  mkdir -p "$repo"
  for f in omalook.json install.sh uninstall.sh extras; do
    sed -e "s/@NAME@/$name/g" -e "s#@URL@#file://$repo#g" "$root/tests/fixtures/look/$f" >"$repo/$f"
  done
  chmod +x "$repo/install.sh" "$repo/uninstall.sh" "$repo/extras"
  git -C "$repo" init -q -b main && git -C "$repo" add -A && git -C "$repo" commit -q -m "$name"
  OMALOOK_BUILTIN_DIR=$scratch/builtin "$root/scripts/pin" "$name" "$repo" >/dev/null
}
mk_look one
mk_look two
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
! grep -q 'one install' "$home/calls" || fail "set: reinstalled an installed look"
[[ $(calls | tail -1) == "theme one" ]] || fail "set: the theme was not the last step"
om set one --yes >/dev/null 2>&1 || fail "set again failed"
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
grep -q 'Known looks: one two, stock' "$scratch/out" || fail "unknown look: does not list the known looks: $(cat "$scratch/out")"
om list >"$scratch/out" 2>&1
grep -qE '^one +missing' "$scratch/out" || fail "list: one is not shown as missing"
om set one --yes >/dev/null 2>&1
om status >"$scratch/out" 2>&1
for want in 'look: one' 'alpha on' 'gamma off'; do grep -q "$want" "$scratch/out" || fail "status: no '$want'"; done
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

((failed == 0)) && echo "omalook tests: ok"
exit "$failed"
