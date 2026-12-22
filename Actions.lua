-- What can sit on a button: { type = "spell", id }, { type = "item", id }, or
-- { type = "macro", name }. Reading them from the cursor and from Blizzard's bars, picking
-- them back up, and looking up what to draw.

local _, F = ...

function F.SameAction(a, b)
	if not a or not b then return a == b end
	return a.type == b.type and a.id == b.id and a.name == b.name
end

local function mountSpell(mountID)
	local spellID = C_MountJournal and select(2, C_MountJournal.GetMountInfoByID(mountID))
	return spellID and { type = "spell", id = spellID } or nil
end

local function macroAction(index)
	-- Macros are remembered by name: their numbers shift whenever one is added or deleted.
	local name = index and GetMacroInfo(index)
	return name and { type = "macro", name = name } or nil
end

-- The action on the cursor, or nil if it's nothing a button can hold.
function F.FromCursor()
	local kind, a, _, spellID = GetCursorInfo()
	if kind == "spell" then
		return spellID and { type = "spell", id = spellID } or nil
	elseif kind == "item" then
		return { type = "item", id = a }
	elseif kind == "macro" then
		return macroAction(a)
	elseif kind == "mount" then
		return mountSpell(a)
	end
end

-- The action in one of Blizzard's slots. The second result is true for something we can't hold.
function F.FromSlot(slot)
	local kind, id = GetActionInfo(slot)
	if not kind then return nil, false end
	local action
	if kind == "spell" then
		action = id and id > 0 and { type = "spell", id = id } or nil
	elseif kind == "item" then
		action = { type = "item", id = id }
	elseif kind == "macro" then
		-- The ID here may be the macro's spell instead of its number, so go by the name.
		local name = C_ActionBar.GetActionText(slot)
		action = name and name ~= "" and { type = "macro", name = name } or macroAction(id)
	elseif kind == "summonmount" then
		action = mountSpell(id)
	end
	return action, action == nil
end

function F.Pickup(action)
	if action.type == "spell" then
		C_Spell.PickupSpell(action.id)
	elseif action.type == "item" then
		C_Item.PickupItem(action.id)
	elseif action.type == "macro" then
		local index = GetMacroIndexByName(action.name)
		if index and index > 0 then PickupMacro(index) end
	end
end

-- The secure button's attribute for an action in a form: its name and value. Nil if it can't be
-- used (a deleted macro).
function F.SecureValue(action, form)
	if not action then return nil end
	if action.type == "item" then return "item", "item:" .. action.id end
	if action.type == "macro" then
		local index = GetMacroIndexByName(action.name)
		if not index or index == 0 then return nil end
		return "macro", index
	end
	local cancel = F.CancelText(action.id, form)
	if cancel then return "macrotext", cancel end
	return "spell", action.id
end

-- What to draw: icon, spell ID, item ID, and label. A macro stands for the spell or item it
-- would use right now.
function F.Describe(action)
	if action.type == "spell" then
		return C_Spell.GetSpellTexture(action.id), action.id
	elseif action.type == "item" then
		return C_Item.GetItemIconByID(action.id), nil, action.id
	end
	local index = GetMacroIndexByName(action.name)
	if not index or index == 0 then
		return "Interface\\Icons\\INV_Misc_QuestionMark", nil, nil, action.name
	end
	local _, icon = GetMacroInfo(index)
	local spellID = F:Readable(GetMacroSpell(index))
	local itemID
	if not spellID then
		local _, link = GetMacroItem(index)
		link = F:Readable(link)
		itemID = link and C_Item.GetItemInfoInstant(link)
	end
	return icon, spellID, itemID, action.name
end

-- The newest rank you know of a spell, or nil if this is it. Looking a spell up by name gives
-- the newest rank; comparing levels makes sure we never go down.
function F.NewerRank(id)
	local name = C_Spell.GetSpellName(id)
	local info = name and C_Spell.GetSpellInfo(name)
	local newest = info and info.spellID
	if not newest or newest == id then return nil end
	local was, now = C_Spell.GetSpellLevelLearned(id), C_Spell.GetSpellLevelLearned(newest)
	if was and now and now > was then return newest end
end
