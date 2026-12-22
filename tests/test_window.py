"""The setup window, clicked the way a player would."""

import unittest

import test_bars


class WindowTests(unittest.TestCase):
    def test_tick_preview_and_start_over(self):
        t = test_bars.BarsTests("test_nothing_changes_until_you_ask")
        t.setUp()
        t.run_lua("""
            boxes, buttons = {}, {}
            local make = CreateFrame
            CreateFrame = function(kind, name, parent, template)
              local f = make(kind, name, parent, template)
              if template == "UICheckButtonTemplate" then boxes[#boxes + 1] = f end
              if kind == "Button" then buttons[#buttons + 1] = f end
              return f
            end
            SlashCmdList.CONTEXTAWAREBARS("")   -- creates it shown in the stub, so this hides it
            SlashCmdList.CONTEXTAWAREBARS("")
        """)
        # Columns are Bear, Prowl, Cat, eight boxes each: Cat's Action Bar 2 is box 18.
        self.assertEqual(t.ev("#boxes"), 24)
        t.run_lua("boxes[18]:SetChecked(true) boxes[18].scripts.OnClick(boxes[18])")
        self.assertTrue(t.ev('F:IsOn("cat", 2)'))
        icon = "buttons[#buttons]"
        t.run_lua(f"{icon}.scripts.OnClick({icon})")
        self.assertEqual(t.ev("F.preview"), "cat")
        self.assertTrue(t.showing_ours())
        # Start over: put back what Blizzard's bar has.
        t.run_lua("""F.db.forms.cat.bars[2].slots[1].id = 999
            StaticPopupDialogs.CONTEXTAWAREBARS_COPY.OnAccept(nil, F:GetForm("cat"))""")
        self.assertEqual(t.mine(1, "spell"), 100)
        # Closing the window ends the preview. Ticking in combat is refused and snaps back.
        t.run_lua("ContextAwareBarsFrame.scripts.OnHide()")
        self.assertFalse(t.showing_ours())
        t.run_lua("Game.combat = true boxes[18]:SetChecked(false) boxes[18].scripts.OnClick(boxes[18])")
        self.assertTrue(t.ev('F:IsOn("cat", 2)'))
        self.assertTrue(t.ev("boxes[18].checked"))


if __name__ == "__main__":
    unittest.main()
