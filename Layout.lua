-- What you've set up: which bars change in which forms, and what's on them.
-- db.forms[formKey].bars[barID] = { on = true, slots = { [1..12] = action } }
-- A bar that isn't on for a form shows Blizzard's bar. Turning one off keeps its slots.

local _, F = ...

-- Blizzard's bars. `page` is where a bar's action slots start (12 to a page).
F.BARS = {
	{ id = 1, name = "Action Bar 1", frame = "MainActionBar", button = "ActionButton", page = 1, binding = "ACTIONBUTTON" },
	{ id = 2, name = "Action Bar 2", frame = "MultiBarBottomLeft", page = 6, binding = "MULTIACTIONBAR1BUTTON" },
	{ id = 3, name = "Action Bar 3", frame = "MultiBarBottomRight", page = 5, binding = "MULTIACTIONBAR2BUTTON" },
	{ id = 4, name = "Action Bar 4", frame = "MultiBarRight", page = 3, binding = "MULTIACTIONBAR3BUTTON" },
	{ id = 5, name = "Action Bar 5", frame = "MultiBarLeft", page = 4, binding = "MULTIACTIONBAR4BUTTON" },
	{ id = 6, name = "Action Bar 6", frame = "MultiBar5", page = 13, binding = "MULTIACTIONBAR5BUTTON" },
	{ id = 7, name = "Action Bar 7", frame = "MultiBar6", page = 14, binding = "MULTIACTIONBAR6BUTTON" },
	{ id = 8, name = "Action Bar 8", frame = "MultiBar7", page = 15, binding = "MULTIACTIONBAR7BUTTON" },
}
F.NUM_BUTTONS = 12

function F:SavedBar(formKey, barID, create)
	local form = self.db.forms[formKey]
	if not form then
		if not create then return nil end
		form = { bars = {} }
		self.db.forms[formKey] = form
	end
	if not form.bars[barID] and create then form.bars[barID] = { on = false } end
	return form.bars[barID]
end

function F:IsOn(formKey, barID)
	local saved = self:SavedBar(formKey, barID)
	return saved ~= nil and saved.on == true
end

-- The saved bar a form shows, or nil for Blizzard's. Prowl uses Cat's until it has its own.
function F:LiveBar(form, barID)
	if self:IsOn(form.key, barID) then return self:SavedBar(form.key, barID) end
	if form.fallback and self:IsOn(form.fallback, barID) then return self:SavedBar(form.fallback, barID) end
end

local function copySlots(slots)
	local out = {}
	for i, action in pairs(slots) do out[i] = CopyTable(action) end
	return out
end

-- Blizzard's bar as it is now. Returns the slots, and how many things couldn't be copied.
function F:ReadBlizzardBar(form, bar)
	local first = (bar.page - 1) * F.NUM_BUTTONS + 1
	local function read(from)
		local slots, skipped = {}, 0
		for i = 1, F.NUM_BUTTONS do
			local action, unsupported = F.FromSlot(from + i - 1)
			slots[i] = action
			if unsupported then skipped = skipped + 1 end
		end
		return slots, skipped
	end
	-- Blizzard gives some forms their own Bar 1. Start from that one if there's anything on it.
	if bar.id == 1 and form.slot then
		local slots, skipped = read(form.slot)
		if next(slots) or skipped > 0 then return slots, skipped end
	end
	return read(first)
end

-- Turn a bar on or off for a form. The first time, it starts as a copy of what you see now.
-- Returns how many things couldn't be copied.
function F:SetOn(form, bar, on)
	local saved = self:SavedBar(form.key, bar.id, true)
	local skipped = 0
	if on and not saved.slots then
		local fallback = form.fallback and self:SavedBar(form.fallback, bar.id)
		if fallback and fallback.on and fallback.slots then
			saved.slots = copySlots(fallback.slots)
		else
			saved.slots, skipped = self:ReadBlizzardBar(form, bar)
		end
	end
	saved.on = on and true or false
	return skipped
end

-- Start a form over from Blizzard's bars (only the bars that are on).
function F:CopyBlizzardBars(form)
	local skipped = 0
	for _, bar in ipairs(F.BARS) do
		local saved = self:SavedBar(form.key, bar.id)
		if saved and saved.on then
			local n
			saved.slots, n = self:ReadBlizzardBar(form, bar)
			skipped = skipped + n
		end
	end
	return skipped
end

-- Move every spell on your form bars up to the newest rank you know. Returns how many changed.
function F:UpgradeRanks()
	local changed = 0
	for _, form in pairs(self.db.forms) do
		for _, saved in pairs(form.bars) do
			for _, action in pairs(saved.slots or {}) do
				local newer = action.type == "spell" and F.NewerRank(action.id)
				if newer then
					action.id = newer
					changed = changed + 1
				end
			end
		end
	end
	return changed
end
