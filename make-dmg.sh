#!/bin/sh
# Builds PointerSwap.dmg: the app plus an Applications shortcut to drag it onto.
set -e
cd "$(dirname "$0")"
./build.sh
stage=$(mktemp -d)
cp -R "PointerSwap.app" "$stage/"
ln -s /Applications "$stage/Applications"
rm -f PointerSwap.dmg
hdiutil create -volname "PointerSwap" -srcfolder "$stage" -fs HFS+ -format UDZO PointerSwap.dmg
rm -rf "$stage"
echo "Built $(pwd)/PointerSwap.dmg"
