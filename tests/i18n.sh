#!/bin/bash
# The panel's words: every string the plugin asks for is in plugin/i18n/en.json, and every string in en.json is asked for.
# Three keys are built at run time, so their parts are read from where they are made:
#   activity.KIND   KIND is the first argument of each act(...) in Model.qml
#   error.*         readError = "error.X" in Model.qml, shown with strings.t(readError)
#   a plural        strings.tn("key", n) reads "key" as an object with one and other
# A key built any other way cannot be checked, so it fails here: write the key out.
set -u
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
plugin=$root/plugin
catalogue=$plugin/i18n/en.json
failed=0
fail() { echo "FAIL: i18n: $*"; failed=1; }

jq -e 'type == "object"' "$catalogue" >/dev/null || { echo "FAIL: i18n: $catalogue is not a JSON object"; exit 1; }

# keys written out in a call
used=$(grep -hoE 'strings\.tn?\("[A-Za-z0-9.]*[A-Za-z0-9]"' "$plugin"/*.qml | sed -E 's/.*\("//; s/"$//')
# calls that build their key: only the two known ones
others=$(grep -hnE 'strings\.tn?\(' "$plugin"/*.qml | grep -vE 'strings\.tn?\("[A-Za-z0-9.]*[A-Za-z0-9]"' | grep -vF 'strings.t("activity." + activity.kind)' | grep -vF 'strings.t(root.model.readError)' || true)
[[ -z $others ]] || fail "a string key is built where this check cannot see it: $others"
# activity.KIND
kinds=$(grep -hE '\bact\(' "$plugin/Model.qml" | grep -v 'function act' | sed -E 's/.*\bact\(([^)]*)\).*/\1/' | cut -d, -f1 | grep -oE '"[A-Za-z]+"' | tr -d '"')
used+=$'\n'$(for k in $kinds; do echo "activity.$k"; done)
# error.X
used+=$'\n'$(grep -hoE 'readError = "error\.[A-Za-z]+"' "$plugin/Model.qml" | sed -E 's/.*"(error\.[A-Za-z]+)"/\1/')
used=$(sed '/^$/d' <<<"$used" | sort -u)
have=$(jq -r 'keys[]' "$catalogue" | sort -u)

missing=$(comm -23 <(echo "$used") <(echo "$have"))
[[ -z $missing ]] || fail "used but not in en.json: $(echo "$missing" | tr '\n' ' ')"
unused=$(comm -13 <(echo "$used") <(echo "$have"))
[[ -z $unused ]] || fail "in en.json but nothing uses them: $(echo "$unused" | tr '\n' ' ')"
[[ -n $kinds ]] || fail "found no act(...) kinds in Model.qml (did its shape change?)"

# a plural is {one, other}; a string is not empty; no two keys say the same thing in the same words
bad=$(jq -r 'to_entries[] | select((.value | type) == "string" and (.value | length) == 0 or ((.value | type) == "object" and ((.value | keys | sort) != ["one", "other"]))) | .key' "$catalogue")
[[ -z $bad ]] || fail "empty text or a plural that is not {one, other}: $(echo "$bad" | tr '\n' ' ')"
dupes=$(jq -r '[to_entries[] | select(.value | type == "string") | {k: .key, v: .value}] | group_by(.v)[] | select(length > 1) | map(.k) | join(" = ")' "$catalogue")
[[ -z $dupes ]] || fail "keys with the same text (one fact, one place): $dupes"
# words the panel does not show to people
jargon=$(jq -r 'to_entries[] | .value |= (if type == "object" then (.one + " " + .other) else . end) | select(.value | test("\\bdress|\\bre-dress|\\bomadows\\b|\\bomatosh\\b|\\bhook\\b"; "i")) | .key' "$catalogue")
[[ -z $jargon ]] || fail "words people do not see (dress, hook, a look's repo name): $(echo "$jargon" | tr '\n' ' ')"

((failed == 0)) && echo "i18n: ok"
exit "$failed"
