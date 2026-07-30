#!/bin/sh

. ./gf-install-utils.sh
. ./gf-install-zen-browser.sh
. ./gf-install-waybar.sh
. ./gf-install-matugen.sh
. ./gf-install-stow.sh

. ./gf-install-cpp-devtools.sh
. ./gf-install-editor.sh

# --no-folding forces stow to create real directories and symlink only leaf
# files. Without it stow symlinks whole directories, and herdr would then
# write its logs, sockets and session.json straight into this repo.
#
# Trade-off: a newly added file in .config/ needs a re-run of stow to appear.
# Re-running is idempotent.
stow --no-folding -t ~/.config .config
