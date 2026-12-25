-- Proximity alerts: when you come near a vendor (e.g. riding into Astranaar), show a popup where
-- the breath bar sits and drop map/minimap pins for each vendor selling a recipe that
--   * belongs to a profession this character, or another of your characters on this ruleset
--     (same faction), has learned,
--   * that character hasn't learned yet,
--   * none of those characters carries (bags, bank, mailbox),
--   * is sold by a vendor friendly to the player's faction.
local ADDON_NAME, ns = ...
local C = ns.Compat
local Ch = ns.Characters

local HBD = LibStub("HereBeDragons-2.0")
local HBDPins = LibStub("HereBeDragons-Pins-2.0")

local GetItemInfo = C.GetItemInfo
local GetItemInfoInstant = C.GetItemInfoInstant

local RECIPE_ICON = 134939 -- INV_Scroll_03
local CHECK_INTERVAL = 2
local POPUP_MAX_LINES = 14

local DEFAULTS = {
  enabled = true,
  radius = 200,        -- yards; a vendor this close triggers the alert
  popupSeconds = 20,
  sound = true,
  chat = true,
  minimap = true,
  worldmap = true,
  tomtom = true,       -- only used when TomTom is installed
  minimapButton = true, -- the button itself; its spot on the minimap is in minimapIcon (LibDBIcon)
  targetButton = true, -- the popup's Target button
  markVendors = true,  -- it marks the vendors in reach with raid icons (never in a raid)
  seasonal = true,     -- hide world event vendors (Winter Veil, Lunar Festival) outside their event
  popupMoved = false,  -- true once the popup has been dragged; popupPoint then holds its position
  alts = true,         -- pool the recipes of every character on this ruleset (same faction)
  otherSpecs = false,  -- also alert recipes for a specialization the character didn't choose
  skillRange = false,  -- leave out recipes far above the character's skill...
  skillAhead = 15,     -- ...more than this many points above it
}

local db
local playerFaction -- "A" or "H"

local function print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Vendor Recipes|r: " .. msg) end

---------------------------------------------------------------------------------------------------
-- Vendors
---------------------------------------------------------------------------------------------------

-- [npcID] = { { mapID, x, y, worldX, worldY, instance }, ... } for vendors friendly to the player
local spawns = {}

local function buildSpawn(npcID)
  spawns[npcID] = nil
  local loc = ns.locations[npcID]
  if not (loc and ns.vendors[npcID]) then return end
  if loc.faction and not loc.faction:find(playerFaction, 1, true) then return end
  local list = {}
  for i = 1, #loc, 3 do
    local mapID, x, y = loc[i], loc[i + 1], loc[i + 2]
    local wx, wy, instance = HBD:GetWorldCoordinatesFromZone(x, y, mapID)
    if wx then list[#list + 1] = { mapID, x, y, wx, wy, instance } end
  end
  if #list > 0 then spawns[npcID] = list end
end

local function buildSpawns()
  wipe(spawns)
  for npcID in pairs(ns.locations) do buildSpawn(npcID) end
end

local function nearestSpawn(npcID, px, py, instance)
  local best, bestDist
  for _, s in ipairs(spawns[npcID]) do
    if s[6] == instance then
      local d = HBD:GetWorldDistance(instance, px, py, s[4], s[5])
      if d and (not bestDist or d < bestDist) then best, bestDist = s, d end
    end
  end
  return best, bestDist
end

local scheduleCheck, playerPosition -- forward
local alerted = {} -- [npcID] = true once alerted, until the player moves well away again
local loadRequested = {}

local function requestLoad(itemID)
  if loadRequested[itemID] then return end
  loadRequested[itemID] = true
  Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
    loadRequested[itemID] = nil
    scheduleCheck()
  end)
end

---@return table missing { { itemID =, profession =, requirement =, mine =, alts = { name, ... } }, ... }
---@return integer pending Recipes whose item data is still loading
local function missingRecipes(npcID)
  local missing, pending = {}, 0
  for _, itemID in ipairs(ns.vendors[npcID] or {}) do
    local profession = C.RecipeProfession(itemID)
    if profession and not Ch.Owner(itemID) then
      local mine, requirement = false, nil
      if Ch.HasProfession(profession) and Ch.SpecFits(itemID) and Ch.InSkillRange(itemID) then
        local status, req = ns.getRecipeStatus(itemID)
        if status == ns.STATUS_LOADING then
          pending = pending + 1
          requestLoad(itemID)
        elseif status ~= ns.STATUS_KNOWN then
          mine, requirement = true, req
        end
      end
      local alts = Ch.AltsNeeding(itemID, true)
      if mine or #alts > 0 then
        missing[#missing + 1] = { itemID = itemID, profession = profession, requirement = requirement,
          mine = mine, alts = alts }
      end
    end
  end
  table.sort(missing, function(a, b)
    if a.profession ~= b.profession then return a.profession < b.profession end
    return a.itemID < b.itemID
  end)
  return missing, pending
end

-- Right-hand text of a recipe line: the unmet requirement or profession, and who else needs it.
local function whoText(r)
  local text = r.mine and (r.requirement or r.profession) or r.profession
  if #r.alts > 0 then
    text = text .. " |cffffd100(" .. (r.mine and "+ " or "") .. table.concat(r.alts, ", ") .. ")|r"
  end
  return text
end

local function vendorName(npcID) return ns.locations[npcID].name end

local zoneNames = {}
local function zoneName(mapID)
  if zoneNames[mapID] == nil then
    local info = C_Map.GetMapInfo(mapID)
    zoneNames[mapID] = info and info.name or false
  end
  return zoneNames[mapID] or ""
end

local function recipeName(itemID)
  return (GetItemInfo(itemID)) or ns.names[itemID] or ("item:" .. itemID)
end

local function recipeLink(itemID)
  local _, link = GetItemInfo(itemID)
  return link or ("[" .. recipeName(itemID) .. "]")
end

---------------------------------------------------------------------------------------------------
-- Map pins
---------------------------------------------------------------------------------------------------

local pins = {} -- [npcID] = { spawn =, missing =, sticky =, world =, mini =, tomtom = }
local pinRef = {}
local framePool = {}

local function pinOnEnter(self)
  local pin = pins[self.npcID]
  if not pin then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(vendorName(self.npcID), 1, 0.82, 0)
  GameTooltip:AddLine(("%s (%.1f, %.1f)"):format(zoneName(pin.spawn[1]), pin.spawn[2] * 100, pin.spawn[3] * 100), 0.8, 0.8, 0.8)
  for _, r in ipairs(pin.missing) do
    local _, _, quality = GetItemInfo(r.itemID)
    local c = ITEM_QUALITY_COLORS[quality or 1]
    GameTooltip:AddDoubleLine(("|T%d:0|t %s%s"):format(select(5, GetItemInfoInstant(r.itemID)) or RECIPE_ICON, recipeName(r.itemID),
      ns.recipeTags(r.itemID, self.npcID)), whoText(r), c.r, c.g, c.b, r.requirement and 1 or 0.7, r.requirement and 0.1 or 0.7, r.requirement and 0.1 or 0.7)
  end
  GameTooltip:Show()
end

local function acquirePinFrame(npcID, size)
  local f = table.remove(framePool)
  if not f then
    f = CreateFrame("Button", nil, UIParent)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexture(RECIPE_ICON)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f:SetScript("OnEnter", pinOnEnter)
    f:SetScript("OnLeave", GameTooltip_Hide)
  end
  f:SetSize(size, size)
  f.npcID = npcID
  f:Show()
  return f
end

local function releasePinFrame(f)
  f:Hide()
  f:ClearAllPoints()
  f.npcID = nil
  framePool[#framePool + 1] = f
end

local function removePin(npcID)
  local pin = pins[npcID]
  if not pin then return end
  if pin.world then HBDPins:RemoveWorldMapIcon(pinRef, pin.world); releasePinFrame(pin.world) end
  if pin.mini then HBDPins:RemoveMinimapIcon(pinRef, pin.mini); releasePinFrame(pin.mini) end
  if pin.tomtom and TomTom then TomTom:RemoveWaypoint(pin.tomtom) end
  pins[npcID] = nil
end

---@param sticky boolean? Kept when the player leaves the area (pins from /vr zone)
local function addPin(npcID, spawn, missing, sticky)
  sticky = sticky or (pins[npcID] and pins[npcID].sticky)
  removePin(npcID)
  local mapID, x, y = spawn[1], spawn[2], spawn[3]
  local pin = { spawn = spawn, missing = missing, sticky = sticky }
  if db.worldmap then
    pin.world = acquirePinFrame(npcID, 16)
    HBDPins:AddWorldMapIconMap(pinRef, pin.world, mapID, x, y, HBD_PINS_WORLDMAP_SHOW_PARENT)
  end
  if db.minimap then
    pin.mini = acquirePinFrame(npcID, 14)
    HBDPins:AddMinimapIconMap(pinRef, pin.mini, mapID, x, y, false, true)
  end
  if db.tomtom and TomTom and TomTom.AddWaypoint then
    pin.tomtom = TomTom:AddWaypoint(mapID, x, y, {
      title = ("%s, %s (%d recipe%s)"):format(vendorName(npcID), zoneName(mapID), #missing, #missing == 1 and "" or "s"),
      persistent = false, minimap = false, world = false, from = ADDON_NAME,
    })
  end
  pins[npcID] = pin
end

local function clearPins()
  for npcID in pairs(pins) do removePin(npcID) end
end

-- Re-create the pins after a world map / minimap / TomTom setting changed.
local function rebuildPins()
  local current = {}
  for npcID, pin in pairs(pins) do current[npcID] = pin end
  for npcID, pin in pairs(current) do addPin(npcID, pin.spawn, pin.missing, pin.sticky) end
end

-- After buying/learning a recipe: drop vendors with nothing left, update the rest.
local function refreshPins()
  for npcID, pin in pairs(pins) do
    local missing, pending = missingRecipes(npcID)
    if not ns.isVendorInSeason(npcID) then
      removePin(npcID) -- the event ended
    elseif pending == 0 then
      if #missing == 0 then removePin(npcID) else pin.missing = missing end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Popup, at the top-center of the screen where the breath/fatigue (mirror) bar appears
---------------------------------------------------------------------------------------------------

local popup = CreateFrame("Frame", "VendorRecipesPopup", UIParent, "BackdropTemplate")
popup:SetFrameStrata("HIGH")
popup:SetClampedToScreen(true)
popup:SetBackdrop({
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
popup:SetBackdropColor(0, 0, 0, 0.85)
popup:SetBackdropBorderColor(1, 0.82, 0, 0.9)
popup:EnableMouse(true)
popup:SetMovable(true)
popup:RegisterForDrag("LeftButton")
popup:Hide()

local DEFAULT_POINT = { "TOP", "TOP", 0, -96 } -- MirrorTimer1's default anchor (breath bar)

local function applyPopupPosition()
  local p = db and db.popupMoved and db.popupPoint or DEFAULT_POINT
  popup:ClearAllPoints()
  popup:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end
applyPopupPosition()

local function startDrag() popup:StartMoving() end
local function stopDrag()
  popup:StopMovingOrSizing()
  popup:SetUserPlaced(false) -- the position is saved by this addon, not the layout cache
  local point, _, relativePoint, x, y = popup:GetPoint()
  db.popupPoint = { point, relativePoint, x, y }
  ns.setPopupMoved(true)
end
popup:SetScript("OnDragStart", startDrag)
popup:SetScript("OnDragStop", stopDrag)

popup.title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormal")
popup.title:SetPoint("TOP", 0, -10)

local close = CreateFrame("Button", nil, popup, "UIPanelCloseButton")
close:SetSize(22, 22)
close:SetPoint("TOPRIGHT", -2, -2)

popup.lines = {}
local LINE_HEIGHT = 16
local TARGET_ROW = 26 -- room for the Target button under a vendor's page
local MARK_ICONS = 8 -- raid target icons, given to the first vendors of the list
-- Turned on in the settings, and not in a raid: its icons belong to the raid's leaders
local function canMark()
  return db ~= nil and db.targetButton and db.markVendors and not (IsInRaid and IsInRaid())
end
local updateTarget -- defined with the button, below
local alertList, alertPage, previewing -- the pages; see below

local function lineOnEnter(self)
  if not self.itemID then
    if self.npcID then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(vendorName(self.npcID), 1, 0.82, 0)
      GameTooltip:AddLine(zoneName(self.mapID), 1, 1, 1)
      GameTooltip:AddLine("Click to set a map pin on this vendor. Drag to move this alert.", 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:SetHyperlink("item:" .. self.itemID)
  GameTooltip:Show()
end

local function lineOnClick(self)
  if self.itemID then
    if IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(recipeLink(self.itemID)) end
  elseif self.spawn then
    -- Blizzard's map pin and its arrow, not opening the map: Blizzard's map code run from an addon's click
    -- leaves its map markers marked as that addon's until /reload, and in combat the game then blocks them
    -- (ADDON_ACTION_BLOCKED SetPropagateMouseClicks, blamed on Vendor Recipes)
    local mapID, x, y = self.spawn[1], self.spawn[2], self.spawn[3]
    local where = ("%s, %s (%.1f, %.1f)"):format(vendorName(self.npcID), zoneName(mapID), x * 100, y * 100)
    local ok = C_Map.SetUserWaypoint and UiMapPoint
      and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(mapID))
      and pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
      end)
    if ok then
      print(("map pin set on %s."):format(where))
    else
      print(("%s (the map can't hold a pin there)."):format(where))
    end
  end
end

local function getLine(i)
  local line = popup.lines[i]
  if not line then
    line = CreateFrame("Button", nil, popup)
    line:SetHeight(LINE_HEIGHT)
    line.left = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.left:SetPoint("LEFT")
    line.left:SetJustifyH("LEFT")
    line.right = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.right:SetPoint("RIGHT")
    line.right:SetJustifyH("RIGHT")
    line:SetScript("OnEnter", lineOnEnter)
    line:SetScript("OnLeave", GameTooltip_Hide)
    line:SetScript("OnClick", lineOnClick)
    line:RegisterForClicks("LeftButtonUp")
    line:RegisterForDrag("LeftButton")
    line:SetScript("OnDragStart", startDrag)
    line:SetScript("OnDragStop", stopDrag)
    popup.lines[i] = line
  end
  line.itemID, line.npcID, line.mapID, line.spawn = nil, nil, nil, nil
  line.left:SetTextColor(1, 1, 1)
  line.right:SetTextColor(0.7, 0.7, 0.7)
  line:Show()
  return line
end

---@param seconds number? How long to stay up from now; nil leaves the running countdown alone
---@param minLines integer? Room to keep for this many lines, so the popup doesn't resize between pages
local function layoutPopup(n, width, title, seconds, minLines)
  for i = n + 1, #popup.lines do popup.lines[i]:Hide() end
  popup.title:SetText(title)
  width = math.max(width, popup.title:GetStringWidth() + 60)
  for i = 1, n do
    local line = popup.lines[i]
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 12, -28 - (i - 1) * LINE_HEIGHT)
    line:SetWidth(width - 24)
  end
  local targetRow = (db and db.targetButton and not previewing and alertList[alertPage]) and TARGET_ROW or 0
  popup:SetSize(width, 38 + math.max(n, minLines or 0) * LINE_HEIGHT + targetRow)
  if seconds then
    popup.remaining = seconds
    popup:SetAlpha(1)
  end
  popup:Show()
  updateTarget()
end

-- Every vendor the popup can page through: { npcID =, spawn =, distance =, missing = }. A new alert
-- joins this list instead of replacing what's on screen, so vendors coming into range one after
-- another can't overwrite each other. A vendor with a long list takes several pages.
alertList = {}
alertPage = 1 -- the vendor on screen
local recipePage = 1 -- which of its pages
previewing = false
local stickyPopup = false -- opened from the minimap button: stays until closed

-- How long the popup stays from now
local function popupDuration() return stickyPopup and math.huge or db.popupSeconds end
popup:HookScript("OnHide", function() stickyPopup = false end)
local RECIPES_PER_PAGE = POPUP_MAX_LINES - 1 -- the first line of every page names the vendor

local function pagesOf(v) return math.max(1, math.ceil(#v.missing / RECIPES_PER_PAGE)) end

-- Fill the popup's lines with one page of a vendor; returns the number of lines and the width they need.
local function fillPage(v, page)
  local n, width = 0, 260

  local function addLine(left, right)
    n = n + 1
    local line = getLine(n)
    line.left:SetText(left)
    line.right:SetText(right or "")
    width = math.max(width, line.left:GetStringWidth() + line.right:GetStringWidth() + 40)
    return line
  end

  -- the raid icon the Target button gives this vendor: its place in the list
  local icon = ""
  for i = 1, canMark() and math.min(#alertList, MARK_ICONS) or 0 do
    if alertList[i] == v then icon = ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t "):format(i) end
  end
  local line = addLine(("%s|cffffd100%s|r  |cffbbbbbb%s|r"):format(icon, vendorName(v.npcID), zoneName(v.spawn[1])),
    ("%.0f, %.0f  ~%d yd"):format(v.spawn[2] * 100, v.spawn[3] * 100, v.distance))
  line.npcID, line.mapID, line.spawn = v.npcID, v.spawn[1], v.spawn
  for i = (page - 1) * RECIPES_PER_PAGE + 1, math.min(page * RECIPES_PER_PAGE, #v.missing) do
    local r = v.missing[i]
    local _, _, quality = GetItemInfo(r.itemID)
    local c = ITEM_QUALITY_COLORS[quality or 1]
    line = addLine(("   |T%d:0|t %s%s"):format(select(5, GetItemInfoInstant(r.itemID)) or RECIPE_ICON, recipeName(r.itemID),
      ns.recipeTags(r.itemID, v.npcID)), whoText(r))
    line.left:SetTextColor(c.r, c.g, c.b)
    if r.requirement then line.right:SetTextColor(1, 0.1, 0.1) end
    line.itemID = r.itemID
  end
  return n, width
end

local function pageTitle(vendor, page, total)
  local pages = pagesOf(alertList[vendor])
  if #alertList > 1 then
    local where = pages > 1 and (", page %d of %d"):format(page, pages) or ""
    return ("Vendor %d of %d%s  (%d recipes nearby)"):format(vendor, #alertList, where, total)
  end
  local title = ("%d recipe%s for sale nearby"):format(total, total == 1 and "" or "s")
  return pages > 1 and ("%s  (page %d of %d)"):format(title, page, pages) or title
end

---@param seconds number? See layoutPopup
local function showPage(seconds)
  previewing = false
  local px, py, instance = playerPosition()
  local total, pageCount, maxLines, width = 0, 0, 0, 260
  for _, v in ipairs(alertList) do
    if px and v.spawn[6] == instance then
      v.distance = HBD:GetWorldDistance(instance, px, py, v.spawn[4], v.spawn[5]) or v.distance
    end
    total = total + #v.missing
    pageCount = pageCount + pagesOf(v)
  end
  -- Sized for the largest page and title, so the arrows stay under the mouse while paging.
  for vendor, v in ipairs(alertList) do
    for page = 1, pagesOf(v) do
      local n, w = fillPage(v, page)
      maxLines, width = math.max(maxLines, n), math.max(width, w)
      if pageCount > 1 then
        popup.title:SetText(pageTitle(vendor, page, total))
        width = math.max(width, popup.title:GetStringWidth() + 120) -- clears the arrows and close button
      end
    end
  end
  recipePage = math.min(recipePage, pagesOf(alertList[alertPage])) -- the list may have got shorter
  local n = fillPage(alertList[alertPage], recipePage)
  popup.prevPage:SetShown(pageCount > 1)
  popup.nextPage:SetShown(pageCount > 1)
  layoutPopup(n, width, pageTitle(alertPage, recipePage, total), seconds, maxLines)
end

-- Through this vendor's pages, then on to the next vendor, wrapping around at the ends.
local function turnPage(delta)
  recipePage = recipePage + delta
  if recipePage > pagesOf(alertList[alertPage]) then
    alertPage = alertPage % #alertList + 1
    recipePage = 1
  elseif recipePage < 1 then
    alertPage = (alertPage - 2) % #alertList + 1
    recipePage = pagesOf(alertList[alertPage])
  end
  showPage(popupDuration()) -- a fresh countdown to read the new page
  if SOUNDKIT and SOUNDKIT.IG_ABILITY_PAGE_TURN then PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN) end
end

local function pageArrow(texture, delta)
  local arrow = CreateFrame("Button", nil, popup)
  arrow:SetSize(24, 24)
  arrow:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. texture .. "-Up")
  arrow:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. texture .. "-Down")
  arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  arrow:SetScript("OnClick", function() turnPage(delta) end)
  arrow:Hide()
  return arrow
end

popup.prevPage = pageArrow("PrevPage", -1)
popup.prevPage:SetPoint("TOPLEFT", 6, -4)
popup.nextPage = pageArrow("NextPage", 1)
popup.nextPage:SetPoint("RIGHT", close, "LEFT", 0, 0)

-- Target button: marks every vendor of the popup within reach with a raid icon (the first vendor
-- the star, the second the circle, ... as shown on their pages), then targets the vendor of the
-- page on screen. Only a secure button may target, and the game freezes those in combat, so it is
-- hidden then and let go of the popup (anchored to it only out of combat), leaving the popup free
-- to show, move and hide during a fight.
local TARGET_RANGE = 100 -- yards; farther away the game has no unit to find by name
local MAX_MARKS = MARK_ICONS

-- Forever lets no addon code set raid icons (SetRaidTarget does nothing), only the /tm command, so
-- the button's macro does it: for each vendor "/cleartarget" (a vendor the game can't find then
-- leaves no target to mark by mistake), "/targetexact <name>", "/tm 0" (so a second click can't
-- toggle the icon off), "/tm <icon>".
local marked = {}    -- [npcID] = the icon a click of the button put on it (this session)
local doneMarks = {} -- [npcID] = true: nothing left to buy there, its icon comes off at the next click
local MACRO_LIMIT = 255 -- what a macro may hold

local function markText(npcID, icon)
  return ("/cleartarget\n/targetexact %s\n/tm 0\n/tm %d"):format(vendorName(npcID), icon)
end
local function unmarkText(npcID)
  return ("/cleartarget\n/targetexact %s\n/tm 0"):format(vendorName(npcID))
end

-- After buying/learning a recipe: a marked vendor that has nothing more for you is to lose its icon
local function checkMarks()
  for npcID in pairs(marked) do
    local missing, pending = missingRecipes(npcID)
    if pending == 0 and #missing == 0 then
      marked[npcID], doneMarks[npcID] = nil, true
      print(("|cffffd100%s|r has nothing more for you: its mark comes off with your Mark key while pointing at it, at your next Target click nearby, or with /tm 0 on it."):format(vendorName(npcID)))
    end
  end
end
local targetButton = CreateFrame("Button", "VendorRecipesTargetButton", UIParent,
  "SecureActionButtonTemplate, UIPanelButtonTemplate")
targetButton:SetSize(160, 22)
targetButton:SetFrameStrata("HIGH")
targetButton:RegisterForClicks("AnyUp", "AnyDown")
targetButton:SetAttribute("type", "macro")
targetButton:SetMotionScriptsWhileDisabled(true)
targetButton:Hide()
targetButton:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:AddLine(self.vendor or "", 1, 0.82, 0)
  if self.marks and self.marks > 0 then
    GameTooltip:AddLine(("Marks the %d vendor%s within %d yd with the icon on %s page%s."):format(self.marks,
      self.marks == 1 and "" or "s", TARGET_RANGE, self.marks == 1 and "its" or "their", self.marks == 1 and "" or "s"),
      1, 1, 1, true)
  end
  if self.clears and self.clears > 0 then
    GameTooltip:AddLine(("Takes the mark off %d vendor%s with nothing left for you."):format(self.clears,
      self.clears == 1 and "" or "s"), 1, 1, 1, true)
  end
  if db and db.markVendors and IsInRaid and IsInRaid() then
    GameTooltip:AddLine("In a raid: no marks (they belong to the raid).", 0.8, 0.8, 0.8, true)
  end
  if self.near then
    GameTooltip:AddLine(canMark() and "Then targets this page's vendor." or "Targets this page's vendor.", 1, 1, 1, true)
  else
    GameTooltip:AddLine(("Come within %d yd of this page's vendor to target it."):format(TARGET_RANGE), 0.8, 0.8, 0.8, true)
  end
  GameTooltip:Show()
end)
targetButton:SetScript("OnLeave", GameTooltip_Hide)
-- After a click (it runs on the press or the release; this may come for both): what the macro did
targetButton:HookScript("OnClick", function(self)
  for npcID, icon in pairs(self.willMark or {}) do marked[npcID], doneMarks[npcID] = icon, nil end
  for npcID in pairs(self.willClear or {}) do doneMarks[npcID] = nil end
  if not InCombatLockdown() then updateTarget() end -- the next click: without what was taken off
end)

popup.targetNote = popup:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
popup.targetNote:SetPoint("BOTTOM", 0, 13)
popup.targetNote:SetText("Target button returns after combat")
popup.targetNote:Hide()

local function shownVendor()
  if previewing or not popup:IsShown() or not (db and db.targetButton) then return nil end
  return alertList[alertPage]
end

function updateTarget()
  local v = shownVendor()
  local fighting = InCombatLockdown()
  popup.targetNote:SetShown(v ~= nil and fighting)
  if fighting then return end
  if not v then
    targetButton:Hide()
    return
  end
  local function inReach(vendor) return vendor.distance ~= nil and vendor.distance <= TARGET_RANGE end
  local marking = canMark()
  -- the page's vendor last (it stays the target), and always in; then the icons to take off, then
  -- the other vendors to mark, while the macro has room
  local name, near = vendorName(v.npcID), inReach(v)
  local markPage = near and marking and alertPage <= MAX_MARKS
  local last = markPage and markText(v.npcID, alertPage) or near and ("/targetexact " .. name) or nil
  local parts, length = {}, last and #last or 0
  local willMark, willClear = {}, {}
  if markPage then willMark[v.npcID] = alertPage end
  local function fits(text)
    if length + #text + 1 > MACRO_LIMIT then return false end
    parts[#parts + 1], length = text, length + #text + 1
    return true
  end
  local px, py, instance = playerPosition()
  for npcID in pairs(marking and px and doneMarks or {}) do
    local _, distance = nearestSpawn(npcID, px, py, instance)
    if distance and distance <= TARGET_RANGE and fits(unmarkText(npcID)) then willClear[npcID] = true end
  end
  for i = 1, marking and math.min(#alertList, MAX_MARKS) or 0 do
    local other = alertList[i]
    if i ~= alertPage and inReach(other) and fits(markText(other.npcID, i)) then willMark[other.npcID] = i end
  end
  parts[#parts + 1] = last
  local marks, clears = 0, 0
  for _ in pairs(willMark) do marks = marks + 1 end
  for _ in pairs(willClear) do clears = clears + 1 end
  targetButton.clears = clears
  targetButton.willMark, targetButton.willClear = willMark, willClear
  targetButton.vendor, targetButton.marks, targetButton.near = name, marks, near
  targetButton:SetAttribute("macrotext", table.concat(parts, "\n"))
  targetButton:SetText(near and ("Target " .. name)
    or marks > 0 and ("Mark %d in range"):format(marks)
    or clears > 0 and ("Clear %d mark%s"):format(clears, clears == 1 and "" or "s")
    or ("Target (within %d yd)"):format(TARGET_RANGE))
  targetButton:SetWidth(math.max(140, targetButton:GetFontString():GetStringWidth() + 30))
  targetButton:SetEnabled(#parts > 0) -- something in reach to click for
  targetButton:ClearAllPoints()
  targetButton:SetPoint("BOTTOM", popup, "BOTTOM", 0, 8)
  targetButton:SetFrameLevel(popup:GetFrameLevel() + 10)
  targetButton:SetAlpha(popup:GetAlpha())
  targetButton:Show()
end

-- The settings changed: redraw an open popup (its room for the button, the pages' icons)
function ns.targetSettingsChanged()
  if popup:IsShown() and not previewing and alertList[alertPage] then showPage() else updateTarget() end
end

popup:HookScript("OnHide", function()
  popup.targetNote:Hide()
  if not InCombatLockdown() then targetButton:Hide() end
end)

local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED") -- still allowed to change secure frames here
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:RegisterEvent("GROUP_ROSTER_UPDATE") -- joined or left a raid: marking on or off
combat:SetScript("OnEvent", function(_, event)
  if event == "GROUP_ROSTER_UPDATE" then
    if shownVendor() then showPage() end -- the pages' icons and the button
  elseif event == "PLAYER_REGEN_DISABLED" then
    targetButton:Hide()
    targetButton:ClearAllPoints()
    popup.targetNote:SetShown(shownVendor() ~= nil)
  else
    updateTarget()
  end
end)

-- Mark key (Key Bindings -> AddOns -> Vendor Recipes): marks the vendor under the mouse, or else
-- the target, without the popup. A mouseover alone can't do it: Forever lets only the /tm command,
-- from a key or click, place an icon. So the addon keeps a hidden secure button's macro ready for
-- whatever is under the mouse and targeted (rebuilt as they change, out of combat), and the key
-- clicks it: "/tm [@mouseover,exists] !<icon>; [@target,exists] !<icon>", where "!" never toggles
-- an icon off. A marked vendor with nothing left for you gets "0" instead: its icon comes off.
local MARK_BINDING = "CLICK VendorRecipesMarkButton:LeftButton"
BINDING_HEADER_VENDORRECIPES = "Vendor Recipes"
_G["BINDING_NAME_" .. MARK_BINDING] = "Mark the vendor under the mouse (or your target)"

local markButton = CreateFrame("Button", "VendorRecipesMarkButton", UIParent, "SecureActionButtonTemplate")
markButton:RegisterForClicks("AnyUp", "AnyDown")
markButton:SetAttribute("type", "macro")
markButton:SetAttribute("macrotext", "")
markButton:Hide()
markButton.will = {}

local function keyCanMark() return db and db.markVendors and not (IsInRaid and IsInRaid()) end

-- The icon for a vendor: its page's in the popup, else the one it got before, else one nobody uses
local function iconFor(npcID)
  for i = 1, math.min(#alertList, MAX_MARKS) do
    if alertList[i].npcID == npcID then return i end
  end
  if marked[npcID] then return marked[npcID] end
  local used = {}
  for _, icon in pairs(marked) do used[icon] = true end
  for i = 1, math.min(#alertList, MAX_MARKS) do used[i] = true end
  for i = 1, MAX_MARKS do
    if not used[i] then return i end
  end
end

-- What the key does to this unit: "!<icon>" to mark it, "0" to clear our old mark, or nil
local function keyAction(unit)
  if not UnitExists(unit) then return nil end
  local npcID = C.NpcID(unit)
  if not (npcID and ns.vendors[npcID]) then return nil end
  local missing = missingRecipes(npcID)
  if #missing > 0 then
    local icon = iconFor(npcID)
    if icon then return "!" .. icon, npcID, icon end
  elseif marked[npcID] or doneMarks[npcID] then
    return "0", npcID, 0
  end
end

local function updateMarkKey()
  if InCombatLockdown() then return end
  local clauses, will = {}, {}
  if keyCanMark() then
    for _, unit in ipairs({ "mouseover", "target" }) do
      local action, npcID, icon = keyAction(unit)
      if action then
        clauses[#clauses + 1] = ("[@%s,exists] %s"):format(unit, action)
        will[#will + 1] = { unit = unit, npcID = npcID, icon = icon }
      end
    end
  end
  markButton:SetAttribute("macrotext", #clauses > 0 and ("/tm " .. table.concat(clauses, "; ")) or "")
  markButton.will = will
end
ns.updateMarkKey = updateMarkKey

-- After a press (on the press or the release; this may come for both): what the macro did
local lastHint = 0
markButton:HookScript("OnClick", function(self)
  local done
  for _, w in ipairs(self.will) do
    if UnitExists(w.unit) then done = w break end -- the first clause that matched ran
  end
  if done then
    if done.icon > 0 then
      marked[done.npcID], doneMarks[done.npcID] = done.icon, nil
    else
      marked[done.npcID], doneMarks[done.npcID] = nil, nil
    end
  elseif not InCombatLockdown() and GetTime() - lastHint > 1 then
    lastHint = GetTime()
    print(not keyCanMark() and (db and not db.markVendors and "Marking is off in the options."
        or "No marks in a raid (they belong to the raid).")
      or "Point at (or target) a vendor selling a recipe you need, then press the key again.")
  end
  updateMarkKey()
end)

-- The tooltip of a vendor to mark: which key does it
function ns.markHint(npcID)
  local key = GetBindingKey and GetBindingKey(MARK_BINDING)
  if not (key and keyCanMark() and npcID and ns.vendors[npcID]) then return nil end
  local missing = missingRecipes(npcID)
  if #missing > 0 and iconFor(npcID) then
    return ("Press %s to mark it |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t"):format(
      GetBindingText and GetBindingText(key) or key, iconFor(npcID))
  elseif #missing == 0 and (marked[npcID] or doneMarks[npcID]) then
    return ("Press %s to take its mark off (nothing left for you)"):format(GetBindingText and GetBindingText(key) or key)
  end
end

local markEvents = CreateFrame("Frame")
markEvents:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
markEvents:RegisterEvent("PLAYER_TARGET_CHANGED")
markEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
markEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
markEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
markEvents:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_DISABLED" then
    -- a fight: the macro can't follow the mouse, so it does nothing rather than mark the wrong unit
    markButton:SetAttribute("macrotext", "")
    markButton.will = {}
  else
    updateMarkKey()
  end
end)

-- While the popup is up: the distance to each vendor, for the button's reach
local function refreshTargetDistance()
  if not shownVendor() or InCombatLockdown() then return end
  local px, py, instance = playerPosition()
  for _, v in ipairs(px and alertList or {}) do
    if v.spawn[6] == instance then
      v.distance = HBD:GetWorldDistance(instance, px, py, v.spawn[4], v.spawn[5]) or v.distance
    end
  end
  updateTarget()
end

---@param replace boolean? Start over with these vendors (an explicit /vr scan or /vr zone)
local function addAlerts(found, replace)
  local wasOpen = popup:IsShown() and not previewing and not replace
  if replace then
    wipe(alertList)
  elseif not wasOpen then
    -- A new alert after the popup went away: keep only vendors you're still near.
    for i = #alertList, 1, -1 do
      if not alerted[alertList[i].npcID] then table.remove(alertList, i) end
    end
    alertPage = math.min(alertPage, math.max(#alertList, 1))
  end
  local firstNew
  for _, v in ipairs(found) do
    local index = #alertList + 1
    for i, existing in ipairs(alertList) do
      if existing.npcID == v.npcID then index = i; break end
    end
    alertList[index] = v
    firstNew = firstNew or index
  end
  -- Leave an open popup on the page being read; otherwise open on the news.
  if not wasOpen then alertPage, recipePage = firstNew, 1 end
end

-- After buying/learning a recipe: update the pages, dropping vendors with nothing left.
local function refreshAlerts()
  checkMarks()
  updateMarkKey() -- a vendor you just bought out: the key now takes its mark off
  local changed = false
  for i = #alertList, 1, -1 do
    local v = alertList[i]
    local missing, pending = missingRecipes(v.npcID)
    if not ns.isVendorInSeason(v.npcID) or (pending == 0 and #missing == 0) then
      table.remove(alertList, i)
      if i < alertPage then
        alertPage = alertPage - 1
      elseif i == alertPage then
        recipePage = 1 -- a different vendor takes its place
      end
      changed = true
    elseif pending == 0 then
      v.missing = missing
      changed = true
    end
  end
  if not changed or previewing or not popup:IsShown() then return end
  if #alertList == 0 then
    popup:Hide()
  else
    alertPage = math.min(alertPage, #alertList)
    showPage()
  end
end

local function clearAlerts()
  wipe(alertList)
  alertPage, recipePage = 1, 1
  popup:Hide()
end

-- Sample alert, to see and drag the popup without being near a vendor.
local function previewPopup()
  previewing = true
  popup.prevPage:Hide()
  popup.nextPage:Hide()
  local line = getLine(1)
  line.left:SetText("|cffffd100Vendor name|r  |cffbbbbbbZone|r")
  line.right:SetText("35, 52  ~120 yd")
  line = getLine(2)
  line.left:SetText(("   |T%d:0|t Recipe you don't know"):format(RECIPE_ICON))
  line.right:SetText("Profession")
  line = getLine(3)
  line.left:SetText("|cff999999Drag to move. The position is saved for future alerts.|r")
  line.right:SetText("")
  layoutPopup(3, math.max(260, line.left:GetStringWidth() + 40), "Vendor Recipes alert (preview)", 30)
end

local sinceTargetCheck = 0
popup:SetScript("OnUpdate", function(self, elapsed)
  sinceTargetCheck = sinceTargetCheck + elapsed
  if sinceTargetCheck >= 1 then
    sinceTargetCheck = 0
    refreshTargetDistance()
  end
  if self:IsMouseOver() then
    self.remaining = math.max(self.remaining, 2)
    self:SetAlpha(1)
    if targetButton:IsShown() and not InCombatLockdown() then targetButton:SetAlpha(1) end
    return
  end
  self.remaining = self.remaining - elapsed
  if self.remaining <= 0 then
    self:Hide()
  elseif self.remaining < 1 then
    self:SetAlpha(self.remaining)
    if targetButton:IsShown() and not InCombatLockdown() then targetButton:SetAlpha(self.remaining) end
  end
end)

---@param replace boolean? See addAlerts
local function announce(found, replace)
  addAlerts(found, replace)
  showPage(popupDuration())
  if db.sound then PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175, "Master") end
  if not db.chat then return end
  for _, v in ipairs(found) do
    local links = {}
    for _, r in ipairs(v.missing) do links[#links + 1] = recipeLink(r.itemID) end
    print(("%s, %s (%.1f, %.1f): %s"):format(vendorName(v.npcID), zoneName(v.spawn[1]), v.spawn[2] * 100, v.spawn[3] * 100,
      table.concat(links, " ")))
  end
end

---------------------------------------------------------------------------------------------------
-- Proximity check
---------------------------------------------------------------------------------------------------

-- Positions can be hidden from addons (instances; Forever in combat): no check then.
function playerPosition()
  local ok, px, py, instance = pcall(HBD.GetPlayerWorldPosition, HBD)
  if not ok or not px or C.IsSecret(px) or C.IsSecret(py) or C.IsSecret(instance) then return nil end
  return px, py, instance
end

local function check(force)
  if not db or not db.enabled or not playerFaction then return end
  local px, py, instance = playerPosition()
  if not px then return end

  local found = {}
  for npcID in pairs(spawns) do
    local spawn, distance = nearestSpawn(npcID, px, py, instance)
    if not ns.isVendorInSeason(npcID) then distance = nil end -- treated as out of range
    if distance and distance <= db.radius then
      if force or not alerted[npcID] then
        local missing, pending = missingRecipes(npcID)
        if pending == 0 then -- otherwise retried when the item data arrives
          alerted[npcID] = true
          if #missing > 0 then
            found[#found + 1] = { npcID = npcID, spawn = spawn, distance = distance, missing = missing }
          end
        end
      end
    elseif alerted[npcID] and (not distance or distance > db.radius * 2) then
      -- Left the area: re-arm the alert for the next visit and take the pin down.
      alerted[npcID] = nil
      if pins[npcID] and not pins[npcID].sticky then removePin(npcID) end
    end
  end

  if #found > 0 then
    table.sort(found, function(a, b) return a.distance < b.distance end)
    for _, v in ipairs(found) do addPin(v.npcID, v.spawn, v.missing) end
    announce(found, force)
  end
end

local checkQueued = false
function scheduleCheck()
  if checkQueued then return end
  checkQueued = true
  C_Timer.After(0.5, function()
    checkQueued = false
    check()
  end)
end

-- Pin every vendor in the current zone (no proximity needed), retrying while item data loads.
local function pinZone(attempt)
  local mapID = HBD:GetPlayerZone()
  if not mapID then return end
  local found, pending = {}, 0
  for npcID, list in pairs(spawns) do
    for _, s in ipairs(ns.isVendorInSeason(npcID) and list or {}) do
      if s[1] == mapID then
        local missing, p = missingRecipes(npcID)
        pending = pending + p
        if #missing > 0 then found[#found + 1] = { npcID = npcID, spawn = s, missing = missing } end
        break
      end
    end
  end
  if pending > 0 and (attempt or 1) < 5 then
    C_Timer.After(1, function() pinZone((attempt or 1) + 1) end)
    return
  end
  local px, py, instance = playerPosition()
  for _, v in ipairs(found) do
    v.distance = px and HBD:GetWorldDistance(instance, px, py, v.spawn[4], v.spawn[5]) or 0
    addPin(v.npcID, v.spawn, v.missing, true)
  end
  table.sort(found, function(a, b) return a.distance < b.distance end)
  if #found == 0 then
    print("no vendor in this zone sells a recipe you're missing.")
  else
    announce(found, true)
  end
end

-- The popup with nothing to list: why, and what else to try.
local function showEmpty(reason)
  wipe(alertList)
  alertPage, recipePage = 1, 1
  previewing = false
  popup.prevPage:Hide()
  popup.nextPage:Hide()
  local texts = { reason, "|cff999999/vr zone pins every vendor in this zone selling one.|r" }
  local width = 260
  for i, text in ipairs(texts) do
    local line = getLine(i)
    line.left:SetText(text)
    line.right:SetText("")
    width = math.max(width, line.left:GetStringWidth() + 40)
  end
  layoutPopup(#texts, width, "Vendor Recipes", popupDuration())
end

-- The minimap button's left-click: the vendors in range right now, in a popup that stays until
-- closed (also when there are none). Clicking again closes it.
local function showNearby()
  if popup:IsShown() and not previewing then
    popup:Hide()
    return
  end
  stickyPopup = true
  local px, py, instance = playerPosition()
  if not (px and playerFaction) then
    showEmpty("|cff999999The game isn't giving your position here (an instance, or combat).|r")
    return
  end
  local found = {}
  for npcID in pairs(spawns) do
    local spawn, distance = nearestSpawn(npcID, px, py, instance)
    if distance and distance <= db.radius and ns.isVendorInSeason(npcID) then
      local missing, pending = missingRecipes(npcID)
      if pending == 0 then alerted[npcID] = true end -- shown now: no second alert for it
      if #missing > 0 then
        found[#found + 1] = { npcID = npcID, spawn = spawn, distance = distance, missing = missing }
      end
    end
  end
  if #found == 0 then
    showEmpty(("|cff999999No vendor within %d yd sells a recipe you need.|r"):format(db.radius))
    return
  end
  table.sort(found, function(a, b) return a.distance < b.distance end)
  for _, v in ipairs(found) do addPin(v.npcID, v.spawn, v.missing) end
  addAlerts(found, true)
  showPage(popupDuration())
end

---------------------------------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------------------------------

local function onOff(v) return v and "|cff00ff00on|r" or "|cffff0000off|r" end

SLASH_VENDORRECIPES1 = "/vr"
SLASH_VENDORRECIPES2 = "/vendorrecipes"
SlashCmdList.VENDORRECIPES = function(msg)
  local cmd, arg = strsplit(" ", strtrim((msg or ""):lower()), 2)
  if cmd == "on" or cmd == "off" then
    db.enabled = cmd == "on"
    if not db.enabled then clearPins() end
    print("alerts " .. onOff(db.enabled))
  elseif cmd == "radius" and tonumber(arg) then
    db.radius = math.max(20, math.min(2000, tonumber(arg)))
    print(("alert radius set to %d yards."):format(db.radius))
  elseif cmd == "sound" or cmd == "chat" or cmd == "minimap" or cmd == "worldmap" or cmd == "tomtom" then
    db[cmd] = not db[cmd]
    print(cmd .. " " .. onOff(db[cmd]))
  elseif cmd == "time" and tonumber(arg) then
    db.popupSeconds = math.max(3, tonumber(arg))
    print(("popup stays for %d seconds."):format(db.popupSeconds))
  elseif cmd == "scan" then
    wipe(alerted)
    check(true)
  elseif cmd == "zone" then
    pinZone()
  elseif cmd == "clear" then
    clearPins()
    clearAlerts()
    print("pins cleared.")
  elseif cmd == "move" then
    previewPopup()
  elseif cmd == "resetpos" then
    ns.setPopupMoved(false)
    print("alert position reset.")
  elseif cmd == "config" or cmd == "options" then
    ns.openSettings()
  elseif cmd == "alts" then
    db.alts = not db.alts
    print("pooling recipes with your other characters " .. onOff(db.alts))
    ns.poolChanged()
  elseif cmd == "chars" then
    print(("characters pooled on |cffffd100%s|r (%s):"):format(Ch.Group(), UnitFactionGroup("player") or "?"))
    for _, record in ipairs(Ch.Pool()) do
      local profs, known = {}, 0
      for prof, rank in pairs(record.professions) do profs[#profs + 1] = ("%s %d"):format(prof, rank) end
      for _ in pairs(record.known) do known = known + 1 end
      table.sort(profs)
      local specs = {}
      for spellID in pairs(record.specs or {}) do specs[#specs + 1] = ns.specLabel(spellID) end
      table.sort(specs)
      if #specs > 0 then profs[#profs + 1] = "specialized: " .. table.concat(specs, ", ") end
      print(("  %s%s: %s; %d vendor recipe%s known"):format(record.name, record == Ch.Me() and " (you)" or "",
        #profs > 0 and table.concat(profs, ", ") or "no professions", known, known == 1 and "" or "s"))
    end
    if not db.alts then print("  (pooling is off: /vr alts)") end
  elseif cmd == "forget" and arg then
    local name = Ch.Forget(arg)
    print(name and ("forgot " .. name .. ".") or ("no other character named " .. arg .. "."))
    if name then ns.poolChanged() end
  elseif cmd == "learned" then
    local vendors, recipes, newVendors = ns.Learn.Stats()
    print(("learned in game: %d vendor%s (%d not in the database), %d recipe listing%s."):format(vendors,
      vendors == 1 and "" or "s", newVendors, recipes, recipes == 1 and "" or "s"))
  elseif cmd == "resetlearned" then
    ns.Learn.Forget()
    print("learned vendors forgotten; /reload to go back to the database alone.")
  else
    print(("alerts %s, radius %d yd, sound %s, chat %s, minimap %s, world map %s%s"):format(
      onOff(db.enabled), db.radius, onOff(db.sound), onOff(db.chat), onOff(db.minimap), onOff(db.worldmap),
      TomTom and (", tomtom " .. onOff(db.tomtom)) or "") .. (db.skillRange and (", recipes up to %d skill above yours"):format(db.skillAhead) or ""))
    print("/vr on|off, radius <yards>, time <seconds>, sound, chat, minimap, worldmap, tomtom (toggles)")
    print("/vr scan (re-check nearby now), zone (pin every vendor in this zone), clear (remove pins), move (preview/drag the alert), resetpos, config (settings panel)")
    print("/vr chars (characters sharing recipes), alts (toggle sharing), forget <name>, learned (vendors learned in game), resetlearned")
  end
end

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------

local refreshQueued, mailChanged = false, false
local function queueStateRefresh()
  if refreshQueued then return end
  refreshQueued = true
  C_Timer.After(1, function()
    refreshQueued = false
    if mailChanged then
      mailChanged = false
      Ch.InvalidateCaches() -- Syndicator has updated its mailbox cache by now
    end
    refreshPins()
    refreshAlerts()
  end)
end

-- Recipe items that left the bags: read their tooltips again shortly (learned ones say so then)
local recheckList = {}
local function queueRecheck(itemIDs)
  local first = #recheckList == 0
  for _, itemID in ipairs(itemIDs) do recheckList[#recheckList + 1] = itemID end
  if not first then return end
  C_Timer.After(1, function()
    local list = recheckList
    recheckList = {}
    Ch.Recheck(list)
  end)
end

-- Learning a recipe (or a profession): read the tooltips again, then refresh the pins.
local sweepQueued = false
local function queueSweep()
  if sweepQueued then return end
  sweepQueued = true
  C_Timer.After(2, function()
    sweepQueued = false
    Ch.Sweep()
  end)
end
Ch.onSweepDone = queueStateRefresh

ns.clearPins = clearPins
ns.previewPopup = previewPopup
ns.applyPopupPosition = applyPopupPosition
-- Options.lua replaces this with one that goes through the settings checkbox, so the panel stays in sync.
ns.setPopupMoved = function(moved)
  db.popupMoved = moved
  applyPopupPosition()
end
ns.rebuildPins = rebuildPins
ns.pinZone = function() pinZone() end
ns.showNearby = showNearby
ns.scanNow = function()
  wipe(alerted)
  check(true)
end
ns.clearAll = function()
  clearPins()
  clearAlerts()
end
ns.poolChanged = function()
  queueStateRefresh()
  ns.scanNow()
end

-- Learn.lua: a merchant window showed a vendor or recipes the database didn't have.
ns.onVendorChanged = function(npcID)
  buildSpawn(npcID)
  alerted[npcID] = true -- you're standing at it: no alert for this one now
  queueSweep()
  queueStateRefresh()
end

local bankOpen = false
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
  if event == "PLAYER_LOGIN" then
    VendorRecipesDB = VendorRecipesDB or {}
    db = VendorRecipesDB
    for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end

    ns.Learn.Init(db)
    Ch.Init(db)
    Ch.UpdateProfessions()
    Ch.UpdateSpecs()
    Ch.SnapshotBags()

    local faction = UnitFactionGroup("player")
    playerFaction = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
    buildSpawns()
    applyPopupPosition()
    ns.registerSettings(db, DEFAULTS)
    ns.MinimapButton.Init(db)

    -- Not crafting or spell events (TRADE_SKILL_UPDATE, SPELLS_CHANGED): they come constantly and each
    -- re-read every recipe's tooltip. A vendor recipe is learned by using its item, which the bag
    -- update below notices.
    for _, e in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "SKILL_LINES_CHANGED",
      "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
      "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED",
      "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_TAB", "UPDATE_FACTION",
      "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", "BANK_TABS_CHANGED" }) do
      -- An event this client doesn't have must not abort the rest of the setup (the ticker below).
      if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then
        pcall(self.RegisterEvent, self, e)
      end
    end
    C_Timer.After(3, function()
      C_Timer.NewTicker(CHECK_INTERVAL, function() check() end)
      check()
    end)
    C_Timer.After(5, Ch.Sweep)
  elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
    scheduleCheck()
  elseif event == "MERCHANT_SHOW" then
    ns.Learn.OnMerchantShow()
  elseif event == "MERCHANT_UPDATE" then
    ns.Learn.OnMerchantUpdate()
  elseif event == "MERCHANT_CLOSED" then
    ns.Learn.OnMerchantClosed()
  elseif event == "SKILL_LINES_CHANGED" then
    -- also on every weapon or defense skill-up: only the professions matter
    local changed, ranked = Ch.UpdateProfessions()
    if Ch.UpdateSpecs() then queueStateRefresh() end -- a dropped profession takes its specialization
    if changed then
      ns.forgetRecipeStatus("all")
      queueSweep()
      queueStateRefresh()
    elseif ranked and (ns.forgetRecipeStatus("blocked") > 0 or db.skillRange) then
      queueStateRefresh() -- with the skill range on, a skill-up can bring recipes into range
    end
  elseif event == "UPDATE_FACTION" then
    if ns.forgetRecipeStatus("blocked") > 0 then queueStateRefresh() end
  elseif event == "NEW_RECIPE_LEARNED" or event == "LEARNED_SPELL_IN_TAB" then
    ns.forgetRecipeStatus("unknown")
    queueSweep()
    if Ch.UpdateSpecs() then queueStateRefresh() end -- e.g. just chose Tribal Leatherworking
  elseif event == "BANKFRAME_OPENED" then
    bankOpen = true
    Ch.SnapshotBank()
    queueStateRefresh()
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
    queueStateRefresh()
  elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED"
      or event == "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED" then
    local gone = Ch.SnapshotBags()
    if gone then queueRecheck(gone) end
    if bankOpen then Ch.SnapshotBank() end
    queueStateRefresh()
  elseif event == "MAIL_INBOX_UPDATE" or event == "MAIL_SEND_SUCCESS" then
    mailChanged = true
    queueStateRefresh()
  end
end)
