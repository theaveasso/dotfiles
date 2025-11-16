#!/bin/sh

sudo pacman -Syu --noconfirm

echo "Installing Neovim Editor..."
sudo pacman -S --needed --noconfirm nvim
sudo pacman -S --needed --noconfirm ttf-jetbrains-mono-nerd
sudo pacman -S --needed --noconfirm repgrep

NVIM_DIR="$HOME/.dotfiles/.config/nvim"
if [ ! -d "$NVIM_DIR" ]; then
	git clone https://github.com/NvChad/starter $NVIM_DIR
fi

echo "Installing Zed Editor..."
curl -f https://zed.dev/install.sh | sh
