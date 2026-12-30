# Scheduleglass · rolling seven-day calendar

An EventKit-backed desktop schedule app and native large/extra-large WidgetKit extension adapted from the Scheduleglass 1.0 source. This showcase defaults to fictional events with no access to the Mac's calendar.

## What the design does

- Rolling seven days starting today, with browsing to prior and subsequent weeks.
- Calendar-day arithmetic (not fixed 24-hour increments), local timezone, all-day events, and event clipping at midnight.
- Allocates parallel layout lanes to overlapping events and merges adjacent busy intervals for availability estimates.
- Live-read architecture filters canceled and personally declined events and respects free/busy flags. It does not create, edit or delete events.
- Widget snapshots strip links, location and calendar/account labels; titles remain visible in the widget. The snapshot has refresh/expiry logic and restricted local file permissions.

## Build and run
```sh
cd scheduleglass
zsh Build.command
open ScheduleglassShowcase.app
```

Apple silicon, macOS 15+, Command Line Tools with macOS SDK and graphical login are required. Build creates a distinct ad hoc-signed showcase bundle; it is not notarized or distributed as a binary. Move any earlier showcase bundle aside before rebuilding. The fictional calendar appears without granting calendar access. Click a day in the panel for its agenda and the date arrows to move between weeks.

## Source layout

| File | Responsibility |
| --- | --- |
| `Source/Week.swift` | Date model, event overlap lanes, availability, reduced snapshot |
| `Source/Model.swift` | Demo calendar or opt-in EventKit access, selection and refresh |
| `Source/Grid.swift`, `Source/Panel.swift` | Seven-day grid and per-day agenda |
| `Source/Glass.swift`, `Source/Wallpaper.swift` | Panel appearance and local accent sampling |
| `Native/WeekWidget.swift` | WidgetKit timeline and compact schedule layouts |

Live calendar access is intentionally off in the public source. If you want to experiment privately, set `showcaseUseLiveCalendar = true` in `Source/Week.swift`, rebuild and explicitly grant Full Access to Calendars (macOS requires this for reads). The source has no editing/deletion methods. It reads the calendars selected in its settings; revoke permission in macOS System Settings. Real titles and times would be displayed locally and may remain temporarily in previous widget redraws. Never publish real events, snapshots or calendar identifiers. Notion database-linked tasks do not automatically become EventKit events.

## Tests

```sh
zsh Tests/Test.command
```

The native test harness includes synthetic rolling days, DST dates, overlap lanes, midnight crossing, adjacent availability, all-day handling, snapshot privacy, expiry and 12 panel/widget renders. To keep the synthetic renderings in a directory, run `zsh Tests/Test.command ./demo-renders` and inspect the local output before publication. Tests do not request calendar access. These tests are reproducible on macOS; they have not been run for the sanitized Linux-prepared showcase and no native pass is claimed.
