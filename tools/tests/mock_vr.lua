
-- (appended to wowmock.lua) WoW Forever as Vendor Recipes sees it.
GetBuildInfo = function() return "1.60.1", "70790", "", 16001 end
M.clock = 1000000
time = function() return M.clock end
function strsplit(sep, s, limit)
  local out, start = {}, 1
  while true do
    if limit and #out == limit - 1 then out[#out + 1] = s:sub(start); break end
    local i = s:find(sep, start, true)
    if not i then out[#out + 1] = s:sub(start); break end
    out[#out + 1] = s:sub(start, i - 1)
    start = i + #sep
  end
  return unpack(out)
end

-- secrets
local SECRET = {}
local function boom() error("attempt to use a secret value", 2) end
local SMT = { __lt = boom, __le = boom, __add = boom, __sub = boom, __mul = boom, __div = boom, __unm = boom,
  __concat = boom, __index = boom, __newindex = boom, __call = boom, __eq = boom }
function M.S(v) return setmetatable({ v = v }, SMT) end
function issecretvalue(v) return type(v) == "table" and getmetatable(v) == SMT end

-- tickers
M.tickers = {}
C_Timer.NewTicker = function(_, fn)
  local t = { fn = fn }
  function t.Cancel() t.cancelled = true end
  t.Cancel = function() t.cancelled = true end
  M.tickers[#M.tickers + 1] = t
  return { Cancel = function() t.cancelled = true end }
end
function M.tick(n)
  for _ = 1, n or 1 do
    for _, t in ipairs(M.tickers) do if not t.cancelled then t.fn() end end
    M.runTimers()
  end
end

-- player
M.player = { first = "Testguy", surname = "Beastweaver", faction = "Alliance" }
M.rules = {}
Enum = Enum or {}
Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Bank = -1,
  CharacterBankTab_1 = 6, CharacterBankTab_2 = 7 }
C_GameRules = { IsGameRuleActive = function(r) return M.rules[r] == true end }
function RegionalUniqueNamesEnabled() return true end
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
function UnitName(u)
  if u == "player" then return M.player.first, M.player.surname end
  if u == "npc" and M.npc then return M.npc.name end
end
function UnitFullName() return M.player.first, M.player.surname end
function GetRealmName() return "91" end
function GetNormalizedRealmName() return "91" end
function UnitClass() return "Hunter", "HUNTER" end
function UnitFactionGroup(u)
  if u == "player" then return M.player.faction end
  if u == "npc" and M.npc then return M.npc.faction end
end
-- the target and raid marks: M.target = npcID; M.marks[npcID] = icon
M.marks = {}
local function unitNpc(u)
  if u == "target" then return M.target end
  if u == "npc" then return M.npc and M.npc.id end
  if u == "mouseover" then return M.hover and M.hover.id end
end
function GetRaidTargetIndex(u) local id = unitNpc(u); return id and M.marks[id] or nil end
function SetRaidTarget() end -- does nothing for addons on Forever (tested in game)
-- Runs a secure button's macro: /targetexact finds a vendor only within reach (M.reach[name] = npcID);
-- /tm puts an icon on the target, toggling it off when it already has that one; /tm 0 takes it off
-- /tm as Blizzard's handler: "[@unit,exists] action; ..." takes the first clause that matches;
-- "N" toggles, "!N" never toggles off, "0" clears
local function tm(args)
  local unit, action
  if not args:find("^%[") then
    unit, action = "target", args
  else
    for clause in (args .. ";"):gmatch("%s*(.-);") do
      local u, a = clause:match("^%[@(%a+),exists%] (%S+)$")
      if not u then error("unexpected /tm clause: " .. clause) end
      if unitNpc(u) then unit, action = u, a break end
    end
  end
  local id = unit and unitNpc(unit)
  if not id then return end
  local keep = action:find("^!") ~= nil
  local icon = tonumber(action:match("^!?(%d)$"))
  if not icon then error("unexpected /tm action: " .. action) end
  if keep and M.marks[id] == icon then return end
  if icon == 0 or (not keep and M.marks[id] == icon) then M.marks[id] = nil else M.marks[id] = icon end
end
function M.runMacro(text)
  for line in (text or ""):gmatch("[^\n]+") do
    local name, args = line:match("^/targetexact (.+)$"), line:match("^/tm (.+)$")
    if line == "/cleartarget" then
      M.target = nil
    elseif name then
      if M.reach[name] then M.target = M.reach[name] end
    elseif args then
      tm(args)
    else
      error("unexpected macro line: " .. line)
    end
  end
end
local baseUnitExists = UnitExists
function UnitExists(u)
  if u == "target" or u == "mouseover" then return unitNpc(u) ~= nil end
  return baseUnitExists(u)
end
M.bindings = {}
function GetBindingKey(action) return M.bindings[action] end
function GetBindingText(key) return key end
function UnitGUID(u)
  if u == "target" and M.target then return ("Creature-0-1-2-3-%d-0001"):format(M.target) end
  if u == "npc" and M.npc then return ("Creature-0-1-2-3-%d-0001"):format(M.npc.id) end
  if u == "mouseover" and M.hover then return M.hover.secret and M.S("x") or ("Creature-0-1-2-3-%d-0001"):format(M.hover.id) end
end
function IsShiftKeyDown() return M.shift end
NUM_BAG_SLOTS = 4

-- skills (modern C_SkillInfo)
M.skills = { { name = "Professions", isHeader = true }, { name = "Leatherworking", rank = 120 }, { name = "Skinning", rank = 120 } }
C_SkillInfo = {
  GetNumSkillLines = function() return #M.skills end,
  GetSkillLineInfo = function(i) local s = M.skills[i]; return s and { name = s.name, isHeader = s.isHeader, rank = s.rank } end,
}

-- items: M.items[id] = { name, sub (recipe subclass) or nil, loaded }
M.items, M.loadCallbacks = {}, {}
M.known, M.req = {}, {}
local SUBCLASS = { "Leatherworking", "Tailoring", "Engineering", "Blacksmithing", "Cooking", "Alchemy", "First Aid", "Enchanting", "Fishing" }
local function idOf(x)
  if type(x) == "number" then return x end
  return tonumber(tostring(x):match("item:(%d+)"))
end
C_Item = {
  GetItemInfo = function(x)
    local it = M.items[idOf(x)]
    if not it or not it.loaded then return nil end
    return it.name, "|cff1eff00|Hitem:" .. idOf(x) .. "|h[" .. it.name .. "]|h|r", 2
  end,
  GetItemInfoInstant = function(x)
    local id = idOf(x); local it = M.items[id]
    if not it then return id, "Misc", "", "", 1, 15, 0 end
    if it.sub then return id, "Recipe", SUBCLASS[it.sub], "", 134939, 9, it.sub end
    return id, "Trade Goods", "", "", 1, 7, 0
  end,
  GetItemCount = function(id) return M.bagCount and M.bagCount[id] or 0 end,
  GetItemSubClassInfo = function(class, sub) if class == 9 then return SUBCLASS[sub] end end,
}
Item = { CreateFromItemID = function(_, id)
  return { ContinueOnItemLoad = function(_, fn) M.loadCallbacks[#M.loadCallbacks + 1] = { id, fn } end }
end }
function M.loadAll()
  for _, it in pairs(M.items) do it.loaded = true end
  local cbs = M.loadCallbacks; M.loadCallbacks = {}
  for _, c in ipairs(cbs) do c[2]() end
end
C_TooltipInfo = { GetHyperlink = function(link)
  local id = idOf(link); local it = M.items[id]
  if not it then return { lines = {} } end
  local lines = { { leftText = it.name, leftColor = { r = 1, g = 1, b = 1 } } }
  if M.req[id] then lines[#lines + 1] = { leftText = M.req[id], leftColor = { r = 1, g = 0.13, b = 0.13 } } end
  if M.known[id] then lines[#lines + 1] = { leftText = ITEM_SPELL_KNOWN, leftColor = { r = 1, g = 0.13, b = 0.13 } } end
  return { lines = lines }
end }
ITEM_MIN_SKILL = "Requires %s (%d)"
ITEM_REQ_REPUTATION = "Requires %s - %s"
ITEM_SPELL_KNOWN = "Already known"
ITEM_QUALITY_COLORS = {}
for q = 0, 6 do ITEM_QUALITY_COLORS[q] = { r = 1, g = 1, b = 1 } end

-- containers: M.bags[bag] = { itemID, ... }
M.bags = {}
C_Container = {
  GetContainerNumSlots = function(bag) return M.bags[bag] and #M.bags[bag] or 0 end,
  GetContainerItemID = function(bag, slot) return M.bags[bag] and M.bags[bag][slot] or nil end,
}

-- spells the character knows (profession specializations): M.spells[spellID] = true
M.spells = {}
function IsPlayerSpell(id) return M.spells[id] == true end

-- merchant: M.merchant = { itemID, ... }
M.merchant = {}
function GetMerchantNumItems() return #M.merchant end
function GetMerchantItemID(i) return M.merchant[i] end
function GetMerchantItemLink(i) return M.merchant[i] and ("item:" .. M.merchant[i]) end
C_MerchantFrame = { GetItemInfo = function(i) local it = M.items[M.merchant[i]]; return { name = it and it.name } end }

-- maps: world coords are map fractions * 1000, every map in instance 0
C_Map = { GetMapInfo = function(id) return { name = "Zone" .. id } end }
C_DateAndTime = { GetCurrentCalendarTime = function() return { year = 2026, month = 11, monthDay = 5, hour = 12 } end }
M.pos = { x = 0.1, y = 0.1, map = 1429 }
local HBD = {
  GetWorldCoordinatesFromZone = function(_, x, y, map) return x * 1000, y * 1000, 0 end,
  GetWorldDistance = function(_, inst, x1, y1, x2, y2) return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) end,
  GetPlayerWorldPosition = function()
    if M.pos.secret then return M.S(1), M.S(1), 0 end
    return M.pos.x * 1000, M.pos.y * 1000, 0
  end,
  GetPlayerZonePosition = function() return M.pos.x, M.pos.y, M.pos.map end,
  GetPlayerZone = function() return M.pos.map end,
}
M.pins = { world = 0, mini = 0 }
local Pins = {
  AddWorldMapIconMap = function(_, _, frame) M.pins.world = M.pins.world + 1; M.lastWorldPin = frame end,
  AddMinimapIconMap = function() M.pins.mini = M.pins.mini + 1 end,
  RemoveWorldMapIcon = function() M.pins.world = M.pins.world - 1 end,
  RemoveMinimapIcon = function() M.pins.mini = M.pins.mini - 1 end,
}
-- the minimap button's libraries: the launcher and LibDBIcon's state are kept in M.button
M.button = { shown = nil }
local LDB = { NewDataObject = function(_, name, obj) M.button.name, M.button.obj = name, obj return obj end }
local DBIcon = {
  Register = function(_, name, obj, s) M.button.registered, M.button.settings = name, s; M.button.shown = not s.hide end,
  Show = function() M.button.shown = true end,
  Hide = function() M.button.shown = false end,
}
LibStub = setmetatable({}, { __call = function(_, name)
  if name == "HereBeDragons-2.0" then return HBD end
  if name == "HereBeDragons-Pins-2.0" then return Pins end
  if name == "LibDataBroker-1.1" then return LDB end
  if name == "LibDBIcon-1.0" then return DBIcon end
end })

-- tooltips capture their lines
M.tipLines = {}
function GameTooltip:AddLine(t) M.tipLines[#M.tipLines + 1] = tostring(t) end
function GameTooltip:AddDoubleLine(a, b) M.tipLines[#M.tipLines + 1] = tostring(a) .. " || " .. tostring(b) end
function GameTooltip:GetUnit() if M.hover then return "x", "mouseover" end end
function GameTooltip:IsShown() return true end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) M.printed[#M.printed + 1] = m end }
function M.popupTexts()
  local out = {}
  local p = VendorRecipesPopup
  if not p or not p._shown then return out end
  for _, t in ipairs(M.texts(p)) do out[#out + 1] = t end
  return out
end
function M.has(list, pat) for _, t in ipairs(list) do if t:find(pat) then return true end end return false end

-- Blizzard's merchant window, 4 buttons: M.tint[button] = { r, g, b }
M.tint = {}
MERCHANT_ITEMS_PER_PAGE = 4
MerchantFrame = CreateFrame("Frame")
MerchantFrame.selectedTab, MerchantFrame.page = 1, 1
for i = 1, 4 do
  _G["MerchantItem" .. i] = CreateFrame("Frame")
  _G["MerchantItem" .. i .. "ItemButton"] = "button" .. i
end
function SetItemButtonTextureVertexColor(button, r, g, b) M.tint[button] = { r, g, b } end
function SetItemButtonNameFrameVertexColor() end
function MerchantFrame_UpdateMerchantInfo() M.tint = {} end
MerchantFrame_Update = function() MerchantFrame_UpdateMerchantInfo() end

-- DaylightUI's plugin API, as far as its vendor window's tiles go (its API.md, "shoptile")
local function region(setter) return { [setter] = function(self, r, g, b) self.color = { r, g, b } end } end
M.daylight = { tiles = {}, handlers = {} }
DaylightUI = { API = { major = 1, minor = 33,
  On = function(event, fn) M.daylight.handlers[event] = fn end,
  ShopItem = function(t) return t.tab, t.index, t.id, t.id and ("item:" .. t.id) end,
  GetPart = function(t, part) return t[part] end,
  Frames = function()
    local i = 0
    return function() i = i + 1; return M.daylight.tiles[i] end
  end,
} }
function M.daylight.tile(id, tab)
  local t = { id = id, tab = tab or "buy", icon = region("SetVertexColor"), name = region("SetTextColor") }
  M.daylight.tiles[#M.daylight.tiles + 1] = t
  return t
end
-- a fill: DaylightUI paints the tile its own way, then reports it
function M.daylight.fill(t, isPreview, kind)
  t.icon.color, t.name.color = nil, nil
  M.daylight.handlers.FrameStyled(kind or "shoptile", t, "buy:1", isPreview or false)
end
