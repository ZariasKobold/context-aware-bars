-- Which forms, stances, and stealth this character has, and how to tell when each is on.
-- The game's own stance list is the source, so any class with a stance bar works.

local _, F = ...

-- Forms we know by spell ID. `key` is what saved layouts are filed under (Bear and Dire Bear
-- share one). `slot` is where Blizzard keeps Bar 1 for that form (first of 12 action slots).
-- `cancel` is how to leave it (see F.CancelText). Warrior stances can't be left, only swapped.
local KNOWN = {
	[5487] = { key = "bear", slot = 97 }, [9634] = { key = "bear", slot = 97 },
	[768] = { key = "cat", slot = 73 },
	[783] = { key = "travel" },
	[1066] = { key = "aquatic" },
	[24858] = { key = "moonkin", slot = 109 },
	[2457] = { key = "battle", slot = 73 },
	[71] = { key = "defensive", slot = 85 },
	[2458] = { key = "berserker", slot = 97 },
	[1784] = { key = "stealth", slot = 73, cancel = "aura" }, [1785] = { key = "stealth", slot = 73, cancel = "aura" },
	[1786] = { key = "stealth", slot = 73, cancel = "aura" }, [1787] = { key = "stealth", slot = 73, cancel = "aura" },
	[15473] = { key = "shadowform", slot = 73, cancel = "form" },
	[2645] = { key = "ghostwolf", cancel = "form" },
}

-- Forms the stance list may leave out, by class. They still answer to [form:1].
local UNLISTED = { SHAMAN = 2645, PRIEST = 15473 }

local PROWL = 5215
local PROWL_STATE = 101 -- any number the stance list can't reach

local function makeForm(state, spellID, icon, condition)
	local known = spellID and KNOWN[spellID]
	local name = spellID and F:Readable(C_Spell.GetSpellName(spellID))
	return {
		state = state,
		-- Named by spell, not position or ID: positions shift as you learn forms, and each
		-- rank of an aura has its own ID.
		key = known and known.key or name and name:lower() or ("form" .. state),
		name = name or ("Form " .. state),
		icon = icon or spellID and C_Spell.GetSpellTexture(spellID),
		slot = known and known.slot,
		cancel = known and known.cancel,
		condition = condition,
	}
end

function F:FindForms()
	local forms = {}
	local _, class = UnitClass("player")
	local count = GetNumShapeshiftForms() or 0
	for i = 1, count do
		local icon, _, _, spellID = GetShapeshiftFormInfo(i)
		local form = makeForm(i, F:Readable(spellID), icon, "[form:" .. i .. "]")
		if class == "DRUID" then form.cancel = "form" end
		if class == "DRUID" and form.key == "cat" then
			-- Prowl comes first: you're in Cat Form while prowling, so the closer match must win.
			local prowl = makeForm(PROWL_STATE, PROWL, nil, "[form:" .. i .. ",stealth]")
			prowl.key, prowl.slot, prowl.fallback, prowl.cancel = "prowl", 85, "cat", "aura"
			forms[#forms + 1] = prowl
		end
		forms[#forms + 1] = form
	end
	local unlisted = UNLISTED[class]
	if count == 0 and unlisted and C_SpellBook.IsSpellKnown(unlisted) then
		forms[1] = makeForm(1, unlisted, nil, "[form:1]")
	end
	self.forms = forms
	return forms
end

function F:GetForm(key)
	for _, form in ipairs(self.forms or {}) do
		if form.key == key then return form end
	end
end

-- Is this spell (any rank) the one that puts you in this form?
local function entersForm(spellID, form)
	local known = KNOWN[spellID]
	if known and known.key == form.key then return true end
	return F:Readable(C_Spell.GetSpellName(spellID)) == form.name
end

-- Pressing your current form's button should take you out of it. Blizzard's buttons do that by
-- themselves, but casting the spell from an addon's button doesn't, which leaves you stuck.
-- Returns the macro text that does it, or nil if this spell should just be cast.
function F.CancelText(spellID, form)
	if form.cancel and entersForm(spellID, form) then
		return form.cancel == "aura" and "/cancelaura " .. form.name or "/cancelform"
	end
	-- Prowling is also being in Cat Form.
	local under = form.fallback and F:GetForm(form.fallback)
	return under and F.CancelText(spellID, under)
end

-- The rule the game's secure code follows to pick a state, in or out of combat. State 0 means
-- "show Blizzard's bar", which also covers vehicles, mind control, and other takeovers.
function F.Driver(forms)
	local parts = { "[vehicleui][overridebar][possessbar][shapeshift] 0" }
	for _, form in ipairs(forms) do
		parts[#parts + 1] = form.condition .. " " .. form.state
	end
	parts[#parts + 1] = "0"
	return table.concat(parts, "; ")
end
