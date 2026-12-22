#!/bin/bash
# fake look installer: --files-only copies two marked theme folders, and refuses a foreign one
set -eu
[[ ${1:-} == --files-only ]] || exit 2
dest=$HOME/.config/omarchy/themes
for t in @NAME@ @NAME@-light; do
  if [[ -e $dest/$t && ! -f $dest/$t/.@NAME@ ]]; then echo "install: $dest/$t is not ours" >&2; exit 1; fi
done
for t in @NAME@ @NAME@-light; do
  mkdir -p "$dest/$t"
  echo "Installed by fake" >"$dest/$t/.@NAME@"
  if [[ $t == *-light ]]; then echo 'mode = "light"' >"$dest/$t/colors.toml"; else echo 'mode = "dark"' >"$dest/$t/colors.toml"; fi
done
echo "@NAME@ install" >>"$HOME/calls"
