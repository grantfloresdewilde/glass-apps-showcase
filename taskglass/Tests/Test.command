#!/bin/zsh
set -eu
cd "${0:A:h:h}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/TaskglassModules"
swiftc Source/Notion.swift Tests/main.swift -o "$work/units"
"$work/units"
sed '/let config = URLSessionConfiguration.ephemeral/a\
        config.protocolClasses = [Fake.self]
' Source/Notion.swift > "$work/Mock.swift"
grep -q 'Fake.self' "$work/Mock.swift"
swiftc -parse-as-library "$work/Mock.swift" Tests/Sync.swift -o "$work/transport"
"$work/transport"
# Exercise the desktop panel without touching Notion or reading credentials.
sed '/^        model.start()$/d' Source/App.swift > "$work/TestApp.swift"
if grep -q 'model.start()' "$work/TestApp.swift"; then exit 1; fi
swiftc -parse-as-library -D PANEL_TEST Source/{Model,Notion,Widget,Wallpaper,WidgetData,WidgetBridge}.swift "$work/TestApp.swift" Tests/Render.swift -o "$work/TaskglassPanelTest"
"$work/TaskglassPanelTest" > "$work/panel.log"
cat "$work/panel.log"
grep -q "PASS hide" "$work/panel.log"
swiftc -parse-as-library -D WIDGET_EXTENSION -D WIDGET_TEST Source/{Notion,WidgetData}.swift Native/Tasks.swift Tests/Native.swift -o "$work/NativeTests"
"$work/NativeTests" "$work"
