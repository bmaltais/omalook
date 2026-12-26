#!/bin/bash
# The shipped neumorphism look (looks/neumorphism.json) with the real omaneu repo: fetched at its pin from the local clone
# (file://), in a scratch HOME with a stub `omarchy`. list, set --yes, --mode, status --json, stock, remove, and a foreign folder
# of the look's name refused. Skipped when omaneu is not at ~/github/omaneu (OMANEU_REPO) or lacks the pinned commit (check-pins
# says so). Nothing outside a temporary folder is read or written; `omarchy theme set` is a stub.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
repo=${OMANEU_REPO:-$HOME/github/omaneu}
commit=$(jq -r .source.commit "$root/looks/neumorphism.json")
git -C "$repo" cat-file -e "$commit^{commit}" 2>/dev/null || { echo "neumorphism: skipped ($repo is missing or lacks the pinned commit $commit)"; exit 0; }
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

b=$scratch/bin
mkdir -p "$b" "$scratch/builtin" "$scratch/omarchy/shell"
cat >"$b/omarchy" <<'STUB'
#!/bin/bash
[[ $1 == theme && $2 == set ]] || exit 2
mkdir -p "$HOME/.local/state/omarchy/current"
echo "$3" >"$HOME/.local/state/omarchy/current/theme.name"
STUB
cat >"$b/omarchy-theme-default" <<'STUB'
#!/bin/bash
echo "Tokyo Night"
STUB
chmod +x "$b"/*
# the shipped entry, with the source pointed at the local clone
jq --arg g "file://$repo" '.source.git = $g' "$root/looks/neumorphism.json" >"$scratch/builtin/neumorphism.json"

new_home() { # new_home NAME ACTIVE-THEME
  home=$scratch/$1
  themes=$home/.config/omarchy/themes
  mkdir -p "$home/.local/state/omarchy/current" "$themes"
  echo "$2" >"$home/.local/state/omarchy/current/theme.name"
}
# OMARCHY_PATH names a folder that is not a git checkout: the depth extra patches a checkout, and must never find a real one here
run() { env -i PATH="$b:/usr/bin" HOME="$home" LANG=C.UTF-8 OMARCHY_PATH="$scratch/omarchy" OMALOOK_BUILTIN_DIR="$scratch/builtin" "$@"; }
om() { run "$root/omalook" "$@"; }
active() { cat "$home/.local/state/omarchy/current/theme.name"; }

new_home a tokyo-night
om list >"$scratch/out" 2>&1 || fail "list failed"
grep -qE '^neumorphism +missing' "$scratch/out" || fail "list: neumorphism is not shown as missing: $(cat "$scratch/out")"
om set neumorphism >/dev/null 2>&1 </dev/null && fail "set without --yes installed a look unasked"
[[ ! -e $themes/neumorphism ]] || fail "set without --yes: installed something"
om set neumorphism --yes >"$scratch/out" 2>&1 || { fail "set neumorphism --yes failed"; cat "$scratch/out"; }
grep -q 'your earlier theme: tokyo-night' "$scratch/out" || fail "set: did not record tokyo-night: $(cat "$scratch/out")"
[[ $(active) == neumorphism || $(active) == neumorphism-light ]] || fail "set: active theme is $(active)"
for t in neumorphism neumorphism-light; do
  for f in colors.toml hyprland.lua shell.bar.toml shell.depth.toml neumorphism.lua .omaneu; do [[ -f $themes/$t/$f ]] || fail "set: $t/$f missing"; done
done
om list | grep -qE '^neumorphism +installed' || fail "list: neumorphism is not installed after set"
om set neumorphism --mode light >/dev/null 2>&1 || fail "set --mode light failed"
[[ $(active) == neumorphism-light ]] || fail "set --mode light: active theme is $(active)"
om set neumorphism --mode dark >/dev/null 2>&1 || fail "set --mode dark failed"
[[ $(active) == neumorphism ]] || fail "set --mode dark: active theme is $(active)"
om status --json >"$scratch/status.json" 2>&1 || fail "status --json failed"
# a newer pin: set brings the theme files up to date, and leaves them alone when they are
clone=$(find "$home/.local" -type d -path '*neumorphism/.git' | head -1)
echo old >"$themes/neumorphism/shell.depth.toml"
om set neumorphism --mode dark >/dev/null 2>&1 || fail "set again failed"
[[ $(cat "$themes/neumorphism/shell.depth.toml") == old ]] || fail "set: installed again with the same pin"
echo "0000000000000000000000000000000000000000" >"$clone/omalook-installed"
om set neumorphism --mode dark >/dev/null 2>&1 || fail "set with a newer pin failed"
cmp -s "$themes/neumorphism/shell.depth.toml" <(git -C "$repo" show "$commit:themes/neumorphism/shell.depth.toml") ||
  fail "set: kept the old theme files after the pin moved"
om status --json >"$scratch/status.json" 2>&1 || fail "status --json failed"
jq -e '.look == "neumorphism" and (.looks[] | select(.name == "neumorphism") | .layout == "tiled" and .label == "Neumorphism"
  and ([.extras[] | .name] == ["depth"]) and .themes.dark == "neumorphism")' "$scratch/status.json" >/dev/null ||
  fail "status --json: not as the manifest says: $(cat "$scratch/status.json")"
om extras on anything >/dev/null 2>&1 && fail "extras on: took an extra the look does not have"
om extras on depth >"$scratch/out" 2>&1 && fail "extras on depth: said yes without a git checkout of Omarchy"
[[ -z $(find "$scratch/omarchy" -type f) ]] || fail "extras on depth: wrote into a folder that is not a checkout"
grep -q 'not a git checkout' "$scratch/out" || fail "extras on depth: did not say why not: $(cat "$scratch/out")"
om set stock >"$scratch/out" 2>&1 || { fail "set stock failed"; cat "$scratch/out"; }
[[ $(active) == tokyo-night ]] || fail "stock: active theme is $(active), not tokyo-night"
[[ -f $themes/neumorphism/.omaneu ]] || fail "stock: deleted a theme"
om remove neumorphism --yes >"$scratch/out" 2>&1 || { fail "remove failed"; cat "$scratch/out"; }
[[ ! -e $themes/neumorphism && ! -e $themes/neumorphism-light ]] || fail "remove: left a theme folder"

# a theme folder of the look's name that is not the look's: refused, even with --yes, and left alone
new_home b tokyo-night
mkdir -p "$themes/neumorphism-light" && echo mine >"$themes/neumorphism-light/colors.toml"
om set neumorphism --yes >/dev/null 2>&1 && fail "set: overwrote a foreign folder"
[[ $(cat "$themes/neumorphism-light/colors.toml") == mine && ! -e $themes/neumorphism && $(active) == tokyo-night ]] || fail "set: touched a foreign folder or the theme"

((failed == 0)) && echo "neumorphism: ok"
exit "$failed"
