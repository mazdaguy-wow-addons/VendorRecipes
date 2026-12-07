-- Learning vendors in game. Forever's database misses vendors and recipes, so every merchant
-- window is read: the recipes it sells, where the vendor stands and whom it serves are saved
-- account-wide (VendorRecipesDB.learned) and merged into ns.vendors / ns.locations, for every
-- character. Recipes the database lists but the vendor never shows (three visits, at least half an
-- hour apart) stop being alerted. Recipes sold in limited supply (ns.limited) never are: they are
-- often sold out, and come back when the vendor restocks.
local ADDON_NAME, ns = ...
local C = ns.Compat
local HBD = LibStub("HereBeDragons-2.0")

local L = {}
ns.Learn = L

local ABSENT_VISITS = 3
local ABSENT_GAP = 30 * 60 -- seconds between two visits that count
local SPAWN_MERGE_YARDS = 30
local MAX_LEARNED_SPAWNS = 10

local staticVendors, staticLocations = {}, {} -- the generated data, before learning
local store -- VendorRecipesDB.learned

local function print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Vendor Recipes|r: " .. msg) end

---------------------------------------------------------------------------------------------------
-- Merging
---------------------------------------------------------------------------------------------------

local function mergeFaction(a, b)
  if not a then return b end
  if not b then return a end
  local out = ""
  if a:find("A", 1, true) or b:find("A", 1, true) then out = out .. "A" end
  if a:find("H", 1, true) or b:find("H", 1, true) then out = out .. "H" end
  return out
end

---@return boolean limited The vendor sells this recipe in limited supply (it can be sold out)
function L.IsLimited(npcID, itemID)
  local stock = ns.limited and ns.limited[npcID]
  return stock ~= nil and stock[itemID] ~= nil
end

local function isDropped(npcID, v, itemID)
  if L.IsLimited(npcID, itemID) then return false end
  local a = v and v.absent and v.absent[itemID]
  return a ~= nil and a.n >= ABSENT_VISITS
end

-- Rebuild one vendor's ns.vendors / ns.locations entry from the generated data plus what was learned.
local function apply(npcID)
  local v = store.vendors[npcID]
  local set = {}
  for _, itemID in ipairs(staticVendors[npcID] or {}) do
    if not isDropped(npcID, v, itemID) then set[itemID] = true end
  end
  if v then for itemID in pairs(v.recipes) do set[itemID] = true end end
  local list = {}
  for itemID in pairs(set) do list[#list + 1] = itemID end
  table.sort(list)
  ns.vendors[npcID] = #list > 0 and list or nil

  local base = staticLocations[npcID]
  local loc = { name = base and base.name or (v and v.name) or ("NPC " .. npcID) }
  loc.faction = mergeFaction(base and base.faction, v and v.faction)
  loc.summoned = base and base.summoned
  if base then for i = 1, #base do loc[i] = base[i] end end
  if v and not loc.summoned then -- a summoned bot isn't there for the next visitor
    for _, s in ipairs(v.spawns) do
      loc[#loc + 1], loc[#loc + 2], loc[#loc + 3] = s[1], s[2], s[3]
    end
  end
  ns.locations[npcID] = loc
end

local function copyStatic()
  for npcID, list in pairs(ns.vendors) do
    local copy = {}
    for i, itemID in ipairs(list) do copy[i] = itemID end
    staticVendors[npcID] = copy
  end
  for npcID, loc in pairs(ns.locations) do
    local copy = { name = loc.name, faction = loc.faction, summoned = loc.summoned }
    for i = 1, #loc do copy[i] = loc[i] end
    staticLocations[npcID] = copy
  end
end

function L.Init(db)
  db.learned = db.learned or {}
  store = db.learned
  store.vendors = store.vendors or {}
  store.names = store.names or {}
  copyStatic()
  for itemID, name in pairs(store.names) do
    if not ns.names[itemID] then ns.names[itemID] = name end
  end
  for npcID in pairs(store.vendors) do apply(npcID) end
end

---------------------------------------------------------------------------------------------------
-- Reading the merchant window
---------------------------------------------------------------------------------------------------

local function merchantItem(index)
  local itemID = C.Safe(GetMerchantItemID, index)
  if not itemID then
    local link = C.Safe(GetMerchantItemLink, index)
    itemID = link and tonumber(link:match("item:(%d+)"))
  end
  local name
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)
    name = ok and type(info) == "table" and info.name or nil
  elseif GetMerchantItemInfo then
    name = C.Safe(GetMerchantItemInfo, index)
  end
  return itemID, name
end

local function playerLetter()
  local f = UnitFactionGroup("player")
  return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

-- A merchant this character can talk to serves its faction; a neutral one (goblins) serves both.
local function vendorFaction()
  local f = C.Safe(UnitFactionGroup, "npc")
  local own = playerLetter()
  if f ~= "Alliance" and f ~= "Horde" then return "AH" end
  return mergeFaction(f == "Alliance" and "A" or "H", own)
end

local function addSpawn(npcID, v)
  local ok, x, y, mapID = pcall(HBD.GetPlayerZonePosition, HBD)
  if not ok or not x or C.IsSecret(x) or C.IsSecret(y) or not mapID then return false end
  local wx, wy, instance = HBD:GetWorldCoordinatesFromZone(x, y, mapID)
  if not wx then return false end
  local loc = ns.locations[npcID]
  if loc then
    for i = 1, #loc, 3 do
      local sx, sy, sInstance = HBD:GetWorldCoordinatesFromZone(loc[i + 1], loc[i + 2], loc[i])
      if sx and sInstance == instance then
        local d = HBD:GetWorldDistance(instance, wx, wy, sx, sy)
        if d and d < SPAWN_MERGE_YARDS then return false end
      end
    end
  end
  if #v.spawns >= MAX_LEARNED_SPAWNS then table.remove(v.spawns, 1) end
  v.spawns[#v.spawns + 1] = { mapID, math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000 }
  return true
end

local visit -- { npcID =, absentCounted = } for the merchant window that is open

local function scan()
  if not visit or not store then return end
  local npcID = visit.npcID
  local count = C.Safe(GetMerchantNumItems) or 0
  if count == 0 then return end

  local seen, complete, names = {}, true, {}
  for i = 1, count do
    local itemID, name = merchantItem(i)
    if not itemID then
      complete = false
    elseif C.IsRecipe(itemID) then
      seen[itemID] = true
      names[itemID] = name
    end
  end

  local known = staticVendors[npcID] ~= nil or store.vendors[npcID] ~= nil
  if not next(seen) and not known then return end -- not a recipe vendor

  local before = {}
  for _, itemID in ipairs(ns.vendors[npcID] or {}) do before[itemID] = true end
  local wasVendor = ns.vendors[npcID] ~= nil

  local v = store.vendors[npcID]
  if not v then
    v = { recipes = {}, absent = {}, spawns = {} }
    store.vendors[npcID] = v
  end
  v.name = C.Safe(UnitName, "npc") or v.name
  v.faction = mergeFaction(v.faction, vendorFaction())
  v.seen = time()
  local static = staticLocations[npcID]
  local moved = not (static and static.summoned) and addSpawn(npcID, v)

  local added = {}
  for itemID in pairs(seen) do
    v.recipes[itemID] = true
    v.absent[itemID] = nil
    if names[itemID] and names[itemID] ~= "" then
      store.names[itemID] = names[itemID]
      ns.names[itemID] = ns.names[itemID] or names[itemID]
    end
    if not before[itemID] then added[#added + 1] = itemID end
  end

  -- Listed but not on sale: counted once per visit, visits at least ABSENT_GAP apart.
  local dropped = 0
  if complete and not visit.absentCounted then
    visit.absentCounted = true
    local now = time()
    for _, itemID in ipairs(staticVendors[npcID] or {}) do
      if L.IsLimited(npcID, itemID) then
        v.absent[itemID] = nil -- sold out, not missing: an older count of it is forgotten too
      elseif not seen[itemID] then
        local a = v.absent[itemID] or { n = 0, t = 0 }
        if now - a.t >= ABSENT_GAP then
          a.n, a.t = a.n + 1, now
          if a.n == ABSENT_VISITS then dropped = dropped + 1 end
        end
        v.absent[itemID] = a
      end
    end
  end

  apply(npcID)
  if #added == 0 and dropped == 0 and not moved and wasVendor then return end
  if ns.onVendorChanged then ns.onVendorChanged(npcID) end

  local total = #(ns.vendors[npcID] or {})
  if not wasVendor then
    print(("learned a new vendor: |cffffd100%s|r sells %d recipe%s."):format(ns.locations[npcID].name, total, total == 1 and "" or "s"))
  elseif #added > 0 then
    local links = {}
    for _, itemID in ipairs(added) do
      local _, link = C.GetItemInfo(itemID)
      links[#links + 1] = link or ("[" .. (ns.names[itemID] or itemID) .. "]")
    end
    print(("|cffffd100%s|r: %d recipe%s added: %s"):format(ns.locations[npcID].name, #added, #added == 1 and "" or "s",
      table.concat(links, " ")))
  end
  if dropped > 0 then
    print(("|cffffd100%s|r doesn't sell %d listed recipe%s here; no longer alerted."):format(ns.locations[npcID].name,
      dropped, dropped == 1 and "" or "s"))
  end
end

local scanQueued = false
local function queueScan()
  if scanQueued then return end
  scanQueued = true
  C_Timer.After(0.3, function()
    scanQueued = false
    scan()
  end)
end

function L.OnMerchantShow()
  local npcID = C.NpcID("npc")
  visit = npcID and { npcID = npcID } or nil
  queueScan()
end

function L.OnMerchantUpdate()
  if visit then queueScan() end
end

function L.OnMerchantClosed()
  if visit then scan() end
  visit = nil
end

---@return integer vendors, integer recipes, integer newVendors
function L.Stats()
  local vendors, recipes, newVendors = 0, 0, 0
  for npcID, v in pairs(store and store.vendors or {}) do
    vendors = vendors + 1
    for _ in pairs(v.recipes) do recipes = recipes + 1 end
    if not staticVendors[npcID] then newVendors = newVendors + 1 end
  end
  return vendors, recipes, newVendors
end

function L.Forget()
  if not store then return end
  wipe(store.vendors)
  wipe(store.names)
end
