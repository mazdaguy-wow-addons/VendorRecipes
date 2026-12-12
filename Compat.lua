-- WoW Forever compatibility: modern C_* APIs with legacy fallbacks, secret values, rulesets,
-- regional "Name Surname" character names and the character bank tabs.
local _, ns = ...

local C = {}
ns.Compat = C

---True for a value the client hides from addons (Forever, in combat). Comparing, indexing or
---doing arithmetic on it errors, so callers drop it.
local issecretvalue = _G.issecretvalue
function C.IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

---First return of fn(...), or nil when it errors or is secret.
function C.Safe(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, v = pcall(fn, ...)
  if not ok or C.IsSecret(v) then return nil end
  return v
end

C.GetItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
C.GetItemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
C.GetItemCount = C_Item and C_Item.GetItemCount or GetItemCount
C.GetItemSubClassInfo = C_Item and C_Item.GetItemSubClassInfo or GetItemSubClassInfo
C.GetContainerNumSlots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
C.GetContainerItemID = C_Container and C_Container.GetContainerItemID or GetContainerItemID

C.ITEM_CLASS_RECIPE = 9

---NPC ID from a unit's GUID ("Creature-0-...-npcID-spawn"), nil for players, pets and hidden GUIDs.
function C.NpcID(unit)
  local guid = unit and C.Safe(UnitGUID, unit)
  if type(guid) ~= "string" then return nil end
  local unitType, _, _, _, _, npcID = strsplit("-", guid)
  if unitType ~= "Creature" then return nil end
  return tonumber(npcID)
end

---------------------------------------------------------------------------------------------------
-- Skill lines (C_SkillInfo on newer clients, GetSkillLineInfo on classic ones)
---------------------------------------------------------------------------------------------------

---@return table professions [localized skill line name] = rank, for every non-header skill line
function C.SkillLines()
  local lines = {}
  if C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
    if C_SkillInfo.ExpandSkillHeader then
      for i = C_SkillInfo.GetNumSkillLines(), 1, -1 do -- back to front: expanding adds lines after it
        local s = C_SkillInfo.GetSkillLineInfo(i)
        if s and s.isHeader and s.isCollapsed then C_SkillInfo.ExpandSkillHeader(i) end
      end
    end
    for i = 1, C_SkillInfo.GetNumSkillLines() do
      local s = C_SkillInfo.GetSkillLineInfo(i)
      if s and s.name and not s.isHeader then lines[s.name] = s.rank or s.skillRank or 0 end
    end
    return lines
  end
  -- Skill lines under a collapsed header are not returned; expand once (Questie does the same).
  for i = 1, GetNumSkillLines() do
    local _, isHeader, isExpanded = GetSkillLineInfo(i)
    if isHeader and not isExpanded then
      ExpandSkillHeader(0)
      break
    end
  end
  for i = 1, GetNumSkillLines() do
    local name, isHeader, _, rank = GetSkillLineInfo(i)
    if name and not isHeader then lines[name] = rank or 0 end
  end
  return lines
end

---@return integer? subClassID Recipe subclass of the profession a recipe item teaches. Forever files a few
---  under the wrong one (plate Plans: Goregasher Grips as Leatherworking): ns.profession (Data.lua) corrects them.
function C.RecipeSubclass(itemID)
  local _, _, _, _, _, classID, subClassID = C.GetItemInfoInstant(itemID)
  if classID ~= C.ITEM_CLASS_RECIPE or not subClassID then return nil end
  return ns.profession and ns.profession[itemID] or subClassID
end

---@return string? profession Localized profession a recipe item teaches, e.g. "Tailoring"
function C.RecipeProfession(itemID)
  local subClassID = C.RecipeSubclass(itemID)
  if not subClassID then return nil end
  return (C.GetItemSubClassInfo(C.ITEM_CLASS_RECIPE, subClassID))
end

function C.IsRecipe(itemID)
  return select(6, C.GetItemInfoInstant(itemID)) == C.ITEM_CLASS_RECIPE
end

---------------------------------------------------------------------------------------------------
-- Tooltip lines of an item, as rendered for this character: { { text, r, g, b }, ... }
---------------------------------------------------------------------------------------------------

local scanName = "VendorRecipesScanTooltip"
local scanTooltip

function C.ItemTooltipLines(itemID)
  local out = {}
  if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, "item:" .. itemID)
    if ok and type(data) == "table" and type(data.lines) == "table" then
      for i, line in ipairs(data.lines) do
        local c = line.leftColor
        out[i] = { line.leftText, c and c.r or 1, c and c.g or 1, c and c.b or 1 }
      end
      return out
    end
  end
  scanTooltip = scanTooltip or CreateFrame("GameTooltip", scanName, nil, "GameTooltipTemplate")
  scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
  scanTooltip:ClearLines()
  scanTooltip:SetHyperlink("item:" .. itemID)
  for i = 1, scanTooltip:NumLines() do
    local fs = _G[scanName .. "TextLeft" .. i]
    if fs then
      local r, g, b = fs:GetTextColor()
      out[i] = { fs:GetText(), r, g, b }
    end
  end
  return out
end

---------------------------------------------------------------------------------------------------
-- Containers
---------------------------------------------------------------------------------------------------

local BagIndex = Enum and Enum.BagIndex or {}

function C.BagIDs()
  local bags = {}
  for bag = 0, NUM_BAG_SLOTS or 4 do bags[#bags + 1] = bag end
  if BagIndex.ReagentBag then bags[#bags + 1] = BagIndex.ReagentBag end
  return bags
end

-- Forever has character bank tabs (as retail); classic clients the bank + bank bags. Container IDs
-- that don't exist on this client just report 0 slots.
function C.BankIDs()
  local bags, seen = {}, {}
  local function add(id) if id and not seen[id] then seen[id] = true; bags[#bags + 1] = id end end
  for i = 1, 9 do add(BagIndex["CharacterBankTab_" .. i]) end
  add(BagIndex.Bank or BANK_CONTAINER)
  if NUM_BAG_SLOTS and NUM_BANKBAGSLOTS then
    for bag = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do add(bag) end
  end
  return bags
end

---Recipe item IDs in the given containers: [itemID] = true
function C.RecipesIn(bags)
  local found = {}
  for _, bag in ipairs(bags) do
    local slots = C.Safe(C.GetContainerNumSlots, bag) or 0
    for slot = 1, slots do
      local itemID = C.Safe(C.GetContainerItemID, bag, slot)
      if itemID and C.IsRecipe(itemID) then found[itemID] = true end
    end
  end
  return found
end

---------------------------------------------------------------------------------------------------
-- Ruleset and character identity
---------------------------------------------------------------------------------------------------

-- "PvE", "PvP", "RP-PvE", "RP-PvP" or "Hardcore". Forever groups characters (and their regionally
-- unique names) by ruleset rather than by realm.
function C.Ruleset()
  local rules, GameRule = C_GameRules, Enum and Enum.GameRule
  local function on(rule)
    if not (rules and rules.IsGameRuleActive and rule) then return false end
    local ok, active = pcall(rules.IsGameRuleActive, rule)
    return ok and active == true
  end
  if GameRule and on(GameRule.HardcoreRuleset) then return "Hardcore" end
  local rp, pvp = GameRule and on(GameRule.RPRuleset), GameRule and on(GameRule.PvPRuleset)
  return (rp and "RP-" or "") .. (pvp and "PvP" or "PvE")
end

function C.RegionalNames()
  return RegionalUniqueNamesEnabled ~= nil and C.Safe(RegionalUniqueNamesEnabled) == true
end

---@return string group Characters in the same group pool their recipes ("PvE", or "Realm (PvE)" on realm-based clients)
function C.Group()
  if C.RegionalNames() then return C.Ruleset() end
  return (GetRealmName() or "?") .. " (" .. C.Ruleset() .. ")"
end

---@return string name "Name Surname" on Forever, "Name" elsewhere
function C.PlayerName()
  local name, second = UnitName("player")
  if C.RegionalNames() and second and second ~= "" then
    local sep = Constants and Constants.CharacterNameSeparatorConsts
      and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR or " "
    return name .. sep .. second
  end
  return name
end

---Syndicator's key for this character ("Name Surname-PvE" / "Name-Realm"), to read its bag cache.
function C.SyndicatorKey()
  if C.RegionalNames() then
    local r = C.Ruleset()
    -- Syndicator's names (Utilities.GetRegionalRulesetName, 291): RP-PvP is "RPPvP", RP-PvE is "RP"
    local syn = r == "Hardcore" and "HC" or r == "RP-PvP" and "RPPvP" or r == "RP-PvE" and "RP" or r
    return C.PlayerName() .. "-" .. syn
  end
  local name, realm = UnitFullName("player")
  return name .. "-" .. (realm or GetNormalizedRealmName() or "")
end
