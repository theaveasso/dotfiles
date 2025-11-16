#!/bin/sh

sudo pacman -Syu --noconfirm

sudo pacman -S --needed --noconfirm base-devel
sudo pacman -S --needed --noconfirm gcc clang
sudo pacman -S --needed --noconfirm cmake meson ninja 

VCPKG_DIR="$HOME/vcpkg"

if [ ! -d "$VCPKG_DIR" ]; then
	git clone https://github.com/microsoft/vcpkg "$VCPKG_DIR"
fi

"$VCPKG_DIR/bootstrap-vcpkg.sh"
