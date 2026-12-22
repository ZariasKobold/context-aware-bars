"""Tests for Context Aware Bars.

Run from this folder:  python -m unittest discover tests
Needs Python 3.10+ and lupa (embedded Lua 5.1, the Lua version WoW uses): pip install lupa
Loads the addon's real Lua files, secure snippets included, against tests/stubs.lua.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

from lupa import lua51

ADDON = "ContextAwareBars"
ADDON_DIR = Path(__file__).resolve().parent.parent
TOC = ADDON_DIR / f"{ADDON}_Forever.toc"
FALLBACK_TOC = ADDON_DIR / f"{ADDON}.toc"
STUBS = (Path(__file__).parent / "stubs.lua").read_text(encoding="utf-8")

# Slots of Blizzard's Action Bar 2 start at 61, Bar 1 for Cat Form at 73.
SETUP = """
Game.bindings["MULTIACTIONBAR1BUTTON1"] = { "SHIFT-1", "F5" }
Game.bindings["MULTIACTIONBAR1BUTTON2"] = { "SHIFT-2" }
Game.slots[61] = { "spell", 100 }
Game.slots[62] = { "macro", 555, "Burst" }
Game.slots[63] = { "item", 200 }
Game.slots[64] = { "flyout", 9 }
Game.macros = { "Other", "Burst" }
"""


def toc_files(toc: Path = TOC) -> list[str]:
    return [ln.strip() for ln in toc.read_text(encoding="utf-8").splitlines()
            if ln.strip() and not ln.startswith("#")]


class BarsTests(unittest.TestCase):
    def setUp(self):
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(STUBS)
        self.lua.execute(SETUP)
        self.start()

    def start(self):
        before = set(self.lua.globals().keys())
        self.f = self.lua.table()
        self.lua.globals().F = self.f
        for rel in toc_files():
            code = (ADDON_DIR / rel).read_text(encoding="utf-8")
            self.lua.eval("function(s, n) return assert(loadstring(s, '@' .. n)) end")(code, rel)(ADDON, self.f)
        self.run_lua(f'Fire("ADDON_LOADED", "{ADDON}") Fire("PLAYER_LOGIN")')
        self.created = set(self.lua.globals().keys()) - before - {"F"}

    def run_lua(self, code):
        self.lua.execute(code)

    def ev(self, expr):
        return self.lua.eval(expr)

    def turn_on(self, form, bar, on=True):
        self.run_lua(f'skipped = F:SetOn(F:GetForm("{form}"), F.BARS[{bar}], {str(on).lower()}) F:Refresh()')

    def mine(self, i, attr, bar=2):
        return self.ev(f'ContextAwareBarsBar{bar}Button{i}:GetAttribute("{attr}")')

    def showing_ours(self, bar=2, blizz="MultiBarBottomLeft"):
        """True for ours, False for Blizzard's; fails if both or neither are showing."""
        ours = self.ev(f"ContextAwareBarsBar{bar}:IsShown()")
        for i in (1, 12):
            self.assertEqual(self.ev(f"{blizz}Button{i}.alpha"), 0 if ours else 1)
            self.assertEqual(self.ev(f"{blizz}Button{i}.mouse"), not ours)
        return ours

    # The addon itself

    def test_tocs_match_and_list_real_files(self):
        self.assertEqual(TOC.read_text(encoding="utf-8"), FALLBACK_TOC.read_text(encoding="utf-8"))
        self.assertEqual(set(toc_files()), {p.name for p in ADDON_DIR.glob("*.lua")})
        self.assertIn("## Interface: 16001", TOC.read_text(encoding="utf-8"))

    def test_only_intended_globals(self):
        extra = {g for g in self.created if not re.fullmatch(r"ContextAwareBarsBar\d(Button\d+)?", g)}
        self.assertEqual(extra, {"SLASH_CONTEXTAWAREBARS1", "SLASH_CONTEXTAWAREBARS2", "SLASH_CONTEXTAWAREBARS3",
                                 "ContextAwareBars_OnCompartmentClick", "ContextAwareBarsCharDB"})

    def test_lua51_only(self):
        forbidden = re.compile(r"\b(require|dofile|loadfile|io\.\w+|os\.\w+|setfenv|getfenv|goto)\b")
        for rel in toc_files():
            for n, line in enumerate((ADDON_DIR / rel).read_text(encoding="utf-8").splitlines(), 1):
                self.assertIsNone(forbidden.search(line.split("--", 1)[0]), f"{rel}:{n}")

    # Switching

    def test_nothing_changes_until_you_ask(self):
        self.run_lua("Shift(2)")
        self.assertFalse(self.showing_ours())
        self.assertEqual(self.ev("next(Game.overrides)"), None)

    def test_a_ticked_bar_starts_as_a_copy_and_switches_in_combat(self):
        self.turn_on("cat", 2)
        self.assertEqual(self.ev("skipped"), 1)  # the flyout
        self.assertFalse(self.showing_ours())
        self.run_lua("Game.combat = true Shift(2)")
        self.assertTrue(self.showing_ours())
        self.assertEqual((self.mine(1, "type"), self.mine(1, "spell")), ("spell", 100))
        self.assertEqual((self.mine(2, "type"), self.mine(2, "macro")), ("macro", 2))
        self.assertEqual((self.mine(3, "type"), self.mine(3, "item")), ("item", "item:200"))
        self.assertIsNone(self.mine(4, "type"))
        self.assertFalse(self.showing_ours(3, "MultiBarBottomRight"))  # a bar that wasn't ticked
        self.run_lua("Shift(1)")  # Bear has nothing ticked
        self.assertFalse(self.showing_ours())

    def test_keys_follow_the_form_and_come_back(self):
        self.turn_on("cat", 2)
        self.run_lua("Game.combat = true Shift(2)")
        for key, button in (("SHIFT-1", 1), ("F5", 1), ("SHIFT-2", 2)):
            self.assertEqual(self.ev(f'Game.overrides["{key}"].target'), f"ContextAwareBarsBar2Button{button}")
        self.run_lua("Shift(0)")
        self.assertIsNone(self.ev("next(Game.overrides)"))

    def test_each_form_keeps_its_own_abilities(self):
        self.turn_on("cat", 2)
        self.turn_on("bear", 2)
        self.run_lua('F.db.forms.bear.bars[2].slots[1] = { type = "item", id = 7 } F:Refresh()')
        self.run_lua("Game.combat = true Shift(2)")
        self.assertEqual((self.mine(1, "type"), self.mine(1, "spell"), self.mine(1, "item")), ("spell", 100, None))
        self.run_lua("Shift(1)")
        self.assertEqual((self.mine(1, "type"), self.mine(1, "spell"), self.mine(1, "item")), ("item", None, "item:7"))
        self.assertEqual(self.ev("ContextAwareBarsBar2Button1.icon.texture"), "item7")

    def presses(self, i):
        return self.mine(i, "type"), self.mine(i, "spell"), self.mine(i, "macrotext")

    def test_pressing_your_current_form_leaves_it(self):
        # A real druid's layout: Dire Bear, Cat, Travel on Shift-1 to 3, and Prowl (rank 2).
        self.run_lua("""Game.forms = { { "bear", 9634 }, { "cat", 768 }, { "travel", 783 } }
            for i, id in ipairs({ 9634, 768, 783, 6783 }) do Game.slots[60 + i] = { "spell", id } end F:Refresh()""")
        for form in ("bear", "cat", "travel"):
            self.turn_on(form, 2)
        self.run_lua("Game.combat = true")
        for state in (1, 2, 3):
            self.run_lua(f"Shift({state})")
            for i, spell in ((1, 9634), (2, 768), (3, 783)):
                expected = ("macro", None, "/cancelform") if i == state else ("spell", spell, None)
                self.assertEqual(self.presses(i), expected)
        self.run_lua("Shift(2)")
        self.assertEqual(self.presses(4), ("spell", 6783, None))
        self.run_lua("Shift(2, true)")
        self.assertEqual(self.presses(4), ("macro", None, "/cancelaura Prowl"))
        self.assertEqual(self.presses(2), ("macro", None, "/cancelform"))

    def test_other_classes_leave_forms_but_not_stances(self):
        for cls, spell, key, expected in (
            ("ROGUE", 1784, "stealth", ("macro", None, "/cancelaura Stealth")),
            ("PRIEST", 15473, "shadowform", ("macro", None, "/cancelform")),
            ("WARRIOR", 71, "defensive", ("spell", 71, None)),
        ):
            self.run_lua(f'Game.class = "{cls}" Game.forms = {{ {{ "x", {spell} }} }} '
                         f'Game.slots[61] = {{ "spell", {spell} }} F:Refresh()')
            self.turn_on(key, 2)
            self.run_lua("Shift(1)")
            self.assertEqual(self.presses(1), expected, cls)

    def test_prowl_uses_cat_until_it_has_its_own(self):
        self.turn_on("cat", 2)
        self.run_lua("Shift(2, true)")
        self.assertEqual(self.mine(1, "spell"), 100)
        self.run_lua("F.db.forms.cat.bars[2].slots[1].id = 101")
        self.turn_on("prowl", 2)  # starts from Cat's, not Blizzard's
        self.assertEqual(self.mine(1, "spell"), 101)
        self.run_lua('F.db.forms.prowl.bars[2].slots[1].id = 102 F:Refresh()')
        self.assertEqual(self.mine(1, "spell"), 102)
        self.run_lua("Shift(2)")
        self.assertEqual(self.mine(1, "spell"), 101)
        self.run_lua("Shift(0, true)")  # Shadowmeld out of form isn't Prowl
        self.assertFalse(self.showing_ours())

    def test_vehicles_get_blizzards_bars(self):
        self.turn_on("cat", 2)
        self.run_lua("Shift(2) Game.vehicle = true Shift(2)")
        self.assertFalse(self.showing_ours())

    def test_bar_one_starts_from_blizzards_bar_for_that_form(self):
        self.run_lua('Game.slots[1] = { "spell", 1 } Game.slots[73] = { "spell", 73 }')
        self.turn_on("cat", 1)
        self.turn_on("bear", 1)  # Blizzard's Bear bar is empty here
        self.assertEqual(self.ev("F.db.forms.cat.bars[1].slots[1].id"), 73)
        self.assertEqual(self.ev("F.db.forms.bear.bars[1].slots[1].id"), 1)

    # Setting up

    def test_unticking_keeps_what_you_built(self):
        self.turn_on("cat", 2)
        self.run_lua("F.db.forms.cat.bars[2].slots[1].id = 300")
        self.turn_on("cat", 2, False)
        self.run_lua("Shift(2)")
        self.assertFalse(self.showing_ours())
        self.turn_on("cat", 2)
        self.assertEqual(self.mine(1, "spell"), 300)

    def test_preview_without_shifting_ends_when_combat_starts(self):
        self.turn_on("bear", 2)
        self.run_lua('F:SetPreview("bear")')
        self.assertTrue(self.showing_ours())
        self.run_lua('Fire("PLAYER_REGEN_DISABLED") Game.combat = true')
        self.assertFalse(self.showing_ours())

    def test_only_bars_being_filled_have_an_edge(self):
        edge = lambda bar: self.ev(f"ContextAwareBarsBar{bar}.outline.shown")  # noqa: E731
        self.turn_on("cat", 2)
        self.run_lua("Shift(2)")
        self.assertFalse(edge(2))  # just playing
        self.run_lua('F:SetPreview("cat")')
        self.assertEqual((edge(2), edge(3)), (True, False))
        self.run_lua('Fire("PLAYER_REGEN_DISABLED") Game.combat = true')
        self.assertTrue(self.showing_ours())  # still in Cat, but no longer filling it
        self.assertFalse(edge(2))

    def test_bars_being_filled_are_named(self):
        name = lambda bar: self.ev(f"ContextAwareBarsBar{bar}.outline.tag.text.text")  # noqa: E731
        self.run_lua("MultiBarRight.width = 45 F:Refresh()")
        self.assertEqual(name(2), "Action Bar 2")
        self.assertEqual(name(4), "Bar 4")  # one button wide

    def test_changes_in_combat_wait(self):
        self.turn_on("cat", 2)
        self.run_lua('Game.combat = true Shift(2) Fire("SPELLS_CHANGED") Fire("UPDATE_BINDINGS")')
        self.assertTrue(self.ev("F.pending"))
        self.run_lua('Game.combat = false Fire("PLAYER_REGEN_ENABLED")')
        self.assertFalse(self.ev("F.pending"))
        self.assertTrue(self.showing_ours())

    def test_our_bars_step_aside_for_edit_mode(self):
        self.turn_on("cat", 2)
        self.run_lua("Shift(2) EditModeManagerFrame.shown = true EditModeManagerFrame.scripts.OnShow()")
        self.assertFalse(self.showing_ours())
        self.run_lua("EditModeManagerFrame.shown = false EditModeManagerFrame.scripts.OnHide()")
        self.assertTrue(self.showing_ours())

    def test_dropping_swaps_and_never_touches_blizzards_bar(self):
        self.turn_on("cat", 2)
        self.run_lua("""Shift(2)
            b = ContextAwareBarsBar2Button1
            Game.cursor = { "spell", 1, "spell", 400 }
            b.scripts.OnReceiveDrag(b)
            b.scripts.PreClick(b, "LeftButton", false) b.scripts.PostClick(b, "LeftButton", false)""")
        self.assertEqual(self.mine(1, "spell"), 400)
        self.assertEqual(self.ev("Game.cursor[4]"), 100)  # what was there is on the cursor
        self.assertEqual(self.ev("Game.slots[61][2]"), 100)
        self.run_lua("Game.now = 1 Game.cursor = nil b.scripts.OnDragStart(b)")
        self.assertIsNone(self.mine(1, "type"))
        self.assertEqual(self.ev("Game.cursor[4]"), 400)

    def test_dragging_in_combat_does_nothing(self):
        self.turn_on("cat", 2)
        self.run_lua("""Game.combat = true Shift(2)
            b = ContextAwareBarsBar2Button1
            b.scripts.OnDragStart(b)
            Game.cursor = { "spell", 1, "spell", 400 }
            b.scripts.OnReceiveDrag(b)
            b.scripts.PreClick(b, "LeftButton", false) b.scripts.PostClick(b, "LeftButton", false)
            Fire("ACTIONBAR_SHOWGRID")""")
        self.assertEqual(self.mine(1, "spell"), 100)

    def test_mouse_acts_on_release_and_keys_follow_your_setting(self):
        run = self.ev("""function(which) local b = ContextAwareBarsBar2Button1
            local r = assert(loadstring("local self, button = ... " .. b.wrapped))(b, which)
            return r, b:GetAttribute("useOnKeyDown") end""")
        self.assertEqual(run("LeftButton"), (None, False))
        self.assertEqual(run("Key"), ("LeftButton", None))

    def glowing(self, i):
        return bool(self.ev(f"(ContextAwareBarsBar2Button{i}.glow or {{}}).shown"))

    def test_procs_glow_in_combat_and_follow_the_form(self):
        self.turn_on("cat", 2)
        self.run_lua('Game.combat = true Shift(2) Game.glow[100] = true Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 100)')
        self.assertEqual((self.glowing(1), self.glowing(2)), (True, False))
        self.run_lua('Fire("SPELL_UPDATE_CHARGES")')  # a redraw mustn't restart the animation
        self.assertEqual(self.ev("Game.plays"), 1)
        self.run_lua("Shift(0)")
        self.assertFalse(self.glowing(1))
        self.run_lua("Shift(2)")  # still up when you come back
        self.assertTrue(self.glowing(1))
        self.run_lua('Game.glow[100] = nil Fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 100)')
        self.assertFalse(self.glowing(1))

    def test_glow_on_demand(self):
        self.turn_on("cat", 2)
        self.run_lua('Shift(2) SlashCmdList.CONTEXTAWAREBARS("glow")')
        self.assertTrue(self.glowing(1))
        self.run_lua('Fire("nothing")')  # runs the 5 second timer
        self.assertFalse(self.glowing(1))

    def test_ranks_only_go_up(self):
        self.turn_on("cat", 2)
        self.run_lua("Game.newest[100] = 110 Game.levels = { [100] = 1, [110] = 8 }")
        self.assertEqual(self.ev("F:UpgradeRanks()"), 1)
        self.assertEqual(self.ev("F.db.forms.cat.bars[2].slots[1].id"), 110)
        self.run_lua("F.db.forms.cat.bars[2].slots[1].id = 100 Game.levels[110] = 0")
        self.assertEqual(self.ev("F:UpgradeRanks()"), 0)

    def test_old_bars_come_over_once_and_never_overwrite(self):
        self.run_lua('old = { forms = { cat = { bars = { [2] = { on = true, slots = { { type = "spell", id = 5 } } } } } } }')
        self.assertTrue(self.ev("F:ImportOldBars(old)"))
        self.run_lua("F:Refresh() Shift(2)")
        self.assertEqual(self.mine(1, "spell"), 5)
        self.run_lua("F.db.forms.cat.bars[2].slots[1].id = 6")
        self.assertFalse(self.ev("F:ImportOldBars(old)"))
        self.assertFalse(self.ev("F:ImportOldBars(nil)"))
        self.assertEqual(self.ev("F.db.forms.cat.bars[2].slots[1].id"), 6)

    # Classes

    def test_new_forms_dont_shuffle_saved_bars(self):
        self.turn_on("cat", 2)
        self.run_lua("""Game.forms = { { "dire", 9634 }, { "aquatic", 1066 }, { "cat", 768 } }
            Fire("UPDATE_SHAPESHIFT_FORMS") Shift(2)""")
        self.assertFalse(self.showing_ours())
        self.run_lua("Shift(3)")
        self.assertTrue(self.showing_ours())
        self.assertEqual(self.ev("F.forms[1].key"), "bear")

    def test_other_classes(self):
        for cls, forms, known, expected in (
            ("WARRIOR", '{ { "b", 2457 }, { "d", 71 } }', "{}", ["battle", "defensive"]),
            ("SHAMAN", "{}", "{ [2645] = true }", ["ghostwolf"]),
            ("PALADIN", '{ { "a", 465 } }', "{}", ["spell 465"]),
            ("MAGE", "{}", "{}", []),
        ):
            self.run_lua(f'Game.class = "{cls}" Game.forms = {forms} Game.known = {known} F:Refresh()')
            self.assertEqual([f.key for f in self.f.forms.values()], expected, cls)

    # The window

    def test_the_window_ticks_and_previews(self):
        self.run_lua("""SlashCmdList.CONTEXTAWAREBARS("")
            ContextAwareBarsFrame.scripts.OnHide()
            SlashCmdList.CONTEXTAWAREBARS("status")""")
        self.assertTrue(self.ev("ContextAwareBarsFrame:IsShown()"))
        self.assertIn("cat", self.ev("table.concat(Game.messages, ' ')"))


if __name__ == "__main__":
    unittest.main()
