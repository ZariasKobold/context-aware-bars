# CLAUDE.md: Context Aware Bars

A World of Warcraft: Forever addon: chosen action bars change with your form, stance, or stealth. Sibling of Adventure Guide Forever; this folder is the addon players install. Called Form Bars Forever before v0.4.0 (`F:ImportOldBars`, `/formbars`).

## How it works

Blizzard's bars are never changed. Each has an overlay bar of ours, anchored button for button. In a form where that bar is ticked, a secure snippet (`SWITCH` in `Bars.lua`) loads our buttons, takes over the bar's keys with override bindings, and makes Blizzard's buttons invisible and click-through. Otherwise it hides ours and gives everything back. That's what makes it combat-safe, unlimited in space, and safe to uninstall.

| File | What it is |
|---|---|
| `Core.lua` | Namespace `F`, saved variables (`ContextAwareBarsCharDB`, per character), `/cab`, events, `F:Refresh` (waits for combat to end). |
| `Forms.lua` | Finds the character's forms from the game's stance list, and builds the state driver. Prowl is its own entry that falls back to Cat. |
| `Actions.lua` | Actions (spell, item, macro, mount): from the cursor, from Blizzard's slots, back to the cursor, and what to draw. |
| `Layout.lua` | What's saved: which bars are on per form, and their slots. Copying from Blizzard's bars. |
| `Buttons.lua` | A button's look, tooltip, dragging, and redraw events. |
| `Bars.lua` | The overlay bars and secure switching, preview, stepping aside for Edit Mode and Quick Keybind. |
| `Setup.lua` | The `/cab` window. |
| `tests/` | `..\.venv\Scripts\python -m unittest discover tests`. Must pass before any change is done. `stubs.lua` runs the secure snippets and enforces combat lockdown. |

## Rules

- Interface 16001, Lua 5.1, modern Midnight API. Every file starts `local _, F = ...`; a test fails on new globals. Keep both TOCs identical.
- Blizzard's real Forever UI source: `github.com/Gethe/wow-ui-source`, branch `forever`. Check it before relying on an API.
- Cooldowns are secret in combat: show them with duration objects (`GetSpellCooldownDuration`), never by reading numbers.
- Casting your current form's spell from our buttons doesn't leave the form (Blizzard's do): `F.CancelText` swaps in `/cancelform` or `/cancelaura`.
- Protected frames change only out of combat, or inside `SWITCH`.

## Status (Dec 22, 2026)

v0.4.0 (proc glow, `/cab glow` shows it on demand; gold edge and name tag on bars being filled). Basic switching works in game (Druid, Dec 22, 2026). To check there: switching in combat, `[form:N]` for Paladin auras, Ghost Wolf, and Shadowform, and that cooldowns and icons draw correctly. Known limits: no flyouts, and no press-and-hold casting: Blizzard only repeats a held key through `UseAction` on its own action slots (`SecureTemplates.lua`: addons can't set `isKeyPress`). A way around it might be sending the key to a real Blizzard button that holds the same spell (`SetBinding` in `SWITCH`). Idea for later: different keys per form.

## Git and versioning

- Public repo: https://github.com/ZariasKobold/context-aware-bars (branch `main`). Conventional commits (`feat:`, `fix:`, `docs:`, `chore:`). Run the tests before committing.
- The version lives only in both TOCs' `## Version:` line.
- Installed copy: `World of Warcraft\_forever_\Interface\AddOns\ContextAwareBars\` (copied, not linked).
