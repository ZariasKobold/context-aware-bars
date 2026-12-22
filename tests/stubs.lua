-- A small stand-in for the game: frames with attributes, secure snippets, state drivers, key
-- overrides, and combat lockdown (insecure changes to protected frames error in combat).
Game = { form = 0, stealth = false, vehicle = false, combat = false, secure = false, slots = {},
  bindings = {}, overrides = {}, cursor = nil, macros = {}, messages = {}, now = 0, class = "DRUID",
  forms = { { "bear", 5487 }, { "cat", 768 } }, known = {}, newest = {}, levels = {}, timers = {} }

local function guard(f, what)
  if f.protected and Game.combat and not Game.secure then error("blocked in combat: " .. what, 3) end
end

local M = {}
local meta = { __index = function(_, k)
  if M[k] then return M[k] end
  if type(k) == "string" and k:match("^[A-Z]") then return function() end end
end }
function M:GetName() return self.name end
function M:SetAttribute(k, v)
  guard(self, "SetAttribute " .. k)
  self.attrs[k] = v
  local id = k:match("^state%-(.+)")
  if id and self.attrs["_onstate-" .. id] then
    local was = Game.secure
    Game.secure = true
    local fn = assert(loadstring("local self, stateid, newstate = ... " .. self.attrs["_onstate-" .. id]))
    fn(self, id, v)
    Game.secure = was
  end
end
function M:GetAttribute(k) return self.attrs[k] end
function M:GetFrameRef(k) return self.refs[k] end
function M:CallMethod(name, ...)
  local was = Game.secure
  Game.secure = false
  self[name](self, ...)
  Game.secure = was
end
function M:ClearBindings()
  guard(self, "ClearBindings")
  for k, v in pairs(Game.overrides) do if v.owner == self then Game.overrides[k] = nil end end
end
function M:SetBindingClick(_, key, target, button)
  guard(self, "SetBindingClick")
  Game.overrides[key] = { owner = self, target = target:GetName(), button = button }
end
function M:Show() guard(self, "Show"); self.shown = true end
function M:Hide() guard(self, "Hide"); self.shown = false end
function M:SetShown(v) guard(self, "SetShown"); self.shown = v and true or false end
function M:IsShown() return self.shown end
function M:SetAlpha(v) self.alpha = v end
function M:EnableMouse(v) guard(self, "EnableMouse"); self.mouse = v end
function M:SetPoint() guard(self, "SetPoint") end
function M:SetScale(v) guard(self, "SetScale"); self.scale = v end
function M:SetFrameLevel() guard(self, "SetFrameLevel") end
function M:SetFrameStrata() guard(self, "SetFrameStrata") end
function M:GetFrameLevel() return 5 end
function M:GetEffectiveScale() return self.effective or 1 end
function M:SetScript(k, fn) self.scripts[k] = fn end
function M:HookScript(k, fn) self.scripts[k] = fn end
function M:GetWidth() return self.width or 560 end
function M:GetStringWidth() return 60 end
function M:SetText(v) self.text = v end
function M:SetTexture(v) self.texture = v end
function M:SetChecked(v) self.checked = v and true or false end
function M:GetChecked() return self.checked end
function M:RegisterEvent(e) self.events[e] = true end
local all = {}
local function new(name, protected, template)
  local f = setmetatable({ name = name, attrs = {}, refs = {}, scripts = {}, events = {}, shown = true,
    alpha = 1, mouse = true, protected = protected }, meta)
  all[#all + 1] = f
  if name then _G[name] = f end
  if template == "ActionButtonSpellAlertTemplate" then
    f.ProcStartAnim = { Play = function() Game.plays = Game.plays + 1 end, Stop = function() end }
    f.ProcLoop = { Stop = function() end }
  end
  return f
end
function M:CreateTexture() return new() end
function M:CreateMaskTexture() return new() end
function M:CreateFontString() return new() end
CreateFrame = function(_, name, _, template) return new(name, template and template:match("Secure") ~= nil, template) end
function Fire(event, ...)
  for _, f in ipairs(all) do if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end end
  while #Game.timers > 0 do table.remove(Game.timers, 1)() end
end

SecureHandlerSetFrameRef = function(f, k, ref) f.refs[k] = ref end
SecureHandlerWrapScript = function(f, _, _, body) f.wrapped = body end
local drivers = {}
-- Understands what F.Driver writes: "[a][b] value; [c,d] value; value".
local function holds(cond)
  for part in cond:gmatch("[^,]+") do
    local n = part:match("^form:(%d+)$")
    if n then if Game.form ~= tonumber(n) then return false end
    elseif part == "stealth" then if not Game.stealth then return false end
    elseif part == "vehicleui" then if not Game.vehicle then return false end
    elseif part == "overridebar" or part == "possessbar" or part == "shapeshift" then return false
    else error("unknown condition " .. part) end
  end
  return true
end
local function parse(driver)
  for clause in driver:gmatch("[^;]+") do
    local conds, value = clause:match("^%s*(.-)%s*(%w+)%s*$")
    if conds == "" then return tonumber(value) end
    for c in conds:gmatch("%[(.-)%]") do if holds(c) then return tonumber(value) end end
  end
end
local function drive(f)
  local v = parse(drivers[f])
  if f.attrs["state-form"] ~= v then
    Game.secure = true
    f:SetAttribute("state-form", v)
    Game.secure = false
  end
end
RegisterStateDriver = function(f, _, driver) drivers[f] = driver; drive(f) end
UnregisterStateDriver = function(f) drivers[f] = nil end
function Shift(form, stealth)
  Game.form, Game.stealth = form, stealth or false
  for f in pairs(drivers) do drive(f) end
end

UIParent = new("UIParent")
UIErrorsFrame, GameTooltip = new("UIErrorsFrame"), new("GameTooltip")
EditModeManagerFrame, QuickKeybindFrame = new("EditModeManagerFrame"), new("QuickKeybindFrame")
EditModeManagerFrame.shown, QuickKeybindFrame.shown = false, false
for frame, prefix in pairs({ MainActionBar = "ActionButton", MultiBarBottomLeft = "MultiBarBottomLeftButton",
  MultiBarBottomRight = "MultiBarBottomRightButton", MultiBarRight = "MultiBarRightButton",
  MultiBarLeft = "MultiBarLeftButton", MultiBar5 = "MultiBar5Button", MultiBar6 = "MultiBar6Button",
  MultiBar7 = "MultiBar7Button" }) do
  new(frame, true).numButtonsShowable = 12
  for i = 1, 12 do new(prefix .. i, true) end
end

InCombatLockdown = function() return Game.combat end
UnitClass = function() return Game.class, Game.class end
GetNumShapeshiftForms = function() return #Game.forms end
GetShapeshiftFormInfo = function(i) return "icon" .. i, Game.form == i, true, Game.forms[i][2] end
GetShapeshiftForm = function() return Game.form end
GetActionInfo = function(slot) local s = Game.slots[slot]; if s then return s[1], s[2] end end
C_ActionBar = { GetActionText = function(slot) local s = Game.slots[slot]; return s and s[3] end }
GetBindingKey = function(name) return unpack(Game.bindings[name] or {}) end
GetBindingText = function(k) return k end
GetCursorInfo = function() if Game.cursor then return unpack(Game.cursor, 1, 4) end end
ClearCursor = function() Game.cursor = nil end
GetMacroIndexByName = function(n) for i, m in ipairs(Game.macros) do if m == n then return i end end return 0 end
GetMacroInfo = function(i) if Game.macros[i] then return Game.macros[i], "macroicon", "" end end
GetMacroSpell = function() end
GetMacroItem = function() end
PickupMacro = function(i) Game.cursor = { "macro", i } end
C_Spell = setmetatable({
  GetSpellName = function(id) return ({ [5487] = "Bear Form", [9634] = "Dire Bear Form", [768] = "Cat Form", [5215] = "Prowl", [6783] = "Prowl", [1784] = "Stealth" })[id] or ("Spell " .. (Game.newest[id] and "ranked" or id)) end,
  GetSpellTexture = function(id) return "tex" .. id end,
  PickupSpell = function(id) Game.cursor = { "spell", 1, "spell", id } end,
  GetSpellInfo = function(name) if name == "Spell ranked" then local _, n = next(Game.newest); return { spellID = n } end end,
  GetSpellLevelLearned = function(id) return Game.levels[id] end,
  IsSpellUsable = function() return true, false end,
  GetSpellDisplayCount = function() return "" end,
}, { __index = function() return function() end end })
Game.glow, Game.plays = {}, 0
C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return Game.glow[id] == true end }
C_SpellBook = { IsSpellKnown = function(id) return Game.known[id] == true end }
C_Item = setmetatable({ GetItemIconByID = function(id) return "item" .. id end, IsUsableItem = function() return true end,
  PickupItem = function(id) Game.cursor = { "item", id } end }, { __index = function() return function() end end })
C_Container = { GetItemCooldown = function() return 0, 0, 1 end }
C_Timer = { After = function(_, fn) Game.timers[#Game.timers + 1] = fn end }
GetTime = function() return Game.now end
GetCVar = function() return "0" end
GetCVarBool = function() return false end
IsModifiedClick = function() return false end
CopyTable = function(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
tinsert = table.insert
print = function(m) Game.messages[#Game.messages + 1] = m end
SlashCmdList, UISpecialFrames, StaticPopupDialogs = {}, {}, {}
StaticPopup_Show, StaticPopup_Hide = function() end, function() end
YES, NO = "Yes", "No"
