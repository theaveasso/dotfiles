#!/bin/sh

. ./gf-install-utils.sh
. ./gf-install-brave-browser.sh
. ./gf-install-waybar.sh
. ./gf-install-matugen.sh
. ./gf-install-stow.sh

. ./gf-install-cpp-devtools.sh
. ./gf-install-nvim.sh

stow -t ~/.config .config
