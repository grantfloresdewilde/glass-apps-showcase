# Glass apps · native macOS productivity widgets

**Taskglass and Scheduleglass** are companion Swift/SwiftUI applications for a glanceable desktop workflow: upcoming tasks in one panel, the next seven days in the other. Both combine a traditional menu bar / desktop panel with WidgetKit extensions and a wallpaper-adaptive appearance.

![Illustrative preview of the two panels using fictional data](docs/preview.svg)

*Illustrative mockup, not a native screenshot. All data is fictional.*

## Projects

| Project | What it demonstrates | Source |
| --- | --- | --- |
| **Taskglass** | Paginated task API, Keychain, filtered deadlines, local snapshot, confirmation-before-completion routing | [Taskglass](taskglass/) |
| **Scheduleglass** | EventKit, rolling date windows, overlap layout, availability merging, privacy-reduced widget cache | [Scheduleglass](scheduleglass/) |

## Engineering decisions

- The foreground apps own data access. Widget extensions consume small local snapshots instead of holding credentials or connecting to remote services.
- Each app can be hidden independently; the desktop panel suspends its visible clock when hidden.
- Wallpaper thumbnail sampling chooses the color accent locally, with a neutral fallback and accessibility-aware glass treatment.
- Both showcases default to fictional data. Configuration, personal schedules, real task identifiers, private history and binary artifacts have not been included.

```mermaid
flowchart LR
    subgraph Desktop apps
      A[Mock tasks or authorized Notion API] --> B[Task model and deadline ordering]
      C[Mock events or authorized EventKit] --> D[Rolling week and interval layout]
      E[Local wallpaper sampling] --> B
      E --> D
    end
    B --> F[Taskglass panel]
    D --> G[Scheduleglass panel]
    B --> H[Minimal task snapshot]
    D --> I[Minimal schedule snapshot]
    H --> J[Taskglass WidgetKit extension]
    I --> K[Scheduleglass WidgetKit extension]
    J -->|Validated URL route| F
    K -->|Validated URL route| G
```

## Try the examples

Requires Apple silicon, macOS 15 or newer and Apple Command Line Tools providing `swiftc` and the macOS SDK. Build from each app directory with `zsh Build.command`. This produces a separate ad hoc-signed showcase bundle, without replacing any existing installed application. Use Finder or `open TaskglassShowcase.app` / `open ScheduleglassShowcase.app` to launch. No account or token is needed in demo mode. See the individual READMEs for more detail.

Run the cross-platform source/packaging checks from the repository root with `python3 tests/check_showcase.py`. On macOS, each app's `Tests/Test.command` runs native fixtures (no live cloud accounts). This public snapshot was reviewed and its shell, config, mock-data and safety checks executed on Linux; Apple native builds, native tests and live integrations have not been run for this snapshot.

The production design was adapted for a portfolio example: it is a source showcase, not a signed or notarized public release. No third-party assets are bundled; icons and appearance use Apple native frameworks. No open-source license is granted by this repository.
