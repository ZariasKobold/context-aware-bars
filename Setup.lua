-- The /cab window: a grid of your bars and forms. Tick a box and that bar changes in
-- that form. Click a form's icon to see and fill its bars without changing into it.

local _, F = ...

local LEFT, COLUMN, ROW, TOP = 130, 72, 28, 178

local window

local function text(parent, font, width)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH("LEFT")
	fs:SetJustifyV("TOP")
	if width then fs:SetWidth(width) end
	return fs
end

local function say(fmt, ...)
	window.message:SetText(select("#", ...) > 0 and fmt:format(...) or fmt)
end

local function saySkipped(skipped)
	if skipped > 0 then
		say("%d thing%s couldn't be copied (only spells, items, macros, and mounts can).", skipped, skipped == 1 and "" or "s")
	end
end

local function blocked()
	if InCombatLockdown() then
		say("You're in combat. Try again when it's over.")
		return true
	end
end

local function button(parent, label, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 24)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

local function tip(frame, title, body)
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title)
		GameTooltip:AddLine(type(body) == "function" and body() or body, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- One column: the form's icon and its eight boxes.
local function createColumn(index)
	local col = { boxes = {} }
	local x = LEFT + (index - 1) * COLUMN

	local icon = CreateFrame("Button", nil, window)
	icon:SetSize(34, 34)
	icon:SetPoint("TOPLEFT", x + (COLUMN - 34) / 2, -(TOP - 58))
	icon.texture = icon:CreateTexture(nil, "ARTWORK")
	icon.texture:SetAllPoints()
	icon.glow = icon:CreateTexture(nil, "BACKGROUND")
	icon.glow:SetPoint("TOPLEFT", -3, 3)
	icon.glow:SetPoint("BOTTOMRIGHT", 3, -3)
	icon.glow:SetColorTexture(1, 0.82, 0)
	icon:SetScript("OnClick", function()
		if blocked() then return end
		local editing = F.preview == col.form.key
		F:SetPreview(not editing and col.form.key or nil)
		if editing then
			say("Back to your current form.")
		else
			say("Showing your %s bars. Drag abilities onto them, then click the icon again when you're done.", col.form.name)
		end
	end)
	col.icon = icon

	col.label = text(window, "GameFontNormalSmall", COLUMN - 4)
	col.label:SetJustifyH("CENTER")
	col.label:SetWordWrap(false)
	col.label:SetPoint("TOP", icon, "BOTTOM", 0, -4)

	for row, bar in ipairs(F.BARS) do
		local box = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
		box:SetSize(26, 26)
		box:SetPoint("TOPLEFT", x + (COLUMN - 26) / 2, -(TOP + (row - 1) * ROW))
		box:SetScript("OnClick", function(self)
			if blocked() then
				self:SetChecked(not self:GetChecked())
				return
			end
			local on = self:GetChecked()
			local fresh = on and not (F:SavedBar(col.form.key, bar.id) or {}).slots
			local skipped = F:SetOn(col.form, bar, on)
			if not on then
				say("%s stays the same in %s. What you put on it is kept in case you change your mind.", bar.name, col.form.name)
			elseif fresh then
				say("%s now changes in %s, starting as a copy. Click the %s icon to fill it.", bar.name, col.form.name, col.form.name)
			else
				say("%s changes in %s again, just as you left it.", bar.name, col.form.name)
			end
			saySkipped(skipped)
			F:Refresh()
		end)
		col.boxes[row] = box
	end
	return col
end

local function createWindow()
	window = CreateFrame("Frame", "ContextAwareBarsFrame", UIParent, "BackdropTemplate")
	window:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	window:SetBackdropColor(0.06, 0.05, 0.04, 0.95)
	window:SetBackdropBorderColor(0.55, 0.45, 0.3, 1)
	window:SetPoint("CENTER", 0, 120)
	window:SetFrameStrata("HIGH")
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", window.StopMovingOrSizing)
	window:Hide()
	tinsert(UISpecialFrames, "ContextAwareBarsFrame")

	local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	local title = text(window, "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -14)
	title:SetText("Context Aware Bars")
	window.intro = text(window)
	window.intro:SetPoint("TOPLEFT", 16, -40)

	window.rows = {}
	for row, bar in ipairs(F.BARS) do
		local label = text(window)
		label:SetPoint("TOPLEFT", 16, -(TOP + (row - 1) * ROW + 6))
		window.rows[row] = label
		label.bar = bar
	end
	window.columns = {}

	window.message = text(window, "GameFontNormalSmall")
	window.message:SetPoint("BOTTOMLEFT", 16, 46)

	window.copy = button(window, "Start this form over", 160, function()
		if blocked() or not F.preview then return end
		local form = F:GetForm(F.preview)
		StaticPopup_Show("CONTEXTAWAREBARS_COPY", form.name, nil, form)
	end)
	window.copy:SetPoint("BOTTOMLEFT", 14, 14)
	tip(window.copy, "Start this form over", "Replaces everything on the bars you're showing with a copy of your normal "
		.. "bars. Click a form's icon first.")

	window.ranks = button(window, "Update spell ranks", 150, function()
		if blocked() then return end
		local changed = F:UpgradeRanks()
		say(changed == 0 and "Every spell is already at the newest rank you know." or "Updated %d spell%s to the newest rank.",
			changed, changed == 1 and "" or "s")
		F:Refresh()
	end)
	window.ranks:SetPoint("LEFT", window.copy, "RIGHT", 6, 0)
	tip(window.ranks, "Update spell ranks", "Moves every spell on your form bars up to the newest rank you've learned. "
		.. "Skip this if you keep lower ranks on purpose.")

	-- Closing the window ends any preview.
	window:SetScript("OnHide", function()
		StaticPopup_Hide("CONTEXTAWAREBARS_COPY")
		if F.preview then F:SetPreview(nil) end
	end)
end

StaticPopupDialogs.CONTEXTAWAREBARS_COPY = {
	text = "Replace everything on your %s bars with a copy of your normal bars?",
	button1 = YES,
	button2 = NO,
	OnAccept = function(_, form)
		if blocked() then return end
		local skipped = F:CopyBlizzardBars(form)
		say("Your %s bars are a fresh copy of your normal ones.", form.name)
		saySkipped(skipped)
		F:Refresh()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

function F:UpdateSetup()
	if not window or not window:IsShown() then return end
	local forms = self.forms
	local width = math.max(470, LEFT + #forms * COLUMN + 16)
	window:SetSize(width, TOP + #F.BARS * ROW + 84)
	window.intro:SetWidth(width - 50)
	window.message:SetWidth(width - 32)
	window.intro:SetText(#forms == 0
		and "This character has no forms or stances yet. Once you learn one, it shows up here."
		or "Tick a box to give that bar its own abilities in that form. Your normal bars and keys stay as they are.\n"
			.. "Click a form's icon to fill its bars without changing into it.")

	for _, label in ipairs(window.rows) do
		local shown = _G[label.bar.frame]:IsShown()
		label:SetText(label.bar.name .. (shown and "" or " |cff808080(off)|r"))
	end
	for i, form in ipairs(forms) do
		local col = window.columns[i] or createColumn(i)
		window.columns[i] = col
		col.form = form
		col.icon.texture:SetTexture(form.icon)
		col.icon.glow:SetShown(self.preview == form.key)
		col.icon:Show()
		col.label:SetText(form.name)
		col.label:Show()
		tip(col.icon, form.name, form.fallback
			and "Click to show and fill these bars. Any bar you don't tick here uses your Cat Form one."
			or "Click to show and fill these bars.")
		for row, box in ipairs(col.boxes) do
			box:SetChecked(self:IsOn(form.key, F.BARS[row].id))
			box:Show()
		end
	end
	for i = #forms + 1, #window.columns do
		local col = window.columns[i]
		col.icon:Hide()
		col.label:Hide()
		for _, box in ipairs(col.boxes) do box:Hide() end
	end
	window.copy:SetEnabled(self.preview ~= nil)
end

function F:ToggleSetup()
	if not window then createWindow() end
	window:SetShown(not window:IsShown())
	if window:IsShown() then
		say("")
		self:FindForms()
		self:UpdateSetup()
	end
end
