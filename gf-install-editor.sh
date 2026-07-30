#!/bin/sh

sudo pacman -Syu --noconfirm

echo "Installing Neovim Editor..."
sudo pacman -S --needed --noconfirm neovim
sudo pacman -S --needed --noconfirm ttf-jetbrains-mono-nerd
sudo pacman -S --needed --noconfirm ripgrep

# No nvim config bootstrap here: .config/nvim is tracked in this repo and
# stow links it into place. Cloning a starter config would fight with it.

echo "Installing Zed Editor..."
curl -f https://zed.dev/install.sh | sh
