#!/bin/sh
# Gets the XeniOS source Xenalloy is built with, at the commit in XENIOS_COMMIT, into work/XeniOS,
# and the shader compiler its build needs. About 2 GB.
set -e
D=$(cd "$(dirname "$0")" && pwd); C=$(cat "$D/XENIOS_COMMIT"); S=$D/work/XeniOS
mkdir -p "$S"; cd "$S"
[ -d .git ] || { git init -q; git remote add origin https://github.com/xenios-jp/XeniOS.git; }
git fetch -q --depth 1 origin "$C"
git checkout -q -f "$C"
git submodule update --init --depth 1 --jobs 8
git -C third_party/wxWidgets submodule update --init --depth 1 --jobs 8  # XeniOS's project files need it
python3 xenia-build.py slang
# XeniOS's project files read this repository, at the commit its own build script names. The other
# data files (game lists, controller names) are the emulator's and only have to be there.
P=build/data_repos/game-patches
mkdir -p "$P" build/data_repos/x360db build/data_repos/SDL_GameControllerDB build/data_repos/game-compatibility
[ -d "$P/.git" ] || git -C "$P" init -q
git -C "$P" fetch -q --depth 1 https://github.com/xenios-jp/game-patches.git \
  "$(sed -n 's/.*"commit": "\([0-9a-f]*\)".*/\1/p' xenia-build.py | head -1)"
git -C "$P" checkout -q -f FETCH_HEAD
touch build/data_repos/SDL_GameControllerDB/gamecontrollerdb.txt
for f in x360db/games.json game-compatibility/master.json game-compatibility/compatibility_data.json; do echo '[]' > "build/data_repos/$f"; done
echo "XeniOS $C is in $S"
