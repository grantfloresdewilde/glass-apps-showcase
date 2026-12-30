#!/bin/zsh
set -eu
cd "${0:A:h}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/TaskglassShowcase.app"
ext="$app/Contents/PlugIns/TaskglassWidget.appex"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$ext/Contents/MacOS" "$work/AppIcon.iconset"
cp -X Native/Host.plist "$app/Contents/Info.plist"
cp -X Native/Info.plist "$ext/Contents/Info.plist"
cp Source/Icon.swift.txt "$work/Icon.swift"
export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/TaskglassModules"
swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" "$work/Icon.swift" "$work/AppIcon.iconset" "$app/Contents/Resources/Taskglass.icns"
opts=(-parse-as-library -module-cache-path "$CLANG_MODULE_CACHE_PATH" -target arm64-apple-macosx15.0)
# Launch through Foundation's XPC bootstrap. Keep Swift @main for WidgetKit.
swiftc "${opts[@]}" -application-extension -Xlinker -e -Xlinker _NSExtensionMain -D WIDGET_EXTENSION Source/{Notion,WidgetData}.swift Native/Tasks.swift -o "$ext/Contents/MacOS/TaskglassWidget"
nm -g "$ext/Contents/MacOS/TaskglassWidget" | grep -q ' U _NSExtensionMain$'
swiftc "${opts[@]}" Source/*.swift -o "$app/Contents/MacOS/Taskglass"
identity=${TASKGLASS_SIGN_IDENTITY:--}
codesign --force --sign "$identity" --entitlements Native/Widget.entitlements --identifier local.glassshowcase.Taskglass.Widget "$ext"
codesign --force --sign "$identity" --identifier local.glassshowcase.Taskglass "$app"
codesign --verify --strict --deep "$app"
[[ ! -e TaskglassShowcase.app ]] || { echo "Move the previous showcase build out of this folder first."; exit 1; }
ditto --noextattr --norsrc "$app" TaskglassShowcase.app
codesign --verify --deep TaskglassShowcase.app
