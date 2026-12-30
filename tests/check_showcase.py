"""Validate the source-only demo packaging; no platform frameworks or network."""
import json
import plistlib
import re
import subprocess
import unittest
from pathlib import Path
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]


class ShowcaseChecks(unittest.TestCase):
    def read(self, path):
        return (ROOT / path).read_text(encoding="utf-8")

    def test_source_only(self):
        allowed = {".swift", ".txt", ".plist", ".entitlements", ".command", ".md", ".json", ".svg", ".py", ""}
        for f in ROOT.rglob("*"):
            if f.is_file() and not any(p in (".git", "__pycache__") for p in f.relative_to(ROOT).parts):
                self.assertIn(f.suffix, allowed, str(f))
                self.assertNotIn(f.name, {"open.json", "widget.json", ".env", "Install.command"})

    def test_fictional_task_fixture(self):
        rows = json.loads(self.read("taskglass/Snapshot.json"))
        self.assertEqual(len(rows), 3)
        self.assertEqual(len({r["id"] for r in rows}), 3)
        self.assertTrue(all(r["id"].startswith("10000000-0000-4000-8000-") for r in rows))
        self.assertEqual([r["due"] for r in rows], ["2026-12-14", "2026-12-15", None])

    def test_taskglass_offline_guards(self):
        api = self.read("taskglass/Source/Notion.swift")
        model = self.read("taskglass/Source/Model.swift")
        bridge = self.read("taskglass/Source/WidgetBridge.swift")
        self.assertIn("let showcaseLiveEnabled = false", api)
        self.assertIn("showcaseConfigured = showcaseLiveEnabled", api)
        self.assertLess(model.index("if !showcaseConfigured"), model.index("Vault.read"))
        self.assertLess(model.index("guard showcaseConfigured else {loadDemo();return}"), model.index("Notion(token:proposed)"))
        self.assertLess(model.index("guard showcaseConfigured else {return}"), model.index("Notion(token:token).complete"))
        self.assertIn("guard showcaseConfigured && model.connected", bridge)
        self.assertIn("if showcaseConfigured,let item", bridge)
        self.assertIn("alert.runModal() == .alertFirstButtonReturn", bridge)

    def test_calendar_demo_no_event_access(self):
        model = self.read("scheduleglass/Source/Model.swift")
        self.assertIn("let showcaseUseLiveCalendar = false", self.read("scheduleglass/Source/Week.swift"))
        self.assertIn("private lazy var store = EKEventStore()", model)
        self.assertLess(model.index("guard showcaseUseLiveCalendar else"), model.index("store.requestFullAccessToEvents()"))
        self.assertLess(model.index("if !showcaseUseLiveCalendar"), model.index("let list = store.calendars(for:.event)"))
        self.assertNotRegex(model, r"store\.(save|remove)\(")
        self.assertIn('item.place = ""; item.link = nil; item.source = ""', self.read("scheduleglass/Source/Week.swift"))

    def test_bundle_and_route_isolation(self):
        for app in ("taskglass", "scheduleglass"):
            ident = "local.glassshowcase." + {"taskglass":"Taskglass", "scheduleglass":"Scheduleglass"}[app]
            def plist(name):
                return plistlib.loads((ROOT / app / "Native" / name).read_bytes())
            host = plist("Host.plist")
            widget = plist("Info.plist")
            ent = plist("Widget.entitlements")
            self.assertEqual(host["CFBundleIdentifier"], ident)
            self.assertEqual(widget["CFBundleIdentifier"], ident + ".Widget")
            self.assertEqual(host["CFBundleURLTypes"][0]["CFBundleURLSchemes"], [app + "-showcase"])
            self.assertIn("/Library/Caches/" + ident + "/widget.json", str(ent))
            self.assertIn(ident + ".Widget", self.read(app + "/Build.command"))
            self.assertIn("Showcase.app", self.read(app + "/Build.command"))
            self.assertIn('scheme == "' + app + '-showcase"', self.read(app + ("/Source/WidgetData.swift" if app == "taskglass" else "/Source/App.swift")))

    def test_shell_script_syntax(self):
        for f in sorted(ROOT.rglob("*.command")):
            subprocess.run(["zsh", "-n", str(f)], check=True, capture_output=True)

    def test_preview_label_and_xml(self):
        p = ROOT / "docs" / "preview.svg"
        ElementTree.parse(p)
        self.assertIn("FICTIONAL DATA", p.read_text())

    def test_no_known_personal_identifiers(self):
        # Avoid repeating specific private IDs in this repository; allow only fixed
        # example UUID namespaces in sample source and fixtures.
        for app in ("taskglass", "scheduleglass"):
            for f in (ROOT / app).rglob("*"):
                if not f.is_file():
                    continue
                s = f.read_text(encoding="utf-8")
                self.assertNotRegex(s, r"(?i)local\.grant\.|/Users/|@engineering\.upenn\.edu|https://www\.notion\.so/[1-9a-f][0-9a-f]{31}|ntn_[a-z0-9]{20,}|secret_[a-z0-9]{20,}")
                for uid in re.findall(r"\b[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\b", s):
                    self.assertTrue(uid.startswith(("00000000-0000-0000-0000-", "10000000-0000-4000-8000-")), f"{f.name}: unexpected UUID")


if __name__ == "__main__":
    unittest.main(verbosity=2)
