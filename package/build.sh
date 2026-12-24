#!/bin/bash
NAME=bento VERSION=0.3.6 REVISION=1
SUMMARY="A software centre"
DESCRIPTION="Bento is a single place to find and manage your apps on Haiku. \
Explore by category or search across your repositories, and keep everything \
up to date."
LICENSE="MIT" COPYRIGHT="2026 Sente"
HOMEPAGE="https://github.com/sente-os/bento https://getsente.io"
. "$(dirname "$0")/../lib.sh"

# Run from sente-os/packages, which has lib.sh: this folder is its
# packages/bento, and this repository its src/bento.
ocaml_program bin/bento.exe apps/Bento Bento.rdef Icon.rdef

deskbar_menu Bento
mkdir -p "$STAGE$PREFIX/data/Bento"
cp "$REPO/packages/bento/background.jpg" "$STAGE$PREFIX/data/Bento/"
# On air/OS, its own updates: what a start and a network coming up run of them
# (bento.launch). The same header tells the compiler.
if [ -e /boot/system/develop/headers/private/system/airos_boot_control.h ]; then
	echo "bento: built for air/OS, with its updates"
	mkdir -p "$STAGE$PREFIX/data/user_launch"
	ocaml_program bin/system_check.exe data/Bento/system_check
	cp "$REPO/packages/bento/bento.launch" "$STAGE$PREFIX/data/user_launch/bento"
else
	echo "bento: built for Haiku, without air/OS's updates"
fi
# It installs through Package Kit's private classes, whose layout is the
# system's it is built against: an older one refuses it.
create_package "haiku >= $(cat $PREFIX/lib/haiku_version)"
