-- Minimap button: the standard LibDBIcon button most addons use, which handles dragging it around
-- the minimap and remembers the spot (VendorRecipesDB.minimapIcon).
--   Left-click:  the vendors in range right now, in a popup that stays until closed
--   Right-click: Options -> AddOns -> Vendor Recipes
local _, ns = ...

local NAME = "VendorRecipes"
local ICON = "Interface\\AddOns\\VendorRecipes\\media\\icon" -- the addon's own scroll-and-pin icon

local MB = {}
ns.MinimapButton = MB

local LDB = LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub("LibDBIcon-1.0", true)
local db

local launcher = LDB and LDB:NewDataObject(NAME, {
  type = "launcher",
  label = "Vendor Recipes",
  icon = ICON,
  OnClick = function(_, mouseButton)
    if mouseButton == "LeftButton" then
      ns.showNearby()
    elseif mouseButton == "RightButton" then
      ns.openSettings()
    end
  end,
  OnTooltipShow = function(tooltip)
    tooltip:AddLine("Vendor Recipes")
    tooltip:AddDoubleLine("Left-click", "Vendors in range (again to close)", 1, 0.82, 0, 1, 1, 1)
    tooltip:AddDoubleLine("Right-click", "Settings", 1, 0.82, 0, 1, 1, 1)
    tooltip:AddDoubleLine("Drag", "Move around the minimap", 1, 0.82, 0, 1, 1, 1)
  end,
})

---@param database table VendorRecipesDB
function MB.Init(database)
  db = database
  db.minimapIcon = db.minimapIcon or {}
  db.minimapIcon.hide = not db.minimapButton or nil
  if launcher and DBIcon then DBIcon:Register(NAME, launcher, db.minimapIcon) end
end

function MB.SetShown(shown)
  if not db then return end
  db.minimapIcon.hide = not shown or nil
  if DBIcon then
    if shown then DBIcon:Show(NAME) else DBIcon:Hide(NAME) end
  end
end
