-- The switching. Each of Blizzard's bars gets one of ours, placed button for button on top.
-- When you change form, a secure snippet (the only kind of code allowed to do this in combat)
-- either loads that form's abilities into our buttons, borrows the bar's keys, and makes
-- Blizzard's buttons invisible, or hides ours and gives everything back.
--
-- Blizzard's bars themselves are never changed, so your normal layout can't be lost.

local _, F = ...

-- Runs when the header's state changes. Attributes prepared out of combat by BuildBars:
--   header: live-<state> = true, keys-<i> = how many keys, key-<i>-<k> = the key
--   button: kind-<state> = "spell"/"item"/"macro"/"macrotext", value-<state> = what to use
local SWITCH = [[
	local state = newstate
	local live = self:GetAttribute("live-" .. state)
	self:ClearBindings()
	for i = 1, self:GetAttribute("buttons") do
		local mine = self:GetFrameRef("mine" .. i)
		local theirs = self:GetFrameRef("theirs" .. i)
		mine:SetAttribute("spell", nil)
		mine:SetAttribute("item", nil)
		mine:SetAttribute("macro", nil)
		mine:SetAttribute("macrotext", nil)
		local kind = live and mine:GetAttribute("kind-" .. state) or nil
		if kind then mine:SetAttribute(kind, mine:GetAttribute("value-" .. state)) end
		mine:SetAttribute("type", kind == "macrotext" and "macro" or kind)
		if live then
			for k = 1, self:GetAttribute("keys-" .. i) or 0 do
				self:SetBindingClick(true, self:GetAttribute("key-" .. i .. "-" .. k), mine, "Key")
			end
		end
		theirs:SetAlpha(live and 0 or 1)
		theirs:EnableMouse(not live)
	end
	if live then self:Show() else self:Hide() end
	self:CallMethod("OnSwitched", state)
]]

-- Keys follow your "press on key down" setting; the mouse always acts on release, so you can
-- drag an ability off without casting it. Key clicks then count as left clicks for macros.
local BEFORE_CLICK = [[
	if button == "Key" then
		self:SetAttribute("useOnKeyDown", nil)
		return "LeftButton"
	end
	self:SetAttribute("useOnKeyDown", false)
]]

-- A soft gold edge around a bar while you're filling it from the setup window: thin rings,
-- fainter as they go out. It hugs Blizzard's bar frame, which is sized to its buttons.
local RINGS = 6
local function createOutline(header)
	local outline = CreateFrame("Frame", nil, header)
	outline:SetAllPoints(_G[header.bar.frame])
	for i = 1, RINGS do
		local ring = CreateFrame("Frame", nil, outline, "BackdropTemplate")
		ring:SetPoint("TOPLEFT", -i - 1, i + 1)
		ring:SetPoint("BOTTOMRIGHT", i + 1, -i - 1)
		ring:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		ring:SetBackdropBorderColor(1, 0.82, 0.2, 0.8 * (1 - (i - 1) / RINGS))
	end
	-- The bar's name, on a dark tag just above it. It ignores the mouse, so it's never in the
	-- way of dropping something on a neighboring bar.
	local tag = CreateFrame("Frame", nil, outline)
	tag:SetPoint("BOTTOM", outline, "TOP", 0, 2)
	tag:SetFrameLevel(200)
	local back = tag:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0.06, 0.05, 0.04, 0.9)
	tag.text = tag:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	tag.text:SetPoint("CENTER")
	outline.tag = tag
	outline:Hide()
	return outline
end

-- Side bars are one button wide and stand next to each other, so they get a short name.
local NARROW = 100
local function nameOutline(outline, bar)
	local tag = outline.tag
	local narrow = _G[bar.frame]:GetWidth() < NARROW
	tag.text:SetText(narrow and "Bar " .. bar.id or bar.name)
	tag:SetSize(tag.text:GetStringWidth() + 8, 14)
end

-- After a switch (possibly in combat): remember what's showing, and draw it.
local function onSwitched(header, state)
	header.state = state
	local shown = header.layouts[state]
	header.live = shown ~= nil
	header.slots = shown and shown.slots
	header.outline:SetShown(header.live and F.preview ~= nil)
	for i, button in ipairs(header.buttons) do
		button.action = header.slots and header.slots[i]
		F.DrawButton(button)
	end
end

local function createHeader(bar)
	local name = "ContextAwareBarsBar" .. bar.id
	local header = CreateFrame("Frame", name, UIParent, "SecureHandlerStateTemplate")
	header.bar, header.buttons, header.layouts = bar, {}, {}
	header.used = {} -- states and keys set last time, to clear before setting new ones
	header:SetFrameStrata("MEDIUM")
	header:SetPoint("CENTER")
	header:Hide()
	header.OnSwitched = onSwitched
	header.outline = createOutline(header)
	for i = 1, F.NUM_BUTTONS do
		local theirs = _G[(bar.button or bar.frame .. "Button") .. i]
		local mine = F.CreateButton(header, name .. "Button" .. i, i)
		mine.theirs = theirs
		mine:SetPoint("CENTER", theirs)
		header.buttons[i] = mine
		SecureHandlerSetFrameRef(header, "mine" .. i, mine)
		SecureHandlerSetFrameRef(header, "theirs" .. i, theirs)
		SecureHandlerWrapScript(mine, "OnClick", header, BEFORE_CLICK)
	end
	header:SetAttribute("buttons", F.NUM_BUTTONS)
	header:SetAttribute("_onstate-form", SWITCH)
	return header
end

-- Set an attribute that BuildBars will clear next time, so nothing stale is left behind.
local function setTracked(header, frame, name, value)
	frame:SetAttribute(name, value)
	header.used[#header.used + 1] = { frame, name }
end

local function buildHeader(header, driver, forced)
	local bar = header.bar
	for _, entry in ipairs(header.used) do entry[1]:SetAttribute(entry[2], nil) end
	header.used, header.layouts = {}, {}

	for _, form in ipairs(F.forms) do
		local saved = F:LiveBar(form, bar.id)
		if saved then
			saved.slots = saved.slots or {}
			header.layouts[form.state] = saved
			setTracked(header, header, "live-" .. form.state, true)
			for i, button in ipairs(header.buttons) do
				local kind, value = F.SecureValue(saved.slots[i], form)
				if kind then
					setTracked(header, button, "kind-" .. form.state, kind)
					setTracked(header, button, "value-" .. form.state, value)
				end
			end
		end
	end

	-- Edit Mode can show fewer than 12 buttons, at any size.
	local showable = _G[bar.frame].numButtonsShowable or F.NUM_BUTTONS
	for i, button in ipairs(header.buttons) do
		local keys = { GetBindingKey(bar.binding .. i) }
		setTracked(header, header, "keys-" .. i, #keys)
		for k, key in ipairs(keys) do setTracked(header, header, "key-" .. i .. "-" .. k, key) end
		button.hotkey:SetText(keys[1] and GetBindingText(keys[1], 1) or "")
		button:SetShown(i <= showable)
		button:SetScale(button.theirs:GetEffectiveScale() / header:GetEffectiveScale())
		button:SetFrameLevel(button.theirs:GetFrameLevel() + 20)
	end

	nameOutline(header.outline, bar)

	-- "rebuild" matches no form, so the snippet always runs again even if your form is the same.
	UnregisterStateDriver(header, "form")
	header:SetAttribute("state-form", "rebuild")
	if forced then
		header:SetAttribute("state-form", forced)
	else
		RegisterStateDriver(header, "form", driver)
	end
end

-- Rebuild every bar from what's saved. Out of combat only (F:Refresh checks).
function F:BuildBars()
	if not self.headers then
		self.headers = {}
		for _, bar in ipairs(F.BARS) do
			if _G[bar.frame] then self.headers[#self.headers + 1] = createHeader(bar) end
		end
	end
	local preview = self.preview and self:GetForm(self.preview)
	local forced = self.suspended and 0 or preview and preview.state or nil
	local driver = F.Driver(self.forms)
	for _, header in ipairs(self.headers) do buildHeader(header, driver, forced) end
end

-- Show a form's bars without being in it, so you can fill them. Nil goes back to normal.
function F:SetPreview(formKey)
	if InCombatLockdown() then return end
	self.preview = formKey
	self:Refresh()
end

-- While you're arranging Blizzard's bars or setting keys, get ours out of the way.
function F:WatchEditors()
	local function update()
		local open = false
		for _, frame in ipairs({ EditModeManagerFrame, QuickKeybindFrame }) do
			if frame:IsShown() then open = true end
		end
		if open ~= (F.suspended or false) then
			F.suspended = open
			F:Refresh()
		end
	end
	for _, frame in ipairs({ EditModeManagerFrame, QuickKeybindFrame }) do
		frame:HookScript("OnShow", update)
		frame:HookScript("OnHide", update)
	end
end
