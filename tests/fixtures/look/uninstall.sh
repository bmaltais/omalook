#!/bin/bash
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
"$here/extras" off alpha beta gamma
rm -rf "$HOME/.config/omarchy/themes/@NAME@" "$HOME/.config/omarchy/themes/@NAME@-light"
echo "@NAME@ uninstall" >>"$HOME/calls"
