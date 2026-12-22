#!/bin/bash
# Puts `omalook` on your PATH: a symlink ~/.local/bin/omalook -> this folder's omalook. Nothing else.
#   ./install.sh              make the link (safe to run again; it follows a moved checkout)
#   ./install.sh --uninstall  remove the link, only when it is ours
# A file or a link of that name that is not ours is somebody's own: it is refused and left alone.
set -eu

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bin=${XDG_BIN_HOME:-$HOME/.local/bin}
link=$bin/omalook
target=$here/omalook

# Ours: a link to an executable called omalook in a folder that has omalook's own scripts/pin next to it.
is_ours() {
  [[ -L $link ]] || return 1
  local to
  to=$(readlink -f "$link" 2>/dev/null) || return 1
  [[ $(basename "$to") == omalook && -f $(dirname "$to")/scripts/pin && -d $(dirname "$to")/looks ]]
}

case ${1:-} in
  "")
    if [[ -e $link || -L $link ]] && ! is_ours; then
      echo "install: $link exists and is not an omalook link; not touching it." >&2
      echo "install: move or remove it, then run this again." >&2
      exit 1
    fi
    mkdir -p "$bin"
    ln -sfn "$target" "$link"
    echo "omalook is at $link -> $target"
    case ":$PATH:" in
      *":$bin:"*) ;;
      *) echo "install: $bin is not on your PATH; add it (Omarchy's default shell setup does), or run $target" >&2 ;;
    esac
    ;;
  --uninstall)
    if [[ ! -e $link && ! -L $link ]]; then
      echo "uninstall: $link is not there."
    elif is_ours; then
      rm -f "$link"
      echo "removed $link (the omalook folder and its state stay)"
    else
      echo "uninstall: $link is not an omalook link; not touching it." >&2
      exit 1
    fi
    ;;
  *)
    echo "usage: install.sh [--uninstall]" >&2
    exit 1
    ;;
esac
