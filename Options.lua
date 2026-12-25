-- Options -> AddOns -> Vendor Recipes, built on Blizzard's native Settings API.
-- Each setting reads and writes VendorRecipesDB directly, so /vr and this panel stay in sync.
local ADDON_NAME, ns = ...

local category

---@param db table VendorRecipesDB, already filled with defaults
---@param defaults table
function ns.registerSettings(db, defaults)
  local Settings = _G.Settings
  if category or not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then return end

  local layout
  category, layout = Settings.RegisterVerticalLayoutCategory("Vendor Recipes")
  local CreateCheckbox = Settings.CreateCheckbox or Settings.CreateCheckBox
  local Label = MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label

  local function register(key, name, onChange)
    local setting = Settings.RegisterAddOnSetting(category, ADDON_NAME .. "_" .. key, key, db,
      type(defaults[key]), name, defaults[key])
    if onChange then setting:SetValueChangedCallback(function(_, value) onChange(value) end) end
    return setting
  end

  local function header(text)
    if CreateSettingsListSectionHeaderInitializer then
      layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
  end

  local function checkbox(key, name, tooltip, onChange)
    CreateCheckbox(category, register(key, name, onChange), tooltip)
  end

  local function slider(key, name, tooltip, min, max, step, format, onChange)
    local options = Settings.CreateSliderOptions(min, max, step)
    if Label then
      options:SetLabelFormatter(Label.Right, function(value) return format:format(value) end)
    end
    Settings.CreateSlider(category, register(key, name, onChange), options, tooltip)
  end

  local function button(name, tooltip, onClick)
    if CreateSettingsButtonInitializer then
      layout:AddInitializer(CreateSettingsButtonInitializer(name, name, onClick, tooltip, true))
    end
  end

  header("Proximity alerts")
  checkbox("enabled", "Enable alerts",
    "Alert when you come near a vendor selling a recipe for one of your professions that you don't know and don't have in your bags or bank. Vendors and recipes missing from the database are learned whenever you open a merchant window.",
    function(value) if not value then ns.clearPins() end end)
  slider("radius", "Alert radius",
    "How close a vendor has to be, in yards, to trigger the alert. Astranaar fits in about 200.",
    50, 1000, 10, "%d yd")
  checkbox("seasonal", "Hide seasonal recipes outside their event",
    "Skip world event vendors (Smokywood Pastures for Winter Veil, Fariel Starsong for the Lunar Festival) when their event isn't running.",
    ns.scanNow)
  checkbox("alts", "Include my other characters",
    "Pool recipes with your other characters on this ruleset (PvE, PvP, RP-PvE, RP-PvP) and faction: alert for recipes they could learn, and skip recipes any of them already carries. Each character counts once it has logged in with Vendor Recipes. /vr chars lists them.",
    function() ns.poolChanged() end)
  checkbox("otherSpecs", "Show recipes for other specializations",
    "Some recipes need a profession specialization, e.g. Pattern: Devilsaur Gauntlets needs Tribal Leatherworking. Once a character has chosen one (Dragonscale, say), recipes for the others (Tribal, Elemental) can never be learned by it, so they aren't alerted. Tick this to alert them anyway. Characters that haven't chosen yet always see them.\n\nThe popup and the Shift tooltip show each recipe's specialization, in red when it isn't yours.",
    function() ns.poolChanged() end)
  checkbox("skillRange", "Hide recipes far above my skill",
    "Only alert for recipes you can learn now, or soon: those needing at most the skill range below above your skill in that profession. With Tailoring 75 and a range of 15, recipes needing up to 90 are alerted, and the Tailoring 250 ones wait until you're closer. Each of your other characters goes by its own skill. Recipes come into range as you skill up.\n\nHolding Shift over a vendor and the merchant window still show every recipe.",
    function() ns.poolChanged() end)
  slider("skillAhead", "Skill range",
    "How many skill points above your skill a recipe may need and still be alerted, when \"Hide recipes far above my skill\" is on. 0 alerts only recipes you can learn right now.",
    0, 100, 5, "+%d", function() if db.skillRange then ns.poolChanged() end end)

  header("Popup")
  slider("popupSeconds", "Popup duration",
    "Seconds the popup stays on screen. It stays while the mouse is over it.", 5, 60, 1, "%d s")
  checkbox("sound", "Play a sound", "Play the map ping sound when the popup appears.")
  checkbox("chat", "Print to chat", "Also list the vendor and recipe links in the chat window.")

  -- Not a regular toggle: dragging the alert ticks it, and unticking it (or the panel's Defaults
  -- button) puts the alert back where the breath bar appears.
  local moved = register("popupMoved", "Custom alert position", function() ns.applyPopupPosition() end)
  CreateCheckbox(category, moved,
    "Ticked automatically when you drag the alert to a new spot. Untick it, or use Defaults, to put the alert back at the top center of the screen.")
  ns.setPopupMoved = function(value)
    moved:SetValue(value)
    ns.applyPopupPosition() -- also when the value did not change, e.g. dragged a second time
  end
  button("Preview / move alert", "Show a sample alert that you can drag where you want alerts to appear.", ns.previewPopup)

  header("Target button")
  checkbox("targetButton", "Show the Target button",
    "A button under each vendor's page in the popup that targets that vendor once you are within about 100 yards. Hidden in combat (the game doesn't allow it then); it comes back when combat ends.",
    function() ns.targetSettingsChanged() end)
  checkbox("markVendors", "Mark vendors",
    "The Target button also marks every vendor of the popup within about 100 yards with a raid icon (star, circle, diamond, ...), shown next to its name on its page. Never done in a raid.\n\nWithout the popup: bind a key in Options -> Key Bindings -> AddOns -> Vendor Recipes (\"Mark the vendor under the mouse\"). Point at a vendor selling a recipe you need, or target it, and press the key. Pressed over a marked vendor with nothing left for you, it takes the mark off. Not in combat.",
    function() ns.targetSettingsChanged() end)

  header("Waypoints")
  checkbox("worldmap", "World map pins", "Pin each vendor on the world map.", ns.rebuildPins)
  checkbox("minimap", "Minimap pins", "Pin each vendor on the minimap.", ns.rebuildPins)
  if TomTom then
    checkbox("tomtom", "TomTom waypoints", "Also add a TomTom waypoint (with arrow) for each vendor.", ns.rebuildPins)
  end

  header("Minimap button")
  checkbox("minimapButton", "Show the minimap button",
    "Left-click it to list the vendors in range (it stays open until you close it), right-click it for these settings. Drag it to move it around the minimap.",
    function(value) ns.MinimapButton.SetShown(value) end)

  header("Actions")
  button("Scan now", "Check nearby vendors again, even ones that already alerted.", ns.scanNow)
  button("Pin this zone", "Pin every vendor in the current zone that sells a recipe you're missing. These pins stay until cleared.", ns.pinZone)
  button("Clear pins", "Remove every Vendor Recipes pin and close the popup.", ns.clearAll)

  Settings.RegisterAddOnCategory(category)
end

function ns.openSettings()
  if category and Settings.OpenToCategory then
    Settings.OpenToCategory(category:GetID())
  else
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Vendor Recipes|r: the settings panel is not available on this client; use /vr.")
  end
end
