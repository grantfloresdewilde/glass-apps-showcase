# Taskglass · task dashboard

A SwiftUI desktop panel and native WidgetKit extension adapted from the Taskglass 2.0.1 personal project. In this public example, your first launch displays three fictional tasks with relative due dates. The test fixture contains fixed fictional dates for repeatability.

## What the design does

- All, Today and Project filters; undated work sorts after dated tasks.
- Distinguishes timed deadlines and all-day dates; deduplicates by record identity.
- Uses Keychain for the workspace integration token after a successful query. The widget never receives it.
- With live integration configured, pagination, error states, cached partial refresh and status update verification are handled by the host application. Widget completion deep links resolve against the current list and require explicit confirmation; the host re-reads the record and validates the source/status/title before PATCH. No real write is available in the offline demo.
- Uses a native glass panel with local wallpaper-dependent accents and small, medium and large WidgetKit layouts.

## Build and run
```sh
cd taskglass
zsh Build.command
open TaskglassShowcase.app
```
Run from the repository root. Apple silicon, macOS 15+, command line tools with the macOS SDK, and a graphical login are required. The locally ad hoc-signed build does not replace an already installed Taskglass. Move any earlier `TaskglassShowcase.app` aside before rebuilding. If a built-in widget does not appear in Edit Widgets, first finish launching the showcase, then check widget registration. The panel does not depend on widget registration.

The default `showcaseLiveEnabled = false` in `Source/Notion.swift` means no real Keychain token is read and no Notion connection is attempted. Checkoffs and real task links are disabled. Settings displays demo status.

## Source layout

| File | Responsibility |
| --- | --- |
| `Source/Notion.swift` | Source schema, typed tasks, date ordering, pagination, Keychain and update confirmation |
| `Source/Model.swift` | Demo data, filtering, state, cache and refresh |
| `Source/WidgetBridge.swift` | Widget snapshot and guarded URL actions |
| `Source/WidgetData.swift` | Codable snapshots and validated URL routes |
| `Source/Widget.swift`, `Source/Wallpaper.swift` | Panel appearance, accessible controls, local accent sampling |
| `Native/Tasks.swift` | WidgetKit timeline and layouts |

## Optional local integration development

The original API architecture is included for code review; this example intentionally uses placeholder source and owner UUIDs. To test against your own sandbox only, edit those values locally for your own authorized databases with the appropriate field names and status values, use your own board URL, then change `showcaseLiveEnabled` to true and rebuild. IDs are validated before enabling integration. Do not commit real IDs, tokens or changed configuration. Prefer a workspace-approved limited-scope internal integration rather than a broad personal token; enter it in the secure settings field, never the source. Use dummy tasks to validate reads and completion behavior. Live API compatibility has not been verified for this public source snapshot.

The widget snapshot includes task titles, deadlines, categories and identifiers; a real live configuration makes them visible locally. It includes no token; the cached files are permission-restricted. The demo replaces existing personal config/cache namespaces with showcase-specific ones. Quit and remove the showcase app and its own local caches to uninstall.

## Tests

```sh
zsh Tests/Test.command
```

Fixtures exercise local deadline/order/dedup logic, three source schemas, mock pagination and transport confirmation, wallpaper sampling, hide/show state, link rejection and native rendering. The network-path test substitutes an in-memory URL protocol rather than contacting the service. Render tests use three synthetic tasks from `Snapshot.json`. These native tests are provided for reproducibility but were not executed during Linux preparation of the sanitized showcase; no native build/test pass is claimed.
