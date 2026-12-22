-- One of our buttons: how it looks (Blizzard's own art), its tooltip, and dragging things
-- on and off it. What it casts is set in Bars.lua.

local _, F = ...

local SIZE = 45
local SLOT_ART = "UI-HUD-ActionBar-IconFrame"

local gridShown = false -- something is on the cursor, so show the empty slots

local function atlas(button, layer, name, level)
	local tex = button:CreateTexture(nil, layer, nil, level)
	tex:SetAtlas(name)
	tex:SetPoint("TOPLEFT")
	tex:SetSize(46, SIZE)
	return tex
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function drawCooldown(button)
	local spellID, itemID = button.spellID, button.itemID
	local cooldown, charge = button.cooldown, button.chargeCooldown
	-- Cooldowns are hidden from addons in combat. A duration object can still be shown.
	local duration = spellID and C_Spell.GetSpellCooldownDuration(spellID)
	local recharge = spellID and C_Spell.GetSpellChargeDuration(spellID)
	if duration then
		cooldown:SetCooldownFromDurationObject(duration)
	elseif itemID then
		local start, length = C_Container.GetItemCooldown(itemID)
		start, length = F:Readable(start), F:Readable(length)
		if start and length then cooldown:SetCooldown(start, length) end
	else
		cooldown:Clear()
	end
	if recharge then charge:SetCooldownFromDurationObject(recharge) else charge:Clear() end
end

local function drawUsable(button)
	local usable, noPower = true, false
	if button.spellID then
		usable, noPower = C_Spell.IsSpellUsable(button.spellID)
	elseif button.itemID then
		usable, noPower = C_Item.IsUsableItem(button.itemID)
	end
	usable, noPower = F:Readable(usable), F:Readable(noPower)
	if usable then
		button.icon:SetVertexColor(1, 1, 1)
	elseif noPower then
		button.icon:SetVertexColor(0.5, 0.5, 1)
	else
		button.icon:SetVertexColor(0.4, 0.4, 0.4)
	end
end

local function drawCount(button)
	if button.spellID then
		button.count:SetText(C_Spell.GetSpellDisplayCount(button.spellID)) -- may be hidden; that's fine to show
	elseif button.itemID and C_Item.IsConsumableItem(button.itemID) then
		button.count:SetText(C_Item.GetItemCount(button.itemID, false, true))
	else
		button.count:SetText("")
	end
end

local function drawActive(button)
	local id = button.spellID
	local active = id and (F:Readable(C_Spell.IsCurrentSpell(id)) or F:Readable(C_Spell.IsAutoRepeatSpell(id)))
	button.active:SetShown(active and true or false)
end

-- The "use me now" glow. Same art and animation as Blizzard's bars, but not through its
-- ActionButtonSpellAlertManager: that expects Blizzard's buttons, and touching its list of
-- glowing buttons from an addon could taint theirs.
local function setGlow(button, on)
	local glow = button.glow
	if on == (button.glowing or false) then return end
	button.glowing = on
	if on then
		if not glow then
			glow = CreateFrame("Frame", nil, button, "ActionButtonSpellAlertTemplate")
			glow:SetSize(SIZE * 1.4, SIZE * 1.4)
			glow:SetPoint("CENTER")
			button.glow = glow
		end
		glow:Show()
		glow.ProcStartAnim:Play() -- the template starts the loop when this ends
	else
		glow.ProcStartAnim:Stop()
		glow.ProcLoop:Stop()
		glow:Hide()
	end
end

local function drawGlow(button)
	local id = button.spellID
	local on = id and F:Readable(C_SpellActivationOverlay.IsSpellOverlayed(id)) or F.testingGlow
	setGlow(button, on and true or false)
end

local function drawRange(button, inRange)
	if inRange == false then
		button.hotkey:SetVertexColor(1, 0.1, 0.1)
	else
		button.hotkey:SetVertexColor(0.6, 0.6, 0.6)
	end
end

local function checkRange(button)
	drawRange(button, button.spellID and F:Readable(C_Spell.IsSpellInRange(button.spellID)))
end

function F.DrawButton(button)
	local action = button.action
	local filled = action ~= nil
	button.icon:SetShown(filled)
	button.frame:SetShown(filled or gridShown or F.preview ~= nil)
	button.slot:SetShown(button.frame:IsShown())
	button.hotkey:SetShown(button.frame:IsShown())
	if not filled then
		button.spellID, button.itemID = nil, nil
		button.label:SetText("")
		button.count:SetText("")
		button.active:Hide()
		setGlow(button, false)
		button.cooldown:Clear()
		button.chargeCooldown:Clear()
		return
	end
	local icon, spellID, itemID, label = F.Describe(action)
	button.spellID, button.itemID = spellID, itemID
	button.icon:SetTexture(icon)
	button.label:SetText(label or "")
	if spellID then C_Spell.EnableSpellRangeCheck(spellID, true) end
	drawCooldown(button)
	drawUsable(button)
	drawCount(button)
	drawActive(button)
	drawGlow(button)
	checkRange(button)
end

local function eachShown(draw)
	for _, header in ipairs(F.headers or {}) do
		if header.live then
			for _, button in ipairs(header.buttons) do
				if button.action then draw(button) end
			end
		end
	end
end

-- Light up every form button for a few seconds, to see the glow without waiting for a proc.
function F:TestGlow()
	self.testingGlow = true
	eachShown(drawGlow)
	C_Timer.After(5, function()
		F.testingGlow = nil
		eachShown(drawGlow)
	end)
end

------------------------------------------------------------------------
-- Tooltip
------------------------------------------------------------------------

local function showTooltip(button)
	if not button.action then return end
	if GetCVar("UberTooltips") == "1" then
		GameTooltip_SetDefaultAnchor(GameTooltip, button)
	else
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	end
	if button.spellID then
		GameTooltip:SetSpellByID(button.spellID)
	elseif button.itemID then
		GameTooltip:SetItemByID(button.itemID)
	else
		GameTooltip:SetText(button.action.name or "")
	end
	GameTooltip:Show()
end

------------------------------------------------------------------------
-- Dragging
------------------------------------------------------------------------

local function canEdit()
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage("Form bars can't be changed in combat.", 1, 0.1, 0.1)
		return false
	end
	return true
end

-- Put what's on the cursor here, and pick up what was here before.
local function place(button)
	local slots = button.header.slots
	local action = F.FromCursor()
	if not slots or not action or not canEdit() then return end
	-- One drop can arrive as both a drag and a click. The second would swap the old one back.
	if button.placedAt == GetTime() then return end
	button.placedAt = GetTime()
	local old = slots[button.index]
	slots[button.index] = action
	ClearCursor()
	if old and not F.SameAction(old, action) then F.Pickup(old) end
	F:Refresh()
end

local function pickUp(button)
	local slots = button.header.slots
	local action = slots and slots[button.index]
	if not action then return end
	if GetCVarBool("lockActionBars") and not IsModifiedClick("PICKUPACTION") then return end
	if not canEdit() then return end
	slots[button.index] = nil
	F.Pickup(action)
	F:Refresh()
end

-- Clicking with something on the cursor places it instead of casting, like Blizzard's bars.
local function preClick(button, _, down)
	button.placing = not down and not InCombatLockdown() and F.FromCursor() ~= nil
	if button.placing then button:SetAttribute("type", nil) end
end

local function postClick(button, _, down)
	button.pushed:SetShown(down and true or false)
	if button.placing then
		button.placing = false
		place(button)
	end
end

------------------------------------------------------------------------
-- Making one
------------------------------------------------------------------------

function F.CreateButton(header, name, index)
	local button = CreateFrame("Button", name, header, "SecureActionButtonTemplate")
	button.header, button.index = header, index
	button:SetSize(SIZE, SIZE)
	button:RegisterForClicks("AnyDown", "AnyUp")
	button:RegisterForDrag("LeftButton", "RightButton")
	button:SetAttribute("checkselfcast", true)
	button:SetAttribute("checkfocuscast", true)
	button:SetAttribute("checkmouseovercast", true)

	button.slot = atlas(button, "BACKGROUND", SLOT_ART .. "-Slot", -1)
	button.icon = button:CreateTexture(nil, "BACKGROUND", nil, 1)
	button.icon:SetAllPoints()
	local mask = button:CreateMaskTexture()
	mask:SetAtlas(SLOT_ART .. "-Mask", true)
	mask:SetPoint("CENTER", button.icon)
	button.icon:AddMaskTexture(mask)
	button.frame = atlas(button, "OVERLAY", SLOT_ART)
	button.pushed = atlas(button, "OVERLAY", SLOT_ART .. "-Down", 1)
	button.pushed:Hide()
	button.active = atlas(button, "OVERLAY", SLOT_ART .. "-Mouseover", 2)
	button.active:SetBlendMode("ADD")
	button.active:Hide()
	atlas(button, "HIGHLIGHT", SLOT_ART .. "-Mouseover")

	local function cooldownFrame()
		local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
		cd:SetPoint("TOPLEFT", button.icon, 3, -3)
		cd:SetPoint("BOTTOMRIGHT", button.icon, -3, 3)
		cd:SetDrawBling(false)
		cd:SetFrameLevel(button:GetFrameLevel())
		return cd
	end
	button.cooldown = cooldownFrame()
	button.cooldown:SetDrawEdge(false)
	button.cooldown:SetSwipeColor(0, 0, 0, 0.64)
	button.chargeCooldown = cooldownFrame()
	button.chargeCooldown:SetDrawSwipe(false)
	button.chargeCooldown:SetHideCountdownNumbers(true)

	local text = CreateFrame("Frame", nil, button)
	text:SetAllPoints()
	text:SetFrameLevel(button:GetFrameLevel() + 5)
	button.hotkey = text:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
	button.hotkey:SetSize(SIZE - 8, 10)
	button.hotkey:SetJustifyH("RIGHT")
	button.hotkey:SetPoint("TOPRIGHT", -4, -5)
	button.count = text:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	button.count:SetPoint("BOTTOMRIGHT", -5, 5)
	button.label = text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
	button.label:SetSize(36, 10)
	button.label:SetPoint("BOTTOM", 0, 2)

	button:SetScript("OnEnter", showTooltip)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnDragStart", pickUp)
	button:SetScript("OnReceiveDrag", place)
	button:SetScript("PreClick", preClick)
	button:SetScript("PostClick", postClick)
	button:SetScript("OnHide", function(self) self.pushed:Hide() end)
	return button
end

------------------------------------------------------------------------
-- Keeping them current
------------------------------------------------------------------------

local events = CreateFrame("Frame")
local handlers = {}
local waiting = {}

-- These events come in bursts, so each kind of redraw happens at most once a frame.
local function redraw(draw)
	return function()
		if waiting[draw] then return end
		waiting[draw] = true
		C_Timer.After(0, function()
			waiting[draw] = nil
			eachShown(draw)
		end)
	end
end

handlers.SPELL_UPDATE_COOLDOWN = redraw(drawCooldown)
handlers.BAG_UPDATE_COOLDOWN = redraw(drawCooldown)
handlers.SPELL_UPDATE_USABLE = redraw(drawUsable)
handlers.CURRENT_SPELL_CAST_CHANGED = redraw(drawActive)
handlers.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = redraw(drawGlow)
handlers.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = redraw(drawGlow)
handlers.PLAYER_ENTER_COMBAT = redraw(drawActive)
handlers.PLAYER_LEAVE_COMBAT = redraw(drawActive)
handlers.START_AUTOREPEAT_SPELL = redraw(drawActive)
handlers.STOP_AUTOREPEAT_SPELL = redraw(drawActive)
-- A macro can stand for a different spell after any of these, so draw from scratch.
handlers.PLAYER_TARGET_CHANGED = redraw(F.DrawButton)
handlers.MODIFIER_STATE_CHANGED = redraw(F.DrawButton)
handlers.SPELL_UPDATE_CHARGES = redraw(F.DrawButton)
handlers.BAG_UPDATE_DELAYED = redraw(F.DrawButton)
handlers.SPELL_UPDATE_ICON = redraw(F.DrawButton)

function handlers.SPELL_RANGE_CHECK_UPDATE(spellID, inRange, checksRange)
	spellID, inRange, checksRange = F:Readable(spellID), F:Readable(inRange), F:Readable(checksRange)
	eachShown(function(button)
		if spellID and button.spellID == spellID then
			drawRange(button, not checksRange or inRange)
		end
	end)
end

-- Something was picked up or put down: show empty slots, and rise above the spellbook.
local function setGrid(shown)
	gridShown = shown
	for _, header in ipairs(F.headers or {}) do
		if not InCombatLockdown() then header:SetFrameStrata(shown and "TOOLTIP" or "MEDIUM") end
		for _, button in ipairs(header.buttons) do F.DrawButton(button) end
	end
end
function handlers.ACTIONBAR_SHOWGRID() setGrid(true) end
function handlers.ACTIONBAR_HIDEGRID() setGrid(false) end
-- If combat began mid-drag, the bars couldn't come back down until now.
function handlers.PLAYER_REGEN_ENABLED() setGrid(gridShown) end

for event in pairs(handlers) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
