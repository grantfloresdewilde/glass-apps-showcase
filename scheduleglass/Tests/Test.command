#!/bin/zsh
set -eu
cd "${0:A:h:h}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
out=${1:-$tmp}
mkdir -p "$out"
swiftc -parse-as-library -D WIDGET_TEST -module-cache-path "${TMPDIR:-/tmp}/ScheduleglassModules" Source/{Week,Grid,Glass,Model,Panel,Wallpaper}.swift Native/WeekWidget.swift Tests/Tests.swift -o "$tmp/Test"
TZ=America/New_York "$tmp/Test" "$out"
