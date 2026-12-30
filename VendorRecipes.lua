local ADDON_NAME, ns = ...
local C = ns.Compat

local GetItemInfo = C.GetItemInfo
local GetItemInfoInstant = C.GetItemInfoInstant

-- "Requires %s (%d)" -> "^Requires .+ %(%d+%)$", so the recipe's own skill/rep lines can be
-- told apart from the requirements of the item it crafts.
local function formatToPattern(fmt)
  local pattern = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
  pattern = pattern:gsub("%%s", ".+"):gsub("%%d", "%%d+")
  return "^" .. pattern .. "$"
end
local SKILL_PATTERN = formatToPattern(ITEM_MIN_SKILL)
local REP_PATTERN = formatToPattern(ITEM_REQ_REPUTATION)

local STATUS_KNOWN, STATUS_LEARNABLE, STATUS_BLOCKED, STATUS_LOADING = 1, 2, 3, 4

-- Reading a tooltip makes the client build a table of all its lines, which then waits for the
-- garbage collector (and counts as this addon's memory). Vendors' tooltips, the Mark key, the
-- popup and the pins ask for the same recipes again and again, so every answer is kept until
-- something can change it (ns.forgetRecipeStatus): learning a recipe, a profession or its skill
-- going up, a reputation going up.
local statusCache = {}      -- [itemID] = status (never STATUS_LOADING)
local requirementCache = {} -- [itemID] = the unmet requirement line, for STATUS_BLOCKED

---Read the recipe's tooltip the way the client renders it for this character.
---@return integer status
---@return string? requirement The unmet requirement line, for STATUS_BLOCKED
local function getRecipeStatus(itemID)
  local cached = statusCache[itemID]
  if cached then return cached, requirementCache[itemID] end
  if not GetItemInfo(itemID) then return STATUS_LOADING end

  local blocked
  local lines = C.ItemTooltipLines(itemID)
  for i = 2, #lines do
    local text, r, g, b = lines[i][1], lines[i][2], lines[i][3], lines[i][4]
    if text == ITEM_SPELL_KNOWN then
      statusCache[itemID], requirementCache[itemID] = STATUS_KNOWN, nil
      if ns.Characters then ns.Characters.MarkKnown(itemID) end
      return STATUS_KNOWN
    end
    if not blocked and text and (text:match(SKILL_PATTERN) or text:match(REP_PATTERN)) then
      if r > 0.9 and g < 0.2 and b < 0.2 then blocked = text end
    end
  end
  if #lines == 0 then return STATUS_LOADING end
  local status = blocked and STATUS_BLOCKED or STATUS_LEARNABLE
  statusCache[itemID], requirementCache[itemID] = status, blocked
  return status, blocked
end

---Read these recipes' tooltips again next time.
---@param which "all"|"unknown"|"blocked"|integer All of them (a profession learned or dropped), the
---  ones not known yet (a recipe learned), the blocked ones (skill or reputation up), or one item
---@return integer forgotten How many answers were dropped
function ns.forgetRecipeStatus(which)
  if type(which) == "number" then
    local had = statusCache[which] ~= nil
    statusCache[which], requirementCache[which] = nil, nil
    return had and 1 or 0
  end
  local forgotten = 0
  for itemID, status in pairs(statusCache) do -- (clearing fields while traversing is allowed)
    if which == "all" or status == STATUS_BLOCKED or (which == "unknown" and status ~= STATUS_KNOWN) then
      statusCache[itemID], requirementCache[itemID] = nil, nil
      forgotten = forgotten + 1
    end
  end
  return forgotten
end

ns.getRecipeStatus = getRecipeStatus

---------------------------------------------------------------------------------------------------
-- Profession specializations (the spell a character learns when choosing one) and recipe tags
---------------------------------------------------------------------------------------------------

-- [spellID] = { group = profession, parent = the specialization it builds on, label = short name }.
-- A character can hold one specialization per group and parent: Armorsmith or Weaponsmith, and a
-- Weaponsmith one of the three master smiths. ns.specialty (Data.lua) says which recipe needs which.
ns.SPECS = {
  [9788] = { group = "BS", label = "Armorsmith" },
  [9787] = { group = "BS", label = "Weaponsmith" },
  [17039] = { group = "BS", parent = 9787, label = "Swordsmith" },
  [17040] = { group = "BS", parent = 9787, label = "Hammersmith" },
  [17041] = { group = "BS", parent = 9787, label = "Axesmith" },
  [10656] = { group = "LW", label = "Dragonscale" },
  [10658] = { group = "LW", label = "Elemental" },
  [10660] = { group = "LW", label = "Tribal" },
  [20219] = { group = "ENG", label = "Gnomish" },
  [20222] = { group = "ENG", label = "Goblin" },
}

local englishClient = GetLocale and (GetLocale() == "enUS" or GetLocale() == "enGB")

---@return string label The specialization's short English name, or the game's own name on other clients
function ns.specLabel(spellID)
  local spec = ns.SPECS[spellID]
  if spec and englishClient then return spec.label end
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    or GetSpellInfo and (GetSpellInfo(spellID))
  return name or (spec and spec.label) or ("spell " .. spellID)
end

---@param specs table? { [spellID] = true } the specializations a character has chosen (nil: unknown)
---@return boolean conflict The character chose another specialization in the same place, so it can
---  never learn a recipe needing spellID (one that hasn't chosen yet still can)
function ns.specConflicts(spellID, specs)
  if not specs then return false end
  local node = ns.SPECS[spellID]
  local nodeID = spellID
  while node do
    for chosen in pairs(specs) do
      local other = ns.SPECS[chosen]
      if chosen ~= nodeID and other and other.group == node.group and other.parent == node.parent then
        return true
      end
    end
    nodeID = node.parent
    node = nodeID and ns.SPECS[nodeID]
  end
  return false
end

---Tags after a recipe's name: the specialization it needs (red when this character chose another)
---and "Limited" when this vendor sells it in limited supply.
---@param npcID integer? The vendor, for the limited-supply tag
function ns.recipeTags(itemID, npcID)
  local tags = ""
  local spec = ns.specialty and ns.specialty[itemID]
  if spec then
    local me = ns.Characters and ns.Characters.Me()
    local color = ns.specConflicts(spec, me and me.specs) and "ff4040" or "66ccff"
    tags = tags .. (" |cff%s[%s]|r"):format(color, ns.specLabel(spec))
  end
  if npcID and ns.Learn and ns.Learn.IsLimited(npcID, itemID) then
    tags = tags .. " |cffff9933[Limited]|r"
  end
  return tags
end
ns.STATUS_KNOWN, ns.STATUS_LEARNABLE, ns.STATUS_BLOCKED, ns.STATUS_LOADING =
  STATUS_KNOWN, STATUS_LEARNABLE, STATUS_BLOCKED, STATUS_LOADING

local refreshQueued = false
local function refreshTooltip()
  refreshQueued = false
  if not GameTooltip:IsShown() then return end
  local ok, _, unit = pcall(GameTooltip.GetUnit, GameTooltip)
  if ok and unit and not C.IsSecret(unit) and C.NpcID(unit) then GameTooltip:SetUnit(unit) end
end

local function queueRefresh()
  if refreshQueued then return end
  refreshQueued = true
  C_Timer.After(0.1, refreshTooltip)
end

local function sortedRecipes(list)
  local sorted = {}
  for i, itemID in ipairs(list) do sorted[i] = itemID end
  table.sort(sorted, function(a, b)
    local subA, subB = C.RecipeSubclass(a), C.RecipeSubclass(b) -- grouped by profession
    if subA ~= subB then return (subA or 0) < (subB or 0) end
    return a < b
  end)
  return sorted
end

local function addRecipeLines(tooltip, list, npcID)
  tooltip:AddLine(" ")
  tooltip:AddLine("Recipes for sale:", 1, 0.82, 0)

  local knownCount = 0
  for _, itemID in ipairs(sortedRecipes(list)) do
    local name, _, quality = GetItemInfo(itemID)
    local _, _, _, _, icon = GetItemInfoInstant(itemID)
    local status, requirement = getRecipeStatus(itemID)
    if status == STATUS_LOADING then
      Item:CreateFromItemID(itemID):ContinueOnItemLoad(queueRefresh)
    end
    -- the other characters of this ruleset who could learn it
    local alts = ns.Characters and ns.Characters.AltsNeeding(itemID) or {}
    local altText = #alts > 0 and ("|cffffd100" .. table.concat(alts, ", ") .. "|r") or nil

    local color = ITEM_QUALITY_COLORS[quality or 1] or ITEM_QUALITY_COLORS[1]
    local left = ("|T%s:0|t %s%s"):format(icon or 134939, name or ns.names[itemID] or ("item:" .. itemID),
      ns.recipeTags(itemID, npcID))
    if status == STATUS_KNOWN then
      knownCount = knownCount + 1
      tooltip:AddDoubleLine(left, "Known" .. (altText and ("; " .. altText) or ""), 0.5, 0.5, 0.5, 0.1, 1, 0.1)
    elseif status == STATUS_BLOCKED then
      tooltip:AddDoubleLine(left, requirement .. (altText and ("; " .. altText) or ""), color.r, color.g, color.b, 1, 0.1, 0.1)
    elseif status == STATUS_LOADING then
      tooltip:AddDoubleLine(left, "...", color.r, color.g, color.b, 0.6, 0.6, 0.6)
    else
      tooltip:AddDoubleLine(left, "Not known" .. (altText and ("; " .. altText) or ""), color.r, color.g, color.b, 1, 1, 1)
    end
  end
  tooltip:AddLine(("%d of %d known"):format(knownCount, #list), 0.6, 0.6, 0.6)
end

local function onTooltipSetUnit(tooltip)
  if tooltip ~= GameTooltip then return end
  local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
  if not ok or not unit or C.IsSecret(unit) then return end
  local npcID = C.NpcID(unit)
  local list = npcID and ns.vendors[npcID]
  if not list then return end

  if IsShiftKeyDown() then
    addRecipeLines(tooltip, list, npcID)
  else
    tooltip:AddLine(("Sells %d recipe%s (hold Shift)"):format(#list, #list == 1 and "" or "s"), 0.6, 0.6, 0.6)
  end
  local hint = ns.markHint and ns.markHint(npcID)
  if hint then tooltip:AddLine(hint, 0.6, 0.6, 0.6) end
  tooltip:Show()
end

if TooltipDataProcessor and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, onTooltipSetUnit)
else
  GameTooltip:HookScript("OnTooltipSetUnit", onTooltipSetUnit)
end

-- Merchant window: tint recipes this character already knows (green), or knows while another
-- character of the ruleset still needs it (yellow). Runs after Blizzard has set its own
-- usable/unusable colors for the page, so ours wins until the next redraw.
local pendingMerchantItems = {}

---@return number? r, number? g, number? b The tint for a recipe on sale, or nil when it gets none
---@return boolean? loading The game hasn't loaded the item yet: ask again when it has
local function merchantTint(itemID)
  local _, _, _, _, _, classID = GetItemInfoInstant(itemID)
  if classID ~= C.ITEM_CLASS_RECIPE then return end
  local status = getRecipeStatus(itemID)
  if status == STATUS_LOADING then return nil, nil, nil, true end
  if status ~= STATUS_KNOWN then return end
  if ns.Characters and #ns.Characters.AltsNeeding(itemID) > 0 then return 1, 0.82, 0 end
  return 0.2, 1, 0.2
end

local function refreshMerchant(itemID)
  pendingMerchantItems[itemID] = nil
  if MerchantFrame:IsShown() and MerchantFrame_Update then MerchantFrame_Update() end
end

local function tintMerchantItems()
  if MerchantFrame.selectedTab ~= 1 then return end
  local perPage = MERCHANT_ITEMS_PER_PAGE or 10
  for i = 1, perPage do
    local merchantButton = _G["MerchantItem" .. i]
    local index = (MerchantFrame.page - 1) * perPage + i
    local link = merchantButton and merchantButton:IsShown() and C.Safe(GetMerchantItemLink, index)
    if link then
      local itemID = GetItemInfoInstant(link)
      local r, g, b, loading
      if itemID then r, g, b, loading = merchantTint(itemID) end
      if r then
        SetItemButtonTextureVertexColor(_G["MerchantItem" .. i .. "ItemButton"], r, g, b)
        SetItemButtonNameFrameVertexColor(merchantButton, r, g, b)
      elseif loading and not pendingMerchantItems[itemID] then
        pendingMerchantItems[itemID] = true
        Item:CreateFromItemID(itemID):ContinueOnItemLoad(function() refreshMerchant(itemID) end)
      end
    end
  end
end

if MerchantFrame_UpdateMerchantInfo then
  hooksecurefunc("MerchantFrame_UpdateMerchantInfo", tintMerchantItems)
end

-- DaylightUI draws its own vendor window and keeps Blizzard's out of sight. Its API (shop tiles
-- since 1.2) hands out each tile right after painting it, which also clears the tint of a tile
-- reused for another item. The TOC's OptionalDeps loads DaylightUI first.
local daylight = type(DaylightUI) == "table" and DaylightUI.API
if type(daylight) == "table" and daylight.major == 1 and (daylight.minor or 0) >= 2 then
  local pendingTiles = {}

  local function tintTile(tile)
    local tab, _, itemID = daylight.ShopItem(tile)
    if tab ~= "buy" or not itemID then return end
    local r, g, b, loading = merchantTint(itemID)
    if r then
      local icon, name = daylight.GetPart(tile, "icon"), daylight.GetPart(tile, "name")
      if icon then icon:SetVertexColor(r, g, b) end
      if name then name:SetTextColor(r, g, b) end
    end
    return loading and itemID
  end

  daylight.On("FrameStyled", function(kind, tile, _, isPreview)
    if kind ~= "shoptile" or isPreview then return end
    local itemID = tintTile(tile)
    if itemID and not pendingTiles[itemID] then
      pendingTiles[itemID] = true
      Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        pendingTiles[itemID] = nil
        for shown in daylight.Frames("shoptile") do tintTile(shown) end
      end)
    end
  end, "Vendor Recipes")
end

local events = CreateFrame("Frame")
events:RegisterEvent("MODIFIER_STATE_CHANGED")
events:SetScript("OnEvent", function(_, event, key)
  if event == "MODIFIER_STATE_CHANGED" then
    if key == "LSHIFT" or key == "RSHIFT" then refreshTooltip() end
  end
end)
-- (the status cache follows skill, reputation and learning events in Alerts.lua's event handler)
