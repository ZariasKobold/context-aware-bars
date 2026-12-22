-- Context Aware Bars
-- Core: namespace, saved variables, the /cab command, and events.

-- Globals this addon creates, on purpose (everything else lives on the namespace F):
--   ContextAwareBarsCharDB                     saved variables (per character)
--   SLASH_CONTEXTAWAREBARS1/2/3, SlashCmdList the /cab, /contextbars, and /formbars commands
--   ContextAwareBars_OnCompartmentClick        addon compartment entry (TOC)
--   ContextAwareBarsFrame                      the setup window (Escape closes it)
--   ContextAwareBarsBar<n>, ...Button<i>       our bars; key bindings need named buttons

local ADDON, F = ...

F.version = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "dev"

function F:Print(fmt, ...)
	local msg = select("#", ...) > 0 and string.format(fmt, ...) or fmt
	print("|cff66ccffContext Aware Bars|r " .. msg)
end

-- Secret values can be passed around but not compared or truth-tested. Returns nil for one.
function F:Readable(value)
	if type(issecretvalue) == "function" and issecretvalue(value) then return nil end
	return value
end

------------------------------------------------------------------------
-- Refreshing: rebuilding our bars is only allowed out of combat
------------------------------------------------------------------------

local queued = false

-- Rebuild soon (many events can ask in one frame), or when combat ends.
function F:QueueRefresh()
	if queued then return end
	queued = true
	C_Timer.After(0, function()
		queued = false
		F:Refresh()
	end)
end

function F:Refresh()
	if not self.db then return end
	if InCombatLockdown() then
		self.pending = true
		return
	end
	self.pending = false
	self:FindForms()
	self:BuildBars()
	if self.UpdateSetup then self:UpdateSetup() end
end

------------------------------------------------------------------------
-- /cab
------------------------------------------------------------------------

SLASH_CONTEXTAWAREBARS1 = "/cab"
SLASH_CONTEXTAWAREBARS2 = "/contextbars"
SLASH_CONTEXTAWAREBARS3 = "/formbars" -- its name before v0.4.0
SlashCmdList.CONTEXTAWAREBARS = function(msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "status" then
		F:PrintStatus()
	elseif msg == "glow" then
		F:TestGlow()
		F:Print("Glowing for 5 seconds (only form bars that are showing right now).")
	elseif msg == "help" then
		F:Print("|cffffd100/cab|r: choose which bars change with your form.  "
			.. "|cffffd100/cab status|r: what the addon sees right now.  "
			.. "|cffffd100/cab glow|r: see the \"use me now\" glow.")
	else
		F:ToggleSetup()
	end
end

function ContextAwareBars_OnCompartmentClick()
	F:ToggleSetup()
end

-- For bug reports: the forms the game lists, and what each bar is doing.
function F:PrintStatus()
	self:Print("v%s. Form number right now: %s.", F.version, tostring(F:Readable(GetShapeshiftForm()) or "hidden"))
	for _, form in ipairs(self.forms or {}) do
		self:Print("%s (%s), shown when %s", form.name, form.key, form.condition)
	end
	for _, header in ipairs(self.headers or {}) do
		self:Print("%s: %s", header.bar.name, header.live and ("showing form bar " .. tostring(header.state)) or "Blizzard's")
	end
	if self.pending then self:Print("Changes are waiting for combat to end.") end
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local events = CreateFrame("Frame")
local handlers = {}

function handlers.ADDON_LOADED(name)
	if name ~= ADDON then return end
	ContextAwareBarsCharDB = ContextAwareBarsCharDB or {}
	F.db = ContextAwareBarsCharDB
	F.db.version = F.db.version or 1
	F.db.forms = F.db.forms or {}
end

-- Before v0.4.0 this was a separate addon folder, Form Bars Forever, with its own saved
-- variables. If they're loaded, bring them over once.
function F:ImportOldBars(old)
	if type(old) ~= "table" or type(old.forms) ~= "table" or next(self.db.forms) then return false end
	self.db.forms = CopyTable(old.forms)
	return true
end

function handlers.PLAYER_LOGIN()
	if F:ImportOldBars(FormBarsForeverCharDB) then
		F:Print("Brought over the bars you set up in Form Bars Forever.")
	end
	F:WatchEditors()
	F:Refresh()
end

-- Fires just before the lockdown starts: the last chance to stop previewing another form.
function handlers.PLAYER_REGEN_DISABLED()
	if F.preview then
		F.preview = nil
		F:Refresh()
	end
end

function handlers.PLAYER_REGEN_ENABLED()
	if F.pending then F:Refresh() end
end

local function queue() F:QueueRefresh() end
handlers.PLAYER_ENTERING_WORLD = queue
handlers.UPDATE_SHAPESHIFT_FORMS = queue
handlers.UPDATE_BINDINGS = queue
handlers.UPDATE_MACROS = queue
handlers.SPELLS_CHANGED = queue
handlers.EDIT_MODE_LAYOUTS_UPDATED = queue
handlers.UI_SCALE_CHANGED = queue
handlers.DISPLAY_SIZE_CHANGED = queue

for event in pairs(handlers) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
