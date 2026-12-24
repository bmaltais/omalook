#!/bin/bash
# Runs the panel's QML (plugin/) offscreen against a stub omalook, in a scratch home: no window on any screen, nothing of the
# owner's read or written. Needs quickshell and an Omarchy checkout ($OMARCHY_PATH, default /usr/share/omarchy); skips itself
# when they are not there. PANEL_OUT=DIR also saves pictures of the card there.
set -u
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
here=$root/tests/panel
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
if [[ ! -f $omarchy/shell/shell.qml ]] || ! command -v quickshell >/dev/null; then
  echo "panel tests: skipped (no quickshell or Omarchy shell)"
  exit 0
fi
out=${PANEL_OUT:-}
[[ -z $out ]] || mkdir -p "$out"

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

# The scratch shell: Omarchy's own modules (qs.Commons, qs.Ui), our plugin folder and the harness' shell.qml.
cfg=$scratch/config
mkdir -p "$cfg"
for item in "$omarchy"/shell/*; do [[ $(basename "$item") == shell.qml ]] || ln -s "$item" "$cfg/$(basename "$item")"; done
ln -s "$root/plugin" "$cfg/omalook-panel"
cp "$here/shell.qml" "$cfg/shell.qml"

# qmllint, when there is one: the plugin's files must load and use their imports; the checks that are noise for any Quickshell
# plugin (qs.* singletons are untyped to it, ids of the enclosing file used by inline components) are off.
lint=$(command -v qmllint6 || command -v qmllint || ls /usr/lib/qt6/bin/qmllint 2>/dev/null || true)
if [[ -n $lint ]]; then
  mkdir -p "$scratch/lint" && ln -s "$omarchy/shell" "$scratch/lint/qs"
  problems=$("$lint" -I "$scratch/lint" -I /usr/lib/qt6/qml --unqualified disable --missing-property disable --block-scope-var-declaration disable \
    --incompatible-type disable --unresolved-type disable --signal-handler-parameters disable "$root"/plugin/*.qml 2>&1 || true)
  [[ -z $problems ]] || fail "panel: qmllint says: $problems"
fi

# ---- run-detached (the wrapper the panel runs its actions through), on its own
w=$root/plugin/run-detached
wrun=$scratch/wrap/run
mkdir -p "$wrun"
wd() { XDG_RUNTIME_DIR=$wrun bash "$w" "$@"; }
# shellcheck disable=SC2016  # the arguments are meant to reach the command as they are
wd start test one -- bash -c 'sleep 0.6; printf "%s|" "$@"; echo err >&2; exit 3' _ '$(touch pwned)' '--x y' "it's" || fail "run-detached: start failed"
[[ $(stat -c %a "$wrun/omalook-panel") == 700 ]] || fail "run-detached: the job folder is not 0700"
wd start test two -- true 2>/dev/null
[[ $? == 75 ]] || fail "run-detached: a second job was not refused with 75"
[[ $(wd poll | jq -r '.state + " " + .job.kind + " " + (.job.argv | length | tostring)') == "running test 7" ]] || fail "run-detached: poll did not say running: $(wd poll)"
[[ $(jq -r 'keys | join(",")' "$wrun/omalook-panel/job.json") == "arg,argv,id,kind,label,pid,pidStart,startedAt" ]] || fail "run-detached: job.json has other keys: $(jq -c keys "$wrun/omalook-panel/job.json")"
for _ in $(seq 60); do [[ $(wd poll | jq -r .state) == running ]] || break; sleep 0.1; done
[[ $(wd poll | jq -r '.state + " " + (.code | tostring)') == "done 3" ]] || fail "run-detached: poll did not say done 3: $(wd poll)"
[[ $(wd poll | jq -r .log) == $'$(touch pwned)|--x y|it\'s|err' ]] || fail "run-detached: the output or the argv changed: $(wd poll | jq -c .log)"
[[ ! -e pwned && ! -e $scratch/pwned ]] || fail "run-detached: an argument was run by a shell"
wd clean
[[ -z $(find "$wrun/omalook-panel" -mindepth 1) && $(wd poll) == '{"state":"none"}' ]] || fail "run-detached: clean left files"
mkdir -p "$scratch/wrap/elsewhere" "$scratch/wrap/link"
ln -s "$scratch/wrap/elsewhere" "$scratch/wrap/link/omalook-panel"
XDG_RUNTIME_DIR=$scratch/wrap/link bash "$w" start test three -- true 2>/dev/null
[[ $? == 78 ]] || fail "run-detached: a job folder that is a link was not refused with 78"

# a job's files, left as a panel that was reloaded leaves them: seed_job RUNDIR finished|interrupted|old
seed_job() {
  local jd=$1/omalook-panel
  mkdir -p "$jd" && chmod 700 "$jd"
  jq -nc --argjson t "$(date +%s)" '{id: "seed", kind: "extraOff", arg: "floating", label: "omalook extras off floating", argv: ["omalook", "extras", "off", "floating"], startedAt: $t, pid: 2147483646}' >"$jd/job.json"
  case $2 in
    interrupted) printf 'partial output\n' >"$jd/job.log" ;;
    *) printf 'stub omalook: extras off floating\nfinished while the panel was gone\n' >"$jd/job.log"; echo "0 seed" >"$jd/job.exit" ;;
  esac
  # a result that is not fresh: any panel may clean it (the one that launched it would have reported it by now)
  case $2 in old) touch -d '11 minutes ago' "$jd/job.exit" ;; finished) touch -d '1 minute ago' "$jd/job.exit" ;; esac
}

# a job that ends between poll's two checks (exit status, then is the wrapper alive) is done, never interrupted
wd start test late -- bash -c 'sleep 0.4; echo late'
[[ $(OMALOOK_TEST_POLL_DELAY=1.5 wd poll | jq -r '.state + " " + (.code | tostring)') == "done 0" ]] || fail "run-detached: a job that ended during poll was not read as done"
wd clean
# the two refusals of start say which one it was
wd start test a -- sleep 1 && { wd start test b -- true 2>&1 | grep -q 'job is running already' || fail "run-detached: the refusal of a running job has another message"; }
for _ in $(seq 30); do [[ $(wd poll | jq -r .state) == running ]] || break; sleep 0.1; done
wd clean

# a job.json that is not JSON is no job, and does not stop the next one
printf '{"id": ' >"$wrun/omalook-panel/job.json"
[[ $(wd poll) == '{"state":"none"}' && ! -e $wrun/omalook-panel/job.json ]] || fail "run-detached: a broken job.json was not read as none and removed"

# four starts at once: one wins, three get 75, and job.json is the winner's, whole, and read as running. Five trials, each against
# a fresh folder, a dead job and a finished one (trials run side by side, in folders of their own).
race_trial() { # race_trial N fresh|dead|finished
  local rd=$scratch/wrap/race-$1 i winner=0 won=0 busy=0 rc
  mkdir -p "$rd"
  case $2 in
    dead) seed_job "$rd" interrupted ;;
    finished) seed_job "$rd" finished ;;
  esac
  for i in 1 2 3 4; do (XDG_RUNTIME_DIR=$rd bash "$w" start "t$i" x -- sleep 2 2>/dev/null; echo $? >"$rd/rc$i") & done
  wait
  for i in 1 2 3 4; do
    rc=$(<"$rd/rc$i")
    if [[ $rc == 0 ]]; then won=$((won + 1)); winner=$i; elif [[ $rc == 75 ]]; then busy=$((busy + 1)); fi
  done
  [[ $won == 1 && $busy == 3 ]] || { echo "FAIL: run-detached race $1 ($2): $won starts won and $busy were refused"; return; }
  local job
  job=$(jq -c . "$rd/omalook-panel/job.json" 2>/dev/null) || { echo "FAIL: run-detached race $1 ($2): job.json is not JSON"; return; }
  [[ $(jq -r .kind <<<"$job") == "t$winner" ]] || echo "FAIL: run-detached race $1 ($2): job.json is not the winner's: $job"
  [[ $(XDG_RUNTIME_DIR=$rd bash "$w" poll | jq -r '.state + " " + .job.kind') == "running t$winner" ]] || echo "FAIL: run-detached race $1 ($2): poll did not say running"
  [[ -z $(find "$rd/omalook-panel" -name 'claim.*' -o -name 'run.*') ]] || echo "FAIL: run-detached race $1 ($2): temp files were left"
}
for n in 1 2 3 4 5; do
  case $n in 1 | 2) kind=fresh ;; 3 | 4) kind=dead ;; *) kind=finished ;; esac
  race_trial "$n" "$kind" >"$scratch/wrap/race-$n.out" &
done
wait
cat "$scratch/wrap/"race-?.out | grep -q FAIL && { cat "$scratch/wrap/"race-?.out; failed=1; }

fix=$scratch/fixtures
mkdir -p "$fix"
run_scenario() { # run_scenario NAME STATUS-FIXTURE [bin|nobin] [exit code]
  local name=$1 fixture=$2 bin=${3:-bin} code=${4:-}
  # PANEL_ONLY="name name": run only these scenarios (while working on one)
  [[ -z ${PANEL_ONLY:-} || " $PANEL_ONLY " == *" $name "* ]] || return 0
  local home=$scratch/home-$name state=$scratch/state-$name log=$scratch/$name.log path
  local avail_file=available.json fixpath=$here/fixtures/$fixture viewport=
  [[ $fixture != /* ]] || fixpath=$fixture
  [[ $name != scroll9 ]] || viewport=460
  if [[ $name == one ]]; then avail_file=available-one.json; fi
  local run=$scratch/run-$name
  mkdir -p "$state" "$home/.local/state/omarchy" "$run"
  case $name in finished | interrupted | old) seed_job "$run" "$name" ;; esac
  mkdir -p "$home/.local/state/omarchy/current/theme"
  cp "$here/fixtures/theme/colors.toml" "$home/.local/state/omarchy/current/theme/colors.toml"
  cp "$fixpath" "$state/status.json"
  cp "$here/fixtures/dressed.json" "$here/fixtures/accent.json" "$state/"
  cp "$here/fixtures/$avail_file" "$state/available.json"
  # The theme tiles' pictures. A theme's picture is loaded only from the folders themes live in (here $home/.config/omarchy/themes):
  # a real picture there for windows-frost and for zen, a path that is not a file for windows-sleighride, and for `mine` a real
  # picture that is outside those folders, which must not be loaded.
  mkdir -p "$home/.config/omarchy/themes/frost" "$home/.config/omarchy/themes/zen"
  cp "$fix/preview.png" "$home/.config/omarchy/themes/frost/preview.png"
  cp "$fix/preview.png" "$home/.config/omarchy/themes/zen/preview.png"
  jq --arg p "$home/.config/omarchy/themes/frost/preview.png" --arg m "$home/.config/omarchy/themes/sleighride/preview.png" 'to_entries | map(.value + (if .key == 0 then {preview: $p} elif .key == 1 then {preview: $m} else {palette: null} end)) ' "$state/dressed.json" >"$state/dressed.new" && mv "$state/dressed.new" "$state/dressed.json"
  jq --arg p "$home/.config/omarchy/themes/zen/preview.png" --arg o "$fix/preview.png" 'map(if .name == "zen" then .preview = $p elif .name == "mine" then .preview = $o else . end)' "$state/available.json" >"$state/available.new" && mv "$state/available.new" "$state/available.json"
  # a longer list (themes30) and none at all (themes0)
  if [[ $name == themes30 ]]; then
    jq '. as $all | $all + [range(0; 24) as $i | ($all[2] | .name = ("extra-" + ($i | tostring)) | .origin = (if $i % 3 == 0 then "user" else "omarchy" end) | .dressed = ($i % 2 == 0) | .dressedAs = (if $i % 2 == 0 then "windows-extra-\($i)" else null end) | .active = false)]' "$state/available.json" >"$state/available.new" && mv "$state/available.new" "$state/available.json"
  elif [[ $name == themes0 ]]; then
    echo '[]' >"$state/available.json"; echo '[]' >"$state/dressed.json"
  fi
  # the panel's own theme: dark, or light for the scenarios that end in -light
  [[ $name != *-light ]] || cp "$here/fixtures/theme-light/colors.toml" "$home/.local/state/omarchy/current/theme/colors.toml"
  [[ -z $code ]] || echo "$code" >"$state/exit"
  [[ $name != slow ]] || echo 2 >"$state/slow"
  [[ $name != busy && $name != accent-busy* ]] || echo 2 >"$state/hold"
  [[ $name != keys ]] || echo 1 >"$state/hold"
  local job_timeout=
  [[ $name != timeout ]] || job_timeout=1
  if [[ $bin == bin ]]; then path=$here/bin:/usr/bin:/bin; else path=/usr/bin:/bin; fi
  # No display of any kind: the card is drawn offscreen with the software renderer.
  (cd "$scratch" && env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u HYPRLAND_INSTANCE_SIGNATURE \
    HOME="$home" XDG_RUNTIME_DIR="$run" OMALOOK_JOB_TIMEOUT="$job_timeout" XDG_STATE_HOME="$home/.local/state" XDG_CONFIG_HOME="$home/.config" OMARCHY_PATH="$omarchy" PATH="$path" \
    PANEL_STATE="$state" PANEL_SCENARIO="$name" PANEL_OUT="$out" PANEL_VIEWPORT="$viewport" \
    QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= QT_STYLE_OVERRIDE= \
    timeout 90 quickshell -p "$cfg" --no-color >"$log" 2>&1 </dev/null)
  local rc=$?
  [[ -z $out ]] || cp "$log" "$out/$name.log"
  grep '^ *TEST FAIL' "$log" | sed 's/^ *//' | while read -r line; do echo "FAIL: panel $name: $line"; done
  grep -q 'TEST FAIL' "$log" && failed=1
  grep -q 'TEST DONE 0' "$log" || { fail "panel $name: the scenario did not finish (exit $rc)"; sed 's/^/    /' "$log" | tail -25; }
  # QML warnings of our own files (an unknown property, a failed binding) are failures too
  if grep -E 'WARN|ERROR' "$log" | grep -F "$root/plugin" | grep -vE 'FolderListModel|libEGL' >"$scratch/warn"; [[ -s $scratch/warn ]]; then
    fail "panel $name: QML warnings: $(head -5 "$scratch/warn")"
  fi
  # the job folder is private, and nothing is left in it when a scenario ends (the panel cleans up what it reported)
  if [[ -d $run/omalook-panel ]]; then
    [[ $(stat -c %a "$run/omalook-panel") == 700 ]] || fail "panel $name: the job folder is not 0700"
    [[ -z $(find "$run/omalook-panel" -mindepth 1) ]] || fail "panel $name: job files were left: $(find "$run/omalook-panel" -mindepth 1 | tr '\n' ' ')"
  fi
  PANEL_LAST_STATE=$state
}

# the looks beyond Windows and macOS: invented ones (fixtures/scale.looks.json), 1, 4 and 9 of them, one with a screenshot made here
python3 -I - "$fix/preview.png" <<'PY'
import struct, sys, zlib
w, h = 320, 200
rows = b"".join(b"\x00" + b"".join(bytes((40 + x * 200 // w, 120, 220 - y * 160 // h)) for x in range(w)) for y in range(h))
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
PY
for spec in "scale1:harbor" "scale4:harbor orchard glass ghost" "scale9:harbor orchard paper glass plain ghost snap nopic bare" "scroll9:harbor orchard paper glass plain ghost snap nopic bare"; do
  read -ra words <<<"${spec#*:}"
  jq --arg p "$fix/preview.png" --arg m "$fix/missing.png" --argjson names "$(printf '%s\n' "${words[@]}" | jq -R . | jq -sc .)" --slurpfile all "$here/fixtures/scale.looks.json" '
    .look = "harbor" | .activeTheme = "harbor" | .activeThemeInfo = {dressed: false, look: null, source: null, sourceInstalled: null}
    | .looks = [$names[] as $n | $all[0][] | select(.name == $n) | (.. | strings) |= (sub("__PREVIEW__"; $p) | sub("__MISSING__"; $m))]' \
    "$here/fixtures/windows.status.json" >"$fix/${spec%%:*}.status.json"
done

# a look that cannot dress themes: only its own two tiles
jq '(.looks[] | select(.name == "windows") | .dress) = false' "$here/fixtures/windows.status.json" >"$fix/nodress.status.json"
run_scenario windows windows.status.json
state=${PANEL_LAST_STATE:-}
[[ -z $state ]] || [[ ! -e $scratch/pwned && ! -e $scratch/home-windows/pwned && ! -e pwned ]] || fail "panel: a theme name was run by a shell"
[[ -z $state || $(wc -l <"$state/calls.jsonl") -ge 15 ]] || fail "panel: too few commands were recorded"
run_scenario macos macos.status.json
run_scenario nodress "$fix/nodress.status.json"
for name in colours colours-light accent accent-light accent-busy accent-busy-light themes themes-light themes30 themes0; do run_scenario "$name" windows.status.json; done
run_scenario fail windows.status.json bin 3
run_scenario nobin windows.status.json nobin
run_scenario slow windows.status.json
run_scenario one windows.status.json
run_scenario stock stock.status.json
run_scenario busy windows.status.json
run_scenario keys windows.status.json
run_scenario detach windows.status.json
run_scenario twomodels windows.status.json
run_scenario timeout windows.status.json
run_scenario finished windows.status.json
run_scenario interrupted windows.status.json
run_scenario old windows.status.json
run_scenario reread windows.status.json
for name in scale1 scale4 scale9 scroll9; do run_scenario "$name" "$fix/$name.status.json"; done

# a picture of a card with a menu open comes in two files: the card and the menu (NAME.menu-X-Y.png); put them together when we can
if [[ -n $out ]] && command -v magick >/dev/null; then
  for menu in "$out"/*.menu-*-*.png; do
    [[ -e $menu ]] || continue
    base=${menu%.menu-*}
    pos=${menu##*.menu-}; pos=${pos%.png}
    magick "$base.png" "$menu" -geometry "+${pos%-*}+${pos#*-}" -composite "$base.png" && rm -f "$menu"
  done
fi

# every string the panel uses is in en.json, and every string in en.json is used
used=$(grep -rhoE 'strings\.tn?\("[a-zA-Z.]+"' "$root"/plugin/*.qml | sed -E 's/.*\("//; s/"$//' | sort -u)
used+=$'\n'$(grep -rhoE '"(error|activity)\.[a-zA-Z]+"' "$root"/plugin/*.qml | tr -d '"' | sort -u)
used+=$'\n'$(grep -oE '"(activity|error)\.[a-zA-Z]*' "$root"/plugin/*.qml | sed 's/.*"//' | sort -u)
for kind in look extraOn extraOff dressAll refreshStale redress use remove install accent accentWallpaper accentReset; do used+=$'\n'"activity.$kind"; done
for k in error.dress error.available error.accent; do used+=$'\n'"$k"; done
used=$(echo "$used" | sed '/^$/d' | sort -u)
have=$(jq -r 'keys[]' "$root/plugin/i18n/en.json" | sort -u)
missing=$(comm -23 <(echo "$used") <(echo "$have") | grep -v '^activity\.$' | grep -v '^error\.$' || true)
[[ -z $missing ]] || fail "panel: strings used but not in i18n/en.json: $(echo "$missing" | tr '\n' ' ')"
unused=$(comm -13 <(echo "$used") <(echo "$have") || true)
[[ -z $unused ]] || fail "panel: strings in i18n/en.json that nothing uses: $(echo "$unused" | tr '\n' ' ')"
# the manifest and the catalogue are JSON, the manifest is the plugin the installer expects
jq -e '.id == "io.github.bmaltais.omalook-panel" and .entryPoints.barWidget == "Panel.qml" and (.kinds | index("bar-widget"))' "$root/plugin/manifest.json" >/dev/null || fail "panel: manifest.json"
for f in "$root"/plugin/i18n/*.json; do jq -e 'type == "object"' "$f" >/dev/null || fail "panel: $f is not a JSON object"; done

((failed == 0)) && echo "panel tests: ok"
exit "$failed"
