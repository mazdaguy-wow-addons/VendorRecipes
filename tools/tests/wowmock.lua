-- A small mock of the WoW client API, enough to load and drive Beast Trainer.
M = { printed = {}, sounds = {}, timers = {}, frames = {}, bought = {}, closedTrainer = 0 }

function print(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
  local line = table.concat(parts, " "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  M.printed[#M.printed + 1] = line
end

time = os.time
function strtrim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
function hooksecurefunc(a, b, c)
  if type(a) == "table" then
    local orig = a[b]
    a[b] = function(...) local r = { orig(...) }; c(...); return unpack(r) end
  else
    local orig = _G[a]
    _G[a] = function(...) local r = { orig(...) }; b(...); return unpack(r) end
  end
end

C_Timer = { After = function(_, fn) M.timers[#M.timers + 1] = fn end }
function M.runTimers()
  for _ = 1, 20 do
    local list = M.timers
    if #list == 0 then return end
    M.timers = {}
    for _, fn in ipairs(list) do fn() end
  end
end

---------------------------------------------------------------------------
-- frames
---------------------------------------------------------------------------
local Obj = {}
local registry = {}
local function noop() end
local mt = { __index = function(t, k)
  local m = Obj[k]
  if m then return m end
  -- like a real frame: unset data fields (lowercase) are nil; unknown methods do nothing
  if type(k) == "string" and k:find("^%l") then return nil end
  return noop
end }

function M.new(kind, name, parent)
  local o = setmetatable({ _kind = kind, _name = name, _parent = parent, _shown = true, _scripts = {}, _text = "",
    _alpha = 1, _scale = 1, _w = 100, _h = 100, _enabled = true, _checked = false, _regions = {}, _events = {},
    _children = {} }, mt)
  if kind == "Frame" or kind == "Button" or kind == "CheckButton" or kind == "ScrollFrame" or kind == "EditBox"
      or kind == "StatusBar" or kind == "Slider" then
    registry[#registry + 1] = o
  end
  if parent and rawget(parent, "_children") then parent._children[#parent._children + 1] = o end
  if name then _G[name] = o end
  return o
end

function Obj:GetName() return self._name end
function Obj:GetParent() return rawget(self, "_parent") end
function Obj:SetParent(p) self._parent = p end
function Obj:IsShown() return self._shown end
function Obj:IsVisible()
  local f = self
  while f do
    if not f._shown then return false end
    f = rawget(f, "_parent")
  end
  return true
end
function Obj:Show()
  if self._shown then return end
  self._shown = true
  if self._scripts.OnShow then self._scripts.OnShow(self) end
end
function Obj:Hide()
  if not self._shown then return end
  self._shown = false
  if self._scripts.OnHide then self._scripts.OnHide(self) end
end
function Obj:SetShown(v) if v then self:Show() else self:Hide() end end
function Obj:SetScript(k, fn) self._scripts[k] = fn end
function Obj:GetScript(k) return self._scripts[k] end
function Obj:HookScript(k, fn)
  local old = self._scripts[k]
  self._scripts[k] = function(...) if old then old(...) end fn(...) end
end
function Obj:SetText(t) self._text = t == nil and "" or tostring(t) end
function Obj:GetText() return self._text end
function Obj:SetAlpha(a) self._alpha = a end
function Obj:GetAlpha() return self._alpha end
function Obj:SetScale(s) self._scale = s end
function Obj:GetScale() return self._scale end
function Obj:GetEffectiveScale() return 1 end
function Obj:SetSize(w, h) self._w, self._h = w, h end
function Obj:SetWidth(w) self._w = w end
function Obj:SetHeight(h) self._h = h end
function Obj:GetWidth() return self._w end
function Obj:GetHeight() return self._h end
function Obj:GetSize() return self._w, self._h end
function Obj:GetStringWidth() return #self._text * 6 end
function Obj:GetFontString() return self end -- a button's label: its own text here
function Obj:GetStringHeight() return 12 end
function Obj:SetAttribute(k, v) self._attrs = rawget(self, "_attrs") or {}; self._attrs[k] = v end
function Obj:GetAttribute(k) local a = rawget(self, "_attrs"); return a and a[k] end
function Obj:GetCenter() return 100, 100 end
function Obj:GetFrameLevel() return rawget(self, "_level") or 1 end
function Obj:SetFrameLevel(l) self._level = l end
function Obj:EnableMouse(v) self._mouse = v and true or false end
function Obj:IsMouseEnabled() return rawget(self, "_mouse") or false end
function Obj:EnableMouseWheel(v) self._wheel = v and true or false end
function Obj:IsMouseWheelEnabled() return rawget(self, "_wheel") or false end
local FRAMEKINDS = { Frame = 1, Button = 1, CheckButton = 1, ScrollFrame = 1, EditBox = 1, StatusBar = 1, Slider = 1 }
function Obj:GetChildren()
  local out = {}
  for _, f in ipairs(registry) do
    if rawget(f, "_parent") == self and FRAMEKINDS[f._kind] then out[#out + 1] = f end
  end
  return unpack(out)
end
function Obj:GetLeft() return 10 end
function Obj:GetTop() return 700 end
function Obj:SetPoint(...) self._point = { ... } end
function Obj:ClearAllPoints() self._point = nil end
function Obj:GetPoint() if self._point then return unpack(self._point) end return "CENTER", nil, "CENTER", 0, 0 end
function Obj:GetRegions() return unpack(self._regions) end
function Obj:IsMouseOver() return false end
function Obj:Enable() self._enabled = true end
function Obj:Disable() self._enabled = false end
function Obj:SetEnabled(v) self._enabled = v and true or false end
function Obj:IsEnabled() return self._enabled end
function Obj:SetChecked(v) self._checked = v and true or false end
function Obj:GetChecked() return self._checked end
function Obj:Click() if self._scripts.OnClick then self._scripts.OnClick(self, "LeftButton") end end
function Obj:HasFocus() return false end
function Obj:SetTexture(t) self._texture = t end
function Obj:GetID() return 42 end
function Obj:RegisterEvent(e) self._events[e] = true end
function Obj:UnregisterEvent(e) self._events[e] = nil end
function Obj:CreateTexture(name) local t = M.new("Texture", name, self); self._regions[#self._regions + 1] = t; return t end
function Obj:CreateFontString(name) local t = M.new("FontString", name, self); self._regions[#self._regions + 1] = t; return t end
function Obj:CreateAnimationGroup() return M.new("AnimationGroup", nil, self) end
function Obj:CreateAnimation() return M.new("Animation", nil, self) end
function Obj:Play()
  -- animations finish at once
  if self._scripts.OnPlay then self._scripts.OnPlay(self) end
  if self._scripts.OnFinished then self._scripts.OnFinished(self) end
end
function Obj:SetFontObject(f) self._font = f end
function Obj:SetTextColor(r, g, b) self._color = { r, g, b } end

function CreateFrame(kind, name, parent)
  local f = M.new(kind, name, parent)
  -- frames start shown; templates such as UIPanelScrollFrameTemplate have no extra parts here
  return f
end

function EnumerateFrames(after)
  local i = 0
  if after then
    for k, f in ipairs(registry) do if f == after then i = k end end
  end
  return registry[i + 1]
end

function M.fire(event, ...)
  for _, f in ipairs(registry) do
    if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
  end
end

-- every shown font string's text under a frame, in creation order
function M.texts(root)
  local out = {}
  local function walk(o)
    if not o._shown then return end
    if o._kind == "FontString" and o._text ~= "" then out[#out + 1] = o._text end
    for _, c in ipairs(o._children) do walk(c) end
  end
  walk(root)
  return out
end

UIParent = M.new("Frame", "UIParent")
UIParent._w, UIParent._h = 1920, 1080
GameTooltip = M.new("GameTooltip", "GameTooltip", UIParent)
UISpecialFrames = {}
SOUNDKIT = { LEVEL_UP = 888, IG_QUEST_LIST_COMPLETE = 878, READY_CHECK = 8960, RAID_WARNING = 8959 }
function PlaySound(id) M.sounds[#M.sounds + 1] = "kit:" .. tostring(id) end
function PlaySoundFile(id) M.sounds[#M.sounds + 1] = "file:" .. tostring(id); return true end
function GetCursorPosition() return 0, 0 end
function SetPortraitTexture() end
function GetBuildInfo() return "1.15.8", "99999", "", 11508 end
ERR_LEARN_ABILITY_S = "You have learned a new ability: %s."
ERR_LEARN_SPELL_S = "You have learned a new spell: %s."
CLOSE, TRAIN = "Close", "Train"

Settings = {
  RegisterCanvasLayoutCategory = function(panel, name) local c = M.new("Category"); c.panel = panel; return c end,
  RegisterAddOnCategory = function(c) M.category = c end,
  OpenToCategory = function() M.category.panel:Show() end,
}
C_AddOns = {
  IsAddOnLoaded = function() return false end,
  GetAddOnInfo = function(n) return n, n, "", false, "MISSING" end,
  GetAddOnMetadata = function(_, k) if k == "Version" then return "3.0.0" end end,
}

-- the hunter and pet
M.player = { level = 30 }
M.pet = { name = "Kitty", level = 24, family = "Cat", spells = {} } -- spells: { {name, sub, spellID} }
function UnitClass() return "Hunter", "HUNTER" end
function UnitLevel(u) if u == "player" then return M.player.level end if u == "pet" then return M.pet.level end end
function UnitName(u) if u == "pet" then return M.pet.name end if u == "npc" then return M.npc end return "Me" end
function UnitExists(u) if u == "npc" then return M.npc ~= nil end return true end
function UnitIsUnit() return false end
function UnitCreatureFamily(u) if u == "pet" then return M.pet.family end end
function GetPetHappiness() return 3, 125 end
function GetPetExperience() return 100, 1000 end
SlashCmdList = {}

-- minimap and combat
M.combat = false
function InCombatLockdown() return M.combat end
function GetCursorPosition() return M.cursorX or 0, M.cursorY or 0 end
Minimap = M.new("Frame", "Minimap", UIParent)

M.now = 100
function GetTime() return M.now end
function debugstack() return "[Interface/AddOns/SomeAddon/File.lua]:12: in function <SomeAddon/File.lua:10>\n[C]: in ?" end

-- LibStub with stand-ins for LibDataBroker and LibDBIcon (the real libraries aren't loaded)
M.ldb, M.icons = {}, {}
local libs = {
  ["LibDataBroker-1.1"] = { NewDataObject = function(_, name, obj) M.ldb[name] = obj; return obj end },
  ["LibDBIcon-1.0"] = {
    Register = function(_, name, obj, db) M.icons[name] = { obj = obj, db = db, shown = not db.hide } end,
    Show = function(_, name) M.icons[name].shown = true end,
    Hide = function(_, name) M.icons[name].shown = false end,
    Refresh = function(_, name, db) M.icons[name].refreshed = (M.icons[name].refreshed or 0) + 1 end,
  },
}
LibStub = setmetatable({}, { __call = function(_, name) return libs[name] end })

function Obj:GetEffectiveAlpha()
  local a, f = 1, self
  while f do a = a * (rawget(f, "_alpha") or 1); f = rawget(f, "_parent") end
  return a
end
