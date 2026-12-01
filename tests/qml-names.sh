#!/usr/bin/env bash
# A QML property must not take the name of one Qt already has (Item, Text ...): Quickshell then fails to load the
# whole component ("Cannot override FINAL property"). V7.21 shipped one such name and the shell did not start.
# qmllint is not needed: this only looks at `property TYPE NAME:` lines.
cd "$(dirname "$0")/.." || exit 1
bad=0
names='left|right|top|bottom|data|children|parent|anchors|baseline|states|transform|resources|childrenRect'
while IFS= read -r l; do
  echo "not ok - $l"; bad=1
done < <(grep -rnE "^\s*(readonly )?property +[A-Za-z.<>]+ +($names) *:" quickshell --include=*.qml | grep -v "^quickshell/[a-z-]*/\(Fonts\|FontsPage\)\.qml")
[ "$bad" = 0 ] && echo "ok 1 - no property takes the name of a Qt property"
exit "$bad"
