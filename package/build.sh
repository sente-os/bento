#!/bin/bash
NAME=bento VERSION=0.1 REVISION=61
SUMMARY="Bento, which installs apps and tools from your repositories"
DESCRIPTION="Finds what the configured repositories offer as you type, and \
installs or uninstalls it with what it needs, as pkgman does: in the \
background, one change at a time, while you browse."
LICENSE="MIT" COPYRIGHT="2026 Sente"
HOMEPAGE="https://getsente.io"
. "$(dirname "$0")/../lib.sh"

# Run on Haiku from sente-os/packages, which has lib.sh: this folder is its
# packages/bento, and this repository its src/bento.
ocaml_libraries
opam exec -- dune build --profile release bin/bento.exe \
	bin/system_check.exe > "$WORK/build.log" 2>&1
APP=$STAGE$PREFIX/apps/Bento
mkdir -p "$(dirname "$APP")"
cp _build/default/bin/bento.exe "$APP"
chmod 755 "$APP"
rc -o "$WORK/Bento.rsrc" "$REPO/packages/bento/Bento.rdef" \
	"$REPO/packages/bento/Icon.rdef"
xres -o "$APP" "$WORK/Bento.rsrc"
mimeset -f "$APP"

MENU=$STAGE$PREFIX/data/deskbar/menu/Applications
mkdir -p "$MENU"
ln -s ../../../../apps/Bento "$MENU/Bento"
# What a start and a network coming up run of it (bento.launch).
mkdir -p "$STAGE$PREFIX/data/user_launch" "$STAGE$PREFIX/data/Bento"
cp _build/default/bin/system_check.exe "$STAGE$PREFIX/data/Bento/system_check"
chmod 755 "$STAGE$PREFIX/data/Bento/system_check"
# Behind the name on air/OS's page.
cp "$REPO/packages/bento/airos.jpg" "$STAGE$PREFIX/data/Bento/"
cp "$REPO/packages/bento/bento.launch" "$STAGE$PREFIX/data/user_launch/bento"
create_package lib:libcurl
