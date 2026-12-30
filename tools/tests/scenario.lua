-- Vendor Recipes on WoW Forever: database + learning + characters pooled by ruleset.
local ns = NS
local C, Ch = ns.Compat, ns.Characters

M.items = {
  [9001] = { name = "Pattern: Test Vest", sub = 1 },
  [9002] = { name = "Pattern: Test Robe", sub = 2 },
  [9003] = { name = "Pattern: New Boots", sub = 1 },
  [9004] = { name = "Pattern: Known Gloves", sub = 1 },
  [9005] = { name = "Coarse Thread" },
  [9006] = { name = "Pattern: Rep Cloak", sub = 1 },
}
M.known[9004] = true
M.req[9006] = "Requires Leatherworking (200)"

check(#(ns.vendors[248196] or {}) > 0, "Forever-only vendor (Apothecary Durelle) is in the generated data")
-- a test vendor in the database
ns.vendors[900001] = { 9001, 9002, 9004, 9006 }
ns.locations[900001] = { name = "Test Vendor", faction = "A", 1429, 0.5, 0.5 }
-- vendors along a road far from everything above, for the popup's pages (1 yard = 0.001 here)
for i, spot in ipairs({ { "Aaa", 5.0 }, { "Bbb", 5.05 }, { "Ccc", 5.15 }, { "Ddd", 5.35 }, { "Eee", 5.45 }, { "Fff", 5.7 } }) do
  local npcID, itemID = 900100 + i, 9100 + i
  M.items[itemID] = { name = "Pattern: " .. spot[1], sub = 1 }
  ns.vendors[npcID] = { itemID }
  ns.locations[npcID] = { name = spot[1] .. " Vendor", faction = "A", 1429, spot[2], 5.0 }
end
-- vendors with long lists, further down the same road
local function longVendor(npcID, name, x, firstItem, count)
  local list = {}
  for i = 1, count do
    local itemID = firstItem + i - 1
    M.items[itemID] = { name = ("Pattern: %s %02d"):format(name, i), sub = 1 }
    list[i] = itemID
  end
  ns.vendors[npcID] = list
  ns.locations[npcID] = { name = name .. " Vendor", faction = "A", 1429, x, 5.0 }
end
longVendor(900201, "Long", 7.0, 9201, 30)
longVendor(900202, "Medium", 7.03, 9231, 14)
longVendor(900203, "Short", 7.05, 9245, 1)
longVendor(900204, "Later", 7.25, 9246, 1)
longVendor(900205, "Solo", 8.0, 9247, 27)
longVendor(900206, "Exact", 11.0, 9274, 13)
longVendor(900207, "Wide", 13.0, 9290, 1)
longVendor(900208, "Thin", 13.05, 9291, 1)
M.items[9290].name = "Pattern: " .. ("a very long recipe name "):rep(5)
M.items[9107] = { name = "Pattern: Second Aaa", sub = 1 }
table.insert(ns.vendors[900101], 9107)
-- limited supply: 9501 is sold in limited supply (often sold out), 9502 isn't
M.items[9501] = { name = "Pattern: Limited Leggings", sub = 1 }
M.items[9502] = { name = "Pattern: Plain Belt", sub = 1 }
ns.vendors[900300] = { 9501, 9502 }
ns.locations[900300] = { name = "Limited Vendor", faction = "A", 1429, 20.0, 20.0 }
ns.limited[900300] = { [9501] = 1 }
-- specializations: Tribal (10660) and Dragonscale (10656) Leatherworking patterns, and a limited plain one
M.items[9503] = { name = "Pattern: Tribal Gloves", sub = 1 }
M.items[9504] = { name = "Pattern: Dragonscale Vest", sub = 1 }
M.items[9505] = { name = "Pattern: Rare Cap", sub = 1 }
ns.vendors[900301] = { 9503, 9504, 9505 }
ns.locations[900301] = { name = "Spec Vendor", faction = "A", 1429, 45.0, 45.0 }
ns.specialty[9503], ns.specialty[9504] = 10660, 10656
ns.limited[900301] = { [9505] = 2 }

VendorRecipesDB = { characters = {
  ["Testguy Stormcaller@PvE"] = { name = "Testguy Stormcaller", group = "PvE", faction = "Alliance",
    syndicator = "Testguy Stormcaller-PvE", professions = { Tailoring = 75 }, known = {}, bags = {}, bank = {} },
  ["Testguy Sunderstorm@PvP"] = { name = "Testguy Sunderstorm", group = "PvP", faction = "Alliance",
    professions = { Leatherworking = 1, Tailoring = 1 }, known = {}, bags = {}, bank = {} },
  ["Testguy Hordey@PvE"] = { name = "Testguy Hordey", group = "PvE", faction = "Horde",
    professions = { Tailoring = 1 }, known = {}, bags = {}, bank = {} },
} }
-- saved by an earlier version: the limited recipe was dropped after visits where it was sold out
VendorRecipesDB.learned = { names = {}, vendors = {
  [900300] = { recipes = {}, absent = { [9501] = { n = 5, t = 0 } }, spawns = {} },
} }

M.fire("ADDON_LOADED", "VendorRecipes")
M.fire("PLAYER_LOGIN")
M.runTimers()
check(C.Ruleset() == "PvE", "ruleset PvE")
check(Ch.Me().name == "Testguy Beastweaver" and Ch.Group() == "PvE", "character 'Testguy Beastweaver' on PvE")
check(Ch.Me().professions.Leatherworking == 120 and Ch.Me().professions.Skinning == nil, "professions: Leatherworking only (Skinning has no recipes)")

-- the sweep reads every recipe tooltip once item data arrives
M.loadAll(); M.tick(10); M.loadAll(); M.tick(10)
check(Ch.Me().known[9004] == "Leatherworking", "sweep: known recipe saved for this character")
check(Ch.Me().known[9001] == nil, "sweep: unknown recipe not saved")

local pool = Ch.Pool()
check(#pool == 2 and pool[2].name == "Testguy Stormcaller", "pool: me + Stormcaller (PvP and Horde characters left out): " .. #pool)

-- ride up to the vendor
M.pos = { x = 0.5, y = 0.5, map = 1429 }
M.tick(2)
local texts = M.popupTexts()
check(M.has(texts, "3 recipes for sale nearby"), "popup: 3 recipes (" .. table.concat(texts, " / ") .. ")")
check(M.has(texts, "Test Vest") and M.has(texts, "^Leatherworking$"), "popup: Test Vest for me")
check(M.has(texts, "Test Robe") and M.has(texts, "Tailoring.*Stormcaller"), "popup: Test Robe for Stormcaller")
check(not M.has(texts, "Known Gloves"), "popup: known recipe left out")
check(M.has(texts, "Rep Cloak") and M.has(texts, "Requires Leatherworking %(200%)"), "popup: Rep Cloak with its unmet requirement")
check(M.pins.world > 0, "pins placed")

-- Shift over the vendor
M.hover, M.shift, M.tipLines = { id = 900001 }, true, {}
GameTooltip._scripts.OnTooltipSetUnit(GameTooltip)
local tip = table.concat(M.tipLines, "\n")
check(tip:find("Test Robe || Not known; |cffffd100Stormcaller") ~= nil, "tooltip names the alt who needs it")
check(tip:find("Known Gloves || Known") ~= nil, "tooltip: known")
M.hover = { id = 900001, secret = true }; M.tipLines = {}
GameTooltip._scripts.OnTooltipSetUnit(GameTooltip)
check(#M.tipLines == 0, "hidden GUID (combat): tooltip left alone, no error")
M.hover, M.shift = nil, false

-- Stormcaller keeps the robe pattern in the bank: not needed any more
VendorRecipesDB.characters["Testguy Stormcaller@PvE"].bank[9002] = true
ns.scanNow()
texts = M.popupTexts()
check(M.has(texts, "2 recipes for sale nearby") and not M.has(texts, "Test Robe"), "owned by an alt: left out")
VendorRecipesDB.characters["Testguy Stormcaller@PvE"].bank[9002] = nil

-- learning: a merchant missing from the database
M.pos = { x = 0.3, y = 0.7, map = 1453 }
M.npc = { id = 900002, name = "Forever Vendor", faction = "Alliance" }
M.merchant = { 9005, 9003 }
M.printed = {}
M.fire("MERCHANT_SHOW"); M.runTimers()
check(ns.vendors[900002] and #ns.vendors[900002] == 1 and ns.vendors[900002][1] == 9003, "learned vendor sells New Boots (thread ignored)")
local loc = ns.locations[900002]
check(loc and loc.name == "Forever Vendor" and loc.faction == "A" and loc[1] == 1453 and loc[2] == 0.3, "learned vendor placed where it was opened")
check(VendorRecipesDB.learned.vendors[900002].recipes[9003], "saved account-wide")
check(M.has(M.printed, "learned a new vendor"), "chat: learned a new vendor")
M.fire("MERCHANT_CLOSED"); M.runTimers()
-- walk away and back: it alerts like any other vendor
M.pos = { x = 0.9, y = 0.9, map = 1453 }; M.tick(2)
VendorRecipesPopup:Hide() -- an open popup would keep its page and add this vendor behind the arrows
M.pos = { x = 0.3, y = 0.7, map = 1453 }; M.tick(2)
texts = M.popupTexts()
check(M.has(texts, "Forever Vendor") and M.has(texts, "New Boots"), "learned vendor alerts")

-- the generated vendor doesn't actually sell the robe pattern: dropped after 3 visits 30+ min apart
M.npc = { id = 900001, name = "Test Vendor", faction = "Alliance" }
M.merchant = { 9001, 9004, 9006 }
for visit = 1, 3 do
  M.clock = M.clock + 31 * 60
  M.fire("MERCHANT_SHOW"); M.runTimers(); M.fire("MERCHANT_CLOSED"); M.runTimers()
  local still = false
  for _, id in ipairs(ns.vendors[900001]) do if id == 9002 then still = true end end
  check(still == (visit < 3), ("visit %d: robe pattern %s"):format(visit, still and "kept" or "dropped"))
end
-- two quick visits only count once
M.npc = { id = 900002, name = "Forever Vendor", faction = "Alliance" }
M.merchant = { 9005 }
M.fire("MERCHANT_SHOW"); M.runTimers(); M.fire("MERCHANT_CLOSED"); M.runTimers()
check(ns.vendors[900002][1] == 9003, "learned recipe not dropped by a visit where it is sold out")

-- Syndicator's cache of an alt's mailbox counts as owned
Syndicator = { API = { GetByCharacterFullName = function(key)
  if key == "Testguy Stormcaller-PvE" then return { bags = {}, bank = {}, mail = { { itemID = 9003, itemCount = 1 } } } end
end } }
Ch.InvalidateCaches()
check(Ch.Owner(9003) == "Testguy Stormcaller", "Syndicator mailbox of an alt counts as owned")
-- Forever: Syndicator keeps the bank in its character bank tabs ("bank" stays empty)
Syndicator = { API = { GetByCharacterFullName = function(key)
  if key == "Testguy Stormcaller-PvE" then
    return { bags = {}, bank = {}, mail = {}, bankTabs = { { slots = { {}, { itemID = 9003, itemCount = 1 } } } } }
  end
end } }
Ch.InvalidateCaches()
check(Ch.Owner(9003) == "Testguy Stormcaller", "Syndicator bank tab of an alt counts as owned")
Syndicator = nil; Ch.InvalidateCaches()

-- bags snapshot
M.bags[0] = { 9005, 9001 }
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(Ch.Me().bags[9001] == true and Ch.Me().bags[9005] == nil, "bag snapshot keeps recipes only")
M.bags[6] = { 9006 }
M.fire("BANKFRAME_OPENED"); M.runTimers()
check(Ch.Me().bank[9006] == true, "bank tab snapshot")

-- pooling off
SlashCmdList.VENDORRECIPES("alts")
check(#Ch.Pool() == 1 and #Ch.AltsNeeding(9002) == 0, "/vr alts turns pooling off")
SlashCmdList.VENDORRECIPES("alts")
SlashCmdList.VENDORRECIPES("chars")
SlashCmdList.VENDORRECIPES("learned")
SlashCmdList.VENDORRECIPES("")

-- hidden position (instance / combat): no error
M.pos.secret = true; M.tick(3); M.pos.secret = nil
check(true, "hidden position: no error")

-- an engineer's summoned Repair Bot (real data): never placed, not even after opening one
check(ns.locations[254695] and ns.locations[254695].summoned and #ns.locations[254695] == 0, "Repair Bot: no fixed spot in the data")
M.items[21219] = { name = "Recipe: Sagefish Delight", sub = 1 }
VendorRecipesPopup:Hide()
VendorRecipesDB.learned.vendors[254695] = { recipes = {}, absent = {}, spawns = { { 1436, 0.539, 0.5172 } } } -- saved by 1.3.0
M.pos = { x = 0.539, y = 0.5172, map = 1436 }
M.npc = { id = 254695, name = "Repair Bot", faction = "Alliance" }
M.merchant = { 21219 }
M.fire("MERCHANT_SHOW"); M.runTimers(); M.fire("MERCHANT_CLOSED"); M.runTimers()
check(#ns.locations[254695] == 0, "Repair Bot: opening it doesn't place it")
check(#VendorRecipesDB.learned.vendors[254695].spawns == 1, "Repair Bot: no new spawn saved")
VendorRecipesPopup:Hide()
M.tick(2); ns.scanNow()
check(not M.has(M.popupTexts(), "Sagefish"), "Repair Bot: no alert where one stood")
M.npc, M.merchant = nil, {}

-- rulesets
M.rules = { [1] = true, [2] = true }
check(C.Ruleset() == "RP-PvP" and C.SyndicatorKey() == "Testguy Beastweaver-RPPvP", "RP-PvP ruleset, Syndicator key")
M.rules = { [2] = true }
check(C.Ruleset() == "RP-PvE", "RP-PvE ruleset")
M.rules = { [3] = true }
check(C.Ruleset() == "Hardcore", "Hardcore apart")
M.rules = {}

-- forgetting a character
SlashCmdList.VENDORRECIPES("forget stormcaller")
check(VendorRecipesDB.characters["Testguy Stormcaller@PvE"] == nil, "/vr forget stormcaller")

---------------------------------------------------------------------------------------------------
-- The popup pages through vendors, and new alerts join it rather than replacing it
---------------------------------------------------------------------------------------------------
local popup = VendorRecipesPopup
local function ride(x) M.pos = { x = x, y = 5.0, map = 1429 }; M.tick(1) end
local function shows(pat) return M.has(M.popupTexts(), pat) end
popup:Hide()

-- three vendors in range at once: one page each, nearest first
ride(5.0)
check(shows("Vendor 1 of 3") and shows("3 of 3") == false, "pages: three vendors, on the first (" .. table.concat(M.popupTexts(), " / ") .. ")")
check(shows("4 recipes nearby"), "pages: the title counts every vendor's recipes")
check(shows("Aaa Vendor") and not shows("Bbb Vendor"), "pages: only one vendor on a page")
check(popup.prevPage._shown and popup.nextPage._shown, "pages: arrows shown")
local w, h = popup:GetWidth(), popup:GetHeight()
popup.remaining = 1
popup.nextPage:Click()
check(shows("Vendor 2 of 3") and shows("Bbb Vendor") and not shows("Aaa Vendor"), "next arrow: second vendor")
check(popup.remaining == VendorRecipesDB.popupSeconds, "next arrow: fresh countdown to read the page")
check(popup:GetWidth() == w and popup:GetHeight() == h, "pages: same size, so the arrows stay under the mouse")
popup.nextPage:Click(); popup.nextPage:Click()
check(shows("Vendor 1 of 3"), "next arrow wraps past the last vendor")
popup.prevPage:Click()
check(shows("Vendor 3 of 3") and shows("Ccc Vendor"), "previous arrow wraps past the first vendor")

-- a vendor coming into range while the popup is open must not overwrite it
ride(5.2)
check(shows("Vendor 3 of 4") and shows("Ccc Vendor"), "new vendor joins an open popup, page kept")
popup.nextPage:Click()
check(shows("Vendor 4 of 4") and shows("Ddd Vendor"), "the new vendor is one arrow away")
popup.prevPage:Click()

-- the distance shown is current, not from when the vendor alerted
check(shows("~50 yd"), "pages: distance is up to date (" .. table.concat(M.popupTexts(), " / ") .. ")")

-- popup gone, next vendor: opens on the news, with the ones you're still near behind the arrows
popup:Hide()
ride(5.3)
check(shows("Vendor 5 of 5") and shows("Eee Vendor"), "popup reopens on the new vendor, nearby ones kept")

-- vendors left behind drop out at the next alert, not while you're reading
popup:Hide()
ride(5.6)
check(shows("Vendor 3 of 3") and shows("Fff Vendor"), "vendors left behind are gone from the pages")
popup.prevPage:Click(); popup.prevPage:Click()
check(shows("Vendor 1 of 3") and shows("Ddd Vendor"), "the ones still near are kept")

-- leaving while it's open doesn't pull a page away
ride(6.0)
check(shows("Vendor 1 of 3") and shows("Ddd Vendor"), "riding off with the popup open keeps the page")
ride(5.65)

-- getting a recipe drops its vendor, keeps you on your page, and doesn't extend the countdown
popup.nextPage:Click()
check(shows("Vendor 2 of 3") and shows("Eee Vendor"), "on Eee")
popup.remaining = 7
local played = #M.sounds
M.bags[0] = { 9104 }
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(shows("Vendor 1 of 2") and shows("Eee Vendor"), "vendor with nothing left drops out, same vendor on screen")
check(popup.remaining == 7, "an update doesn't restart the countdown")
check(#M.sounds == played, "an update doesn't play the alert sound")
M.bags[0] = { 9104, 9105 }
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(shows("Fff Vendor") and shows("^1 recipe for sale nearby"), "one vendor left: the usual title")
check(not popup.prevPage._shown and not popup.nextPage._shown, "one vendor left: no arrows")
M.bags[0] = { 9104, 9105, 9106 }
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(not popup._shown, "nothing left: the popup closes")
M.bags[0] = {}
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()

-- the preview isn't overwritten by an update, and has no arrows
ride(5.0); popup:Hide()
SlashCmdList.VENDORRECIPES("scan")
check(shows("Vendor 1 of 3"), "/vr scan starts over with what's nearby")
SlashCmdList.VENDORRECIPES("move")
check(shows("preview") and not popup.nextPage._shown, "preview: no arrows")
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(shows("preview"), "preview: an update leaves it alone")

-- /vr zone and /vr scan start over, dropping pages that an ordinary alert would keep
SlashCmdList.VENDORRECIPES("zone"); M.runTimers()
local zoneCount = 0
for _, text in ipairs(M.popupTexts()) do zoneCount = tonumber(text:match("^Vendor 1 of (%d+)")) or zoneCount end
check(zoneCount >= 6, "/vr zone: pages for the whole zone, not just what's near: " .. zoneCount)
SlashCmdList.VENDORRECIPES("scan")
check(shows("Vendor 1 of 3"), "/vr scan with the popup open: only what's near")
M.pos.map = 1453
SlashCmdList.VENDORRECIPES("zone"); M.runTimers()
check(shows("Vendor 1 of 2"), "/vr zone with the popup open: only that zone's two vendors")
M.pos.map = 1429

-- /vr clear empties the pages: the next alert doesn't bring them back, even while still nearby
SlashCmdList.VENDORRECIPES("scan")
check(shows("Vendor 1 of 3"), "three vendors before clearing")
SlashCmdList.VENDORRECIPES("clear")
check(not popup._shown, "/vr clear closes the popup")
ride(5.2)
check(shows("^1 recipe for sale nearby") and shows("Ddd Vendor"), "/vr clear emptied the pages (" .. table.concat(M.popupTexts(), " / ") .. ")")

---------------------------------------------------------------------------------------------------
-- A vendor with a long list takes several pages
---------------------------------------------------------------------------------------------------
local function away() popup:Hide(); M.pos = { x = 20, y = 5.0, map = 1429 }; M.tick(1) end

-- on its own: 13 recipes a page, and nothing pushed off to chat
away(); ride(8.0)
check(shows("^27 recipes for sale nearby  %(page 1 of 3%)"), "long vendor: page 1 of 3 (" .. table.concat(M.popupTexts(), " / ") .. ")")
check(shows("Solo 01") and shows("Solo 13") and not shows("Solo 14"), "long vendor: first page holds recipes 1 to 13")
check(not shows("see chat"), "long vendor: nothing left for chat")
check(popup.prevPage._shown and popup.nextPage._shown, "long vendor: arrows, even with one vendor")
local soloW, soloH = popup:GetWidth(), popup:GetHeight()
popup.nextPage:Click()
check(shows("page 2 of 3") and shows("Solo 14") and shows("Solo 26") and not shows("Solo 13") and not shows("Solo 27"), "long vendor: second page")
check(shows("Solo Vendor"), "long vendor: every page names the vendor")
popup.nextPage:Click()
check(shows("page 3 of 3") and shows("Solo 27"), "long vendor: last page holds the last recipe")
check(popup:GetWidth() == soloW and popup:GetHeight() == soloH, "long vendor: a short page keeps the size")
popup.nextPage:Click()
check(shows("page 1 of 3") and shows("Solo 01"), "long vendor: next wraps to page 1")
popup.prevPage:Click()
check(shows("page 3 of 3"), "long vendor: previous wraps to the last page")

-- the widest line on any page sets the width of every page
away(); ride(13.0)
check(shows("very long recipe name") and popup:GetWidth() >= 120 * 6, "width: fits the long recipe name")
popup.nextPage:Click()
check(shows("Thin Vendor") and popup:GetWidth() >= 120 * 6, "width: a narrow page keeps it")
popup.title.GetStringWidth = function() return 900 end -- a title wider than any line
popup.nextPage:Click()
check(popup:GetWidth() >= 900 + 120, "width: the title clears the arrows and close button")
popup.title.GetStringWidth = nil

-- exactly one full page needs no arrows
away(); ride(11.0)
check(shows("^13 recipes for sale nearby$") and shows("Exact 13"), "a full page is still one page")
check(not popup.nextPage._shown, "a full page: no arrows")

-- with other vendors: the arrows run through every page of every vendor
away(); ride(7.0)
check(shows("Vendor 1 of 3, page 1 of 3") and shows("Long 01"), "mixed: first vendor, first page (" .. table.concat(M.popupTexts(), " / ") .. ")")
check(shows("45 recipes nearby"), "mixed: the title counts all recipes")
local mixW, mixH = popup:GetWidth(), popup:GetHeight()
popup.nextPage:Click(); popup.nextPage:Click()
check(shows("Vendor 1 of 3, page 3 of 3") and shows("Long 30"), "mixed: the vendor's last page")
popup.nextPage:Click()
check(shows("Vendor 2 of 3, page 1 of 2") and shows("Medium 01"), "mixed: next moves on to the next vendor's page 1")
popup.nextPage:Click(); popup.nextPage:Click()
check(shows("Vendor 3 of 3  ") and shows("Short 01"), "mixed: a one-page vendor doesn't mention pages")
check(popup:GetWidth() == mixW and popup:GetHeight() == mixH, "mixed: same size on every page")
popup.nextPage:Click()
check(shows("Vendor 1 of 3, page 1 of 3"), "mixed: next wraps to the first vendor")
popup.prevPage:Click()
check(shows("Vendor 3 of 3  "), "mixed: previous wraps back through the one-page vendor")
popup.prevPage:Click()
check(shows("Vendor 2 of 3, page 2 of 2") and shows("Medium 14"), "mixed: previous lands on the last page of the vendor before")

-- a vendor joining the open popup leaves the page alone
ride(7.1)
check(shows("Vendor 2 of 4, page 2 of 2") and shows("Medium 14"), "mixed: a new vendor keeps the page")
away()
ride(7.0)
check(shows("page 1 of 3") and shows("Long 01"), "reopening starts at the first page")

-- the list gets shorter under you: stay on a page that exists
popup.nextPage:Click(); popup.nextPage:Click()
check(shows("page 3 of 3"), "on the last page")
M.bags[0] = { 9227, 9228, 9229, 9230 } -- 26 left: two pages
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(shows("page 2 of 2") and shows("Long 26"), "list shrinks: moved to the new last page")

-- the vendor on screen sells out: the next one starts at its first page
local all = {}
for id = 9201, 9230 do all[#all + 1] = id end
M.bags[0] = all
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(shows("page 1 of 2") and shows("Medium 01"), "vendor sold out: the next vendor's first page")
M.bags[0] = {}
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()

---------------------------------------------------------------------------------------------------
-- Minimap button: left-click lists the vendors in range and stays open, right-click opens settings
---------------------------------------------------------------------------------------------------
local B = M.button
local function waitLong() popup._scripts.OnUpdate(popup, 1000) end
local function leftClick() B.obj.OnClick(nil, "LeftButton") end
check(B.registered == "VendorRecipes" and B.obj and B.obj.icon == "Interface\\AddOns\\VendorRecipes\\media\\icon", "button: registered, with the addon's own icon")
check(B.shown == true and VendorRecipesDB.minimapIcon ~= nil, "button: shown by default, its spot saved in minimapIcon")

-- vendors in range that already alerted: the click shows them again, and they stay
away(); ride(5.0)
popup:Hide()
local before = #M.printed
leftClick()
check(shows("Vendor 1 of 3") and shows("Aaa Vendor"), "left-click: the vendors in range (" .. table.concat(M.popupTexts(), " / ") .. ")")
check(#M.printed == before, "left-click: no chat spam for vendors you already saw")
waitLong()
check(popup._shown, "left-click: stays open past the popup duration")
popup.nextPage:Click(); waitLong()
check(popup._shown and shows("Vendor 2 of 3"), "left-click: paging keeps it open")
leftClick()
check(not popup._shown, "left-click again closes it")

-- nothing in range: it still opens, and says so
away()
leftClick()
check(shows("^Vendor Recipes$") and shows("No vendor within 200 yd"), "empty: says nothing is in range (" .. table.concat(M.popupTexts(), " / ") .. ")")
check(not popup.prevPage._shown and not popup.nextPage._shown, "empty: no arrows")
waitLong()
check(popup._shown, "empty: stays open too")

-- an alert arriving while it's open takes the window over, still staying open
ride(5.0)
check(shows("Vendor 1 of 3") and not shows("No vendor within"), "alert fills the open window")
waitLong()
check(popup._shown, "alert in the opened window: still stays")

-- once closed, alerts are back to the usual countdown
popup:Hide()
away(); ride(5.0)
check(popup._shown and popup.remaining == VendorRecipesDB.popupSeconds, "after closing: normal countdown again")
waitLong()
check(not popup._shown, "after closing: an alert fades as usual")

-- a preview on screen doesn't count as open: the click shows the list
ns.previewPopup()
leftClick()
check(shows("Vendor 1 of 3") or shows("No vendor within"), "left-click over a preview shows the list")
popup:Hide()

-- no position from the game (instance, combat): it says why
local pos = M.pos
M.pos = nil
leftClick()
check(shows("isn't giving your position"), "no position: explains")
popup:Hide()
M.pos = pos

-- opened by hand before the proximity check gets there: the check doesn't alert them again
away()
M.pos = { x = 5.0, y = 5.0, map = 1429 } -- arrived, no check yet
leftClick()
local printedBefore = #M.printed
M.tick(1)
check(#M.printed == printedBefore and shows("Vendor 1 of 3"), "opened by hand: no second alert for the same vendors")
popup:Hide()

-- right-click: the settings page
local opened = false
local realOpen = ns.openSettings
ns.openSettings = function() opened = true end
B.obj.OnClick(nil, "RightButton")
check(opened and not popup._shown, "right-click opens the settings")
ns.openSettings = realOpen

-- hiding the button from the settings
ns.MinimapButton.SetShown(false)
check(B.shown == false and VendorRecipesDB.minimapIcon.hide == true, "button hidden")
ns.MinimapButton.SetShown(true)
check(B.shown == true and VendorRecipesDB.minimapIcon.hide == nil, "button shown again")
local off = { minimapButton = false }
ns.MinimapButton.Init(off)
check(B.shown == false, "button: stays hidden at login when turned off")
ns.MinimapButton.Init(VendorRecipesDB)

-- Target button: marks the vendors within 100 yd (raid icon = place in the list), then targets the
-- vendor of the page on screen; frozen in combat; no marks in a raid; both can be turned off.
away()
M.pos = { x = 5.0, y = 5.0, map = 1429 }
leftClick() -- Aaa here, Bbb at 50 yd, Ccc at 150 yd
local tb = VendorRecipesTargetButton
local AAA, BBB, CCC = 900101, 900102, 900103
local function macro() return tb:GetAttribute("macrotext") or "" end
local function finalTarget() local last; for n in macro():gmatch("/targetexact ([^\n]+)") do last = n end return last end
local function markLines() local n = 0; for _ in macro():gmatch("/tm [1-8]") do n = n + 1 end return n end
local function click(reach)
  M.reach = reach or { ["Aaa Vendor"] = AAA, ["Bbb Vendor"] = BBB, ["Ccc Vendor"] = CCC }
  M.runMacro(macro())
  tb._scripts.OnClick(tb, "LeftButton", false)
end
check(tb:IsShown() and tb:GetAttribute("type") == "macro" and finalTarget() == "Aaa Vendor",
  "target: ends on the vendor of the first page")
check(tb:IsEnabled() and tb:GetText() == "Target Aaa Vendor", "target: in range, named on the button")
check(macro():find("^/cleartarget\n/targetexact Bbb Vendor\n/tm 0\n/tm 2\n") and not macro():find("/run"), "macro: the game's /tm command (Forever ignores addon code here)")
check(popup._h == 38 + 3 * 16 + 26, "target: the popup has room for it (" .. tostring(popup._h) .. ")")
check(tb._point and tb._point[2] == popup, "target: sits on the popup")
check(shows("RaidTargetingIcon_1:0|t |cffffd100Aaa Vendor"), "pages show each vendor's icon (Aaa: star)")
M.marks, M.target = {}, nil
click()
check(M.target == AAA and M.marks[AAA] == 1 and M.marks[BBB] == 2 and M.marks[CCC] == nil,
  "click: Aaa star, Bbb circle, Ccc (150 yd) unmarked, Aaa targeted")
click()
check(M.marks[AAA] == 1 and M.marks[BBB] == 2, "clicking again doesn't toggle the icons off")
M.marks, M.target = {}, CCC -- something else targeted before
click({ ["Aaa Vendor"] = AAA }) -- Bbb not found by the game
check(M.marks[AAA] == 1 and M.marks[BBB] == nil and M.marks[CCC] == nil and M.target == AAA, "a vendor the game can't find: its icon not put on another")
popup.nextPage:Click()
check(finalTarget() == "Bbb Vendor" and tb:IsEnabled() and markLines() == 2, "target: follows the page (vendor 2, 50 yd)")
popup.nextPage:Click()
check(finalTarget() == "Bbb Vendor" and markLines() == 2 and tb:IsEnabled() and tb:GetText() == "Mark 2 in range",
  "vendor 3 at 150 yd: the button marks the 2 in range")
M.pos.x = 5.1
popup._scripts.OnUpdate(popup, 1.1)
check(finalTarget() == "Ccc Vendor" and markLines() == 3, "walking within 100 yd of vendor 3: it is marked and targeted")
local names = { ns.locations[AAA].name, ns.locations[BBB].name }
ns.locations[AAA].name, ns.locations[BBB].name = ("A"):rep(120), ("B"):rep(120)
popup._scripts.OnUpdate(popup, 1.1)
check(#macro() <= 255 and markLines() == 2 and finalTarget() == "Ccc Vendor",
  "macro kept under 255 characters: the page's vendor first, others while they fit (" .. #macro() .. ")")
ns.locations[AAA].name, ns.locations[BBB].name = names[1], names[2]
popup._scripts.OnUpdate(popup, 1.1)
M.pos.x = 30
popup._scripts.OnUpdate(popup, 1.1)
check(not tb:IsEnabled() and macro() == "" and tb:GetText():find("within 100 yd"), "all far away: not clickable")
M.pos.x = 5.1
popup._scripts.OnUpdate(popup, 1.1)

-- in a raid: targets only
IsInRaid = function() return true end
M.fire("GROUP_ROSTER_UPDATE")
check(markLines() == 0 and finalTarget() == "Ccc Vendor" and not shows("RaidTargetingIcon"), "raid: no marks, no icons, still targets")
M.marks, M.target = {}, nil
click()
check(next(M.marks) == nil and M.target == CCC, "raid: a click marks nothing")
IsInRaid = nil
M.fire("GROUP_ROSTER_UPDATE")
check(markLines() == 3 and shows("RaidTargetingIcon_3"), "left the raid: marks again")

-- settings
VendorRecipesDB.markVendors = false; ns.targetSettingsChanged()
check(markLines() == 0 and finalTarget() == "Ccc Vendor" and not shows("RaidTargetingIcon"), "marking off: targets only")
VendorRecipesDB.markVendors = true
VendorRecipesDB.targetButton = false; ns.targetSettingsChanged()
check(not tb:IsShown() and popup._h == 38 + 3 * 16 and not shows("RaidTargetingIcon"), "button off: gone, no room, no icons")
VendorRecipesDB.targetButton = true; ns.targetSettingsChanged()
check(tb:IsShown() and popup._h == 38 + 3 * 16 + 26, "button on again")

-- combat
local before = macro()
M.fire("PLAYER_REGEN_DISABLED"); M.combat = true
check(not tb:IsShown() and popup.targetNote._shown, "combat: button hidden, the note says why")
check(rawget(tb, "_point") == nil, "combat: let go of the popup")
popup.prevPage:Click()
check(macro() == before and not tb:IsShown(), "combat: paging leaves the secure button alone")
popup:Hide()
check(not tb:IsShown(), "combat: closing the popup works")
M.combat = false; M.fire("PLAYER_REGEN_ENABLED")
check(not tb:IsShown(), "after combat, popup closed: no button")
leftClick()
before = finalTarget()
M.fire("PLAYER_REGEN_DISABLED"); M.combat = true
popup.nextPage:Click()
M.combat = false; M.fire("PLAYER_REGEN_ENABLED")
local name = finalTarget()
check(tb:IsShown() and name ~= before and name and shows(name) and not popup.targetNote._shown,
  "after combat: back, on the page now shown (" .. tostring(name) .. ")")
popup:Hide()
check(not tb:IsShown(), "closing the popup hides it")
ns.previewPopup()
check(not tb:IsShown(), "preview: no button")
popup:Hide()
M.pos = { x = 30, y = 30, map = 1429 }
leftClick()
check(shows("No vendor within") and not tb:IsShown() and popup._h == 38 + 2 * 16, "nothing in range: no button, no room for it")
popup:Hide()

-- a vendor with nothing left to buy: its icon comes off at the next click while it is in reach
M.pos = { x = 5.0, y = 5.0, map = 1429 }
leftClick()
M.marks, M.target, M.printed = {}, nil, {}
click()
check(M.marks[AAA] == 1 and M.marks[BBB] == 2, "done: Aaa and Bbb marked")
M.bags[0] = { 9101, 9107 } -- Aaa's two recipes now in the bags
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(M.marks[AAA] == 1 and M.has(M.printed, "Aaa Vendor.*nothing more for you"), "done: told in chat; the icon stays until a click")
check(macro():find("/cleartarget\n/targetexact Aaa Vendor\n/tm 0\n", 1, true) ~= nil and not shows("Aaa Vendor"),
  "done: the next click takes it off (Aaa no longer on the pages)")
click()
check(M.marks[AAA] == nil and M.marks[BBB] == 1, "done: clicked: Aaa's icon off; Bbb, now first, has the star")
check(not macro():find("Aaa Vendor", 1, true), "done: taken off once only (a new mark by hand stays)")
M.pos.x = 30; popup._scripts.OnUpdate(popup, 1.1)
M.bags[0] = { 9101, 9107, 9102 } -- Bbb done too, while far away
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
popup._scripts.OnUpdate(popup, 1.1)
check(not macro():find("Bbb Vendor", 1, true), "done: out of reach: waits")
M.pos.x = 5.0; popup._scripts.OnUpdate(popup, 1.1)
check(macro():find("/targetexact Bbb Vendor\n/tm 0", 1, true) ~= nil and tb:IsEnabled() and tb:GetText() == "Clear 1 mark",
  "done: back in reach: the button clears it (nothing else in reach)")
click()
check(M.marks[BBB] == nil, "done: Bbb's icon off")
M.bags[0], M.target, M.marks = nil, nil, {}
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
popup:Hide()

-- Mark key: a key binding clicks a hidden secure button whose /tm macro follows the mouse and target
local mb = VendorRecipesMarkButton
local TV, DDD = 900001, 900104
local BINDING = "CLICK VendorRecipesMarkButton:LeftButton"
local function keyMacro() return mb:GetAttribute("macrotext") or "" end
local function press()
  M.now = M.now + 5
  M.runMacro(keyMacro())
  mb._scripts.OnClick(mb, "LeftButton", false)
end
local function hover(id) M.hover = id and { id = id } or nil; M.fire("UPDATE_MOUSEOVER_UNIT") end
local function tipFor(id)
  M.hover, M.tipLines = { id = id }, {}
  GameTooltip._scripts.OnTooltipSetUnit(GameTooltip)
  return table.concat(M.tipLines, "\n")
end
check(mb:GetAttribute("type") == "macro" and _G["BINDING_NAME_" .. BINDING] and BINDING_HEADER_VENDORRECIPES == "Vendor Recipes",
  "key: a secure macro button with a named binding")
M.marks, M.target, M.printed = {}, nil, {}
check(not tipFor(TV):find("Press"), "key: unbound: no hint on the tooltip")
M.bindings[BINDING] = "F"
hover(TV)
local I1, I2 = tonumber(keyMacro():match("!(%d)$")), nil
check(I1 and I1 > 1 and keyMacro() == "/tm [@mouseover,exists] !" .. I1,
  "key: macro for the vendor under the mouse; not the star, page 1's (" .. keyMacro() .. ")")
check(tipFor(TV):find(("Press F to mark it |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t"):format(I1), 1, true) ~= nil,
  "key: bound: the tooltip says which key and icon")
hover(TV)
press()
check(M.marks[TV] == I1, "key: pressed over the vendor: marked")
press()
check(M.marks[TV] == I1, "key: pressed again: not toggled off")
hover(nil); M.target = DDD; M.fire("PLAYER_TARGET_CHANGED")
I2 = tonumber(keyMacro():match("!(%d)$"))
check(I2 and I2 ~= I1 and keyMacro() == "/tm [@target,exists] !" .. I2, "key: nothing under the mouse: the target, with a free icon (" .. keyMacro() .. ")")
press()
check(M.marks[DDD] == I2 and M.marks[TV] == I1, "key: target marked, the other kept")
hover(12345) -- a unit that sells nothing
check(keyMacro() == "/tm [@target,exists] !" .. I2, "key: something else under the mouse is never marked")
M.marks[DDD] = nil; press()
check(M.marks[12345] == nil and M.marks[DDD] == I2, "key: pressed: the target, not the unit under the mouse")
hover(TV)
check(keyMacro() == "/tm [@mouseover,exists] !" .. I1 .. "; [@target,exists] !" .. I2, "key: both: the mouse first")
M.marks = {}; press()
check(M.marks[TV] == I1 and M.marks[DDD] == nil, "key: both: only the vendor under the mouse")
-- not a vendor at all: told what to do
hover(12345); M.target = nil; M.fire("PLAYER_TARGET_CHANGED"); M.printed = {}
check(keyMacro() == "", "key: no vendor around: nothing to do")
press()
check(M.has(M.printed, "Point at"), "key: pressed for nothing: a hint in chat")
-- combat: the macro can't follow the mouse then, so it does nothing
hover(TV)
M.fire("PLAYER_REGEN_DISABLED"); M.combat = true
check(keyMacro() == "", "key: combat: emptied")
hover(DDD)
check(keyMacro() == "", "key: combat: not rebuilt")
M.combat = false; M.fire("PLAYER_REGEN_ENABLED")
check(keyMacro() == "/tm [@mouseover,exists] !" .. I2, "key: after combat: back for the vendor under the mouse")
-- raid and the setting
IsInRaid = function() return true end
M.fire("GROUP_ROSTER_UPDATE"); M.printed = {}
check(keyMacro() == "" and not tipFor(TV):find("Press"), "key: raid: no marks, no hint")
hover(TV); press()
check(M.has(M.printed, "raid"), "key: raid: told why")
IsInRaid = nil
VendorRecipesDB.markVendors = false; M.printed = {}
hover(TV)
check(keyMacro() == "", "key: marking off: nothing")
press()
check(M.has(M.printed, "off in the options"), "key: marking off: told why")
VendorRecipesDB.markVendors = true
-- bought out: the key takes its mark off, once
hover(TV); M.marks = {}; press()
check(M.marks[TV] == I1, "key: Test Vendor marked again")
M.bags[0] = { 9001, 9006 } -- its last two recipes for you, in the bags
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(keyMacro() == "/tm [@mouseover,exists] 0" and tipFor(TV):find("take its mark off", 1, true) ~= nil,
  "key: bought out: the key takes its mark off (" .. keyMacro() .. ")")
hover(TV); press()
check(M.marks[TV] == nil and keyMacro() == "", "key: mark off, then nothing more to do there")
M.bags[0], M.marks, M.hover, M.target = nil, {}, nil, nil
M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
---------------------------------------------------------------------------------------------------
-- Memory: recipe tooltips are read once and kept until something can change the answer
---------------------------------------------------------------------------------------------------
local reads = 0
local realGetHyperlink = C_TooltipInfo.GetHyperlink
C_TooltipInfo.GetHyperlink = function(link) reads = reads + 1; return realGetHyperlink(link) end
local S = ns.getRecipeStatus
local function readsFor(fn) local before = reads; fn(); M.runTimers(); M.tick(3); M.runTimers(); return reads - before end

M.runTimers(); M.tick(3); M.runTimers() -- what the scenarios above left to do
S(9001); S(9006); S(9004)
check(readsFor(function() for _ = 1, 3 do tipFor(TV); hover(TV) end end) == 0,
  "memory: hovering a vendor again and again reads no tooltip")
check(readsFor(function() for _, e in ipairs({ "TRADE_SKILL_UPDATE", "CRAFT_UPDATE", "SPELLS_CHANGED" }) do M.fire(e) end end) == 0,
  "memory: crafting and spell events read no tooltip")
check(readsFor(function()
  table.insert(M.skills, { name = "Swords", rank = 10 }); M.fire("SKILL_LINES_CHANGED")
  M.skills[#M.skills].rank = 11; M.fire("SKILL_LINES_CHANGED")
end) == 0, "memory: a weapon skill-up reads no tooltip")
table.remove(M.skills); M.fire("SKILL_LINES_CHANGED"); M.runTimers()

-- what still has to be noticed
check(S(9006) == ns.STATUS_BLOCKED, "status: Rep Cloak blocked")
M.req[9006] = nil
M.skills[2].rank = 200; M.fire("SKILL_LINES_CHANGED"); M.runTimers()
check(S(9006) == ns.STATUS_LEARNABLE, "status: profession skill up: a blocked recipe is read again")
M.req[9006] = "Requires Leatherworking (200)"
M.fire("UPDATE_FACTION"); M.runTimers()
check(S(9006) == ns.STATUS_LEARNABLE, "status: reputation: learnable recipes not read again")
check(readsFor(function() M.fire("UPDATE_FACTION") end) == 0, "status: reputation with nothing blocked: no reads")
-- learning a recipe from its item: it leaves the bags
M.bags[0] = { 9001 }; M.fire("BAG_UPDATE_DELAYED"); M.runTimers()
check(S(9001) == ns.STATUS_LEARNABLE, "status: Test Vest learnable")
M.known[9001] = true; M.bags[0] = {}
M.fire("BAG_UPDATE_DELAYED"); M.runTimers(); M.tick(3); M.runTimers()
check(S(9001) == ns.STATUS_KNOWN and Ch.Me().known[9001] == "Leatherworking",
  "status: a recipe item used up (learned): read again, known and saved")
-- learned another way (a trainer)
check(S(9003) ~= ns.STATUS_KNOWN, "status: New Boots not known")
M.known[9003] = true
M.fire("NEW_RECIPE_LEARNED"); M.runTimers(); M.tick(40); M.runTimers()
check(S(9003) == ns.STATUS_KNOWN, "status: NEW_RECIPE_LEARNED: unknown recipes read again")
-- a new profession: everything again
local n = readsFor(function() table.insert(M.skills, { name = "Tailoring", rank = 1 }); M.fire("SKILL_LINES_CHANGED") end)
check(n > 0 and Ch.HasProfession("Tailoring"), "status: a new profession: its recipes read (" .. n .. ")")
table.remove(M.skills); M.fire("SKILL_LINES_CHANGED"); M.runTimers(); M.tick(40)
M.known[9001], M.known[9003] = nil, nil

-- Syndicator: an alt's recipes kept across bag updates, read again after the mail changes
-- (Stormcaller was forgotten above: back in the pool; the pool is rebuilt when the alts setting changes)
VendorRecipesDB.characters["Testguy Stormcaller@PvE"] = { name = "Testguy Stormcaller", group = "PvE", faction = "Alliance",
  syndicator = "Testguy Stormcaller-PvE", professions = { Tailoring = 75 }, known = {}, bags = {}, bank = {} }
SlashCmdList.VENDORRECIPES("alts"); SlashCmdList.VENDORRECIPES("alts")
local synReads = 0
Syndicator = { API = { GetByCharacterFullName = function(key)
  synReads = synReads + 1
  if key == "Testguy Stormcaller-PvE" then return { bags = { { itemID = 9002 }, { itemID = 9005 } }, mail = {} } end
end } }
Ch.InvalidateCaches()
check(Ch.Owner(9002) == "Testguy Stormcaller", "syndicator: alt's bag recipe owned")
local afterFirst = synReads
for _ = 1, 3 do M.fire("BAG_UPDATE_DELAYED"); M.runTimers(); Ch.Owner(9002) end
check(synReads == afterFirst, "syndicator: bag updates don't rebuild it")
M.fire("MAIL_SEND_SUCCESS"); M.runTimers(); Ch.Owner(9002)
check(synReads > afterFirst, "syndicator: read again after mail")
Syndicator = nil; Ch.InvalidateCaches()

-- the pool is kept, but follows /vr alts
check(Ch.Pool() == Ch.Pool(), "pool: built once")
SlashCmdList.VENDORRECIPES("alts"); local off = #Ch.Pool()
SlashCmdList.VENDORRECIPES("alts")
check(off == 1 and #Ch.Pool() > 1, "pool: follows /vr alts")

---------------------------------------------------------------------------------------------------
-- Limited supply (ns.limited): never dropped for being sold out
---------------------------------------------------------------------------------------------------
local function sells(npcID, itemID)
  for _, id in ipairs(ns.vendors[npcID] or {}) do if id == itemID then return true end end
  return false
end
check(sells(900300, 9501), "limited: a limited recipe dropped by an earlier version is back")
check(ns.Learn.IsLimited(900300, 9501) and not ns.Learn.IsLimited(900300, 9502), "limited: IsLimited per vendor and recipe")
M.npc = { id = 900300, name = "Limited Vendor", faction = "Alliance" }
M.merchant = { 9005 } -- both patterns missing (thread only)
for visit = 1, 3 do
  M.clock = M.clock + 31 * 60
  M.fire("MERCHANT_SHOW"); M.runTimers(); M.fire("MERCHANT_CLOSED"); M.runTimers()
end
check(sells(900300, 9501), "limited: still listed after 3 sold-out visits")
check(not sells(900300, 9502), "limited: the plain recipe missing 3 times is dropped")
check(VendorRecipesDB.learned.vendors[900300].absent[9501] == nil, "limited: its old absence count is forgotten")
check(ns.Learn.IsLimited(12959, 15758), "limited (real data): Nergal's Devilsaur Gauntlets")

---------------------------------------------------------------------------------------------------
-- Specializations (ns.specialty, ns.SPECS)
---------------------------------------------------------------------------------------------------
local SC = ns.specConflicts
check(not SC(10660, nil) and not SC(10660, {}), "spec: no specialization chosen: nothing ruled out")
check(SC(10660, { [10656] = true }) and not SC(10656, { [10656] = true }), "spec: Dragonscale rules out Tribal, not Dragonscale")
check(not SC(17039, { [9787] = true }), "spec: a Weaponsmith can still become a Swordsmith")
check(SC(17039, { [9788] = true }), "spec: an Armorsmith can't learn Swordsmith recipes")
check(SC(17039, { [9787] = true, [17041] = true }), "spec: an Axesmith can't learn Swordsmith recipes")
check(not SC(9787, { [9787] = true, [17040] = true }), "spec: a Hammersmith still learns Weaponsmith recipes")
check(not SC(20219, { [10660] = true }), "spec: other professions' specializations don't matter")
check(ns.specialty[15758] == 10660, "spec (real data): Devilsaur Gauntlets need Tribal Leatherworking")

local function rideTo(x, y)
  VendorRecipesPopup:Hide()
  M.pos = { x = 0.5, y = 0.5, map = 1429 }; M.tick(2)
  VendorRecipesPopup:Hide()
  SlashCmdList.VENDORRECIPES("scan")
  M.pos = { x = x, y = y, map = 1429 }; M.tick(2)
  return M.popupTexts()
end

-- no specialization yet: both shown, each with its tag; the limited one tagged
Ch.UpdateSpecs()
texts = rideTo(45.0, 45.0)
check(M.has(texts, "Tribal Gloves.*%[Tribal%]") and M.has(texts, "Dragonscale Vest.*%[Dragonscale%]"),
  "popup: no specialization chosen: both shown with their tag (" .. table.concat(texts, " / ") .. ")")
check(M.has(texts, "Rare Cap.*%[Limited%]") and not M.has(texts, "Tribal Gloves.*%[Limited%]"), "popup: [Limited] tag on the limited recipe only")

-- the map pin's tooltip shows the same tags
local pinFrame = M.lastWorldPin
check(pinFrame and pinFrame.npcID == 900301, "pin: the Spec Vendor's world map pin")
M.tipLines = {}
if pinFrame then pinFrame._scripts.OnEnter(pinFrame) end
local ptip = table.concat(M.tipLines, "\n")
check(ptip:find("Rare Cap |cffff9933%[Limited%]") and ptip:find("Tribal Gloves |cff66ccff%[Tribal%]"),
  "pin tooltip: specialization and [Limited] tags (" .. ptip:gsub("\n", " / ") .. ")")

-- chose Dragonscale: Tribal left out
M.spells[10656] = true
M.fire("LEARNED_SPELL_IN_TAB"); M.runTimers()
check(Ch.Me().specs[10656], "spec: learning Dragonscale Leatherworking is noticed")
texts = rideTo(45.0, 45.0)
check(M.has(texts, "Dragonscale Vest") and not M.has(texts, "Tribal Gloves"), "popup: Dragonscale chosen: Tribal recipe left out")

-- the setting shows it again, tagged in red
VendorRecipesDB.otherSpecs = true; ns.poolChanged(); M.runTimers()
texts = rideTo(45.0, 45.0)
check(M.has(texts, "Tribal Gloves.*|cffff4040%[Tribal%]"), "popup: 'other specializations' on: Tribal shown, tag in red")
check(M.has(texts, "Dragonscale Vest.*|cff66ccff%[Dragonscale%]"), "popup: own specialization's tag not red")
VendorRecipesDB.otherSpecs = false; ns.poolChanged(); M.runTimers()

-- Shift tooltip of the vendor shows the tags too
M.hover, M.shift, M.tipLines = { id = 900301 }, true, {}
GameTooltip._scripts.OnTooltipSetUnit(GameTooltip)
local stip = table.concat(M.tipLines, "\n")
check(stip:find("Tribal Gloves |cffff4040%[Tribal%]") and stip:find("Rare Cap |cffff9933%[Limited%]"),
  "tooltip: specialization and [Limited] tags (" .. stip:gsub("\n", " / ") .. ")")

-- alts: a Tribal alt needs the Tribal recipe, not the Dragonscale one; one without a choice needs both
VendorRecipesDB.characters["Testguy Tribe@PvE"] = { name = "Testguy Tribe", group = "PvE", faction = "Alliance",
  professions = { Leatherworking = 300 }, specs = { [10660] = true }, known = {}, bags = {}, bank = {} }
VendorRecipesDB.characters["Testguy Fresh@PvE"] = { name = "Testguy Fresh", group = "PvE", faction = "Alliance",
  professions = { Leatherworking = 50 }, known = {}, bags = {}, bank = {} }
SlashCmdList.VENDORRECIPES("alts"); SlashCmdList.VENDORRECIPES("alts") -- rebuild the pool
local function needs(itemID, short)
  for _, n in ipairs(Ch.AltsNeeding(itemID)) do if n == short then return true end end
  return false
end
check(needs(9503, "Tribe") and not needs(9504, "Tribe"), "alts: the Tribal alt needs Tribal, not Dragonscale")
check(needs(9503, "Fresh") and needs(9504, "Fresh"), "alts: an alt that hasn't chosen needs both")
M.printed = {}
SlashCmdList.VENDORRECIPES("chars")
check(M.has(M.printed, "Tribe: .*specialized: Tribal"), "/vr chars shows specializations")

---------------------------------------------------------------------------------------------------
-- Mislabelled recipes (ns.profession): Forever files the plate Plans: Goregasher Grips under
-- Leatherworking; they teach Blacksmithing, so a Leatherworker must not be alerted
---------------------------------------------------------------------------------------------------
M.items[9601] = { name = "Plans: Mislabelled Grips", sub = 1 }  -- category says Leatherworking
M.items[9602] = { name = "Pattern: Honest Vest", sub = 1 }
M.items[9601].loaded, M.items[9602].loaded = true, true
ns.vendors[900400] = { 9601, 9602 }
ns.locations[900400] = { name = "Mislabel Vendor", faction = "A", 1429, 60.0, 60.0 }
ns.onVendorChanged(900400); M.runTimers() -- index its spawn, as Learn.lua does for a new vendor
ns.profession[9601] = 4                                           -- really Blacksmithing
check(C.RecipeProfession(9601) == "Blacksmithing" and C.RecipeProfession(9602) == "Leatherworking",
  "profession: the correction wins over the item category")
check(C.RecipeSubclass(9005) == nil, "profession: not a recipe: no subclass")
check(not needs(9601, "Tribe") and needs(9602, "Tribe"), "alts: a Leatherworker alt doesn't need the mislabelled plans")
VendorRecipesDB.characters["Testguy Smith@PvE"] = { name = "Testguy Smith", group = "PvE", faction = "Alliance",
  professions = { Blacksmithing = 300 }, known = {}, bags = {}, bank = {} }
SlashCmdList.VENDORRECIPES("alts"); SlashCmdList.VENDORRECIPES("alts") -- rebuild the pool
check(needs(9601, "Smith") and not needs(9602, "Smith"), "alts: a Blacksmith alt needs them")
VendorRecipesDB.characters["Testguy Smith@PvE"] = nil
SlashCmdList.VENDORRECIPES("alts"); SlashCmdList.VENDORRECIPES("alts")
M.printed = {}
rideTo(60.0, 60.0)
local alertLine
for _, p in ipairs(M.printed) do if p:find("Mislabel Vendor", 1, true) then alertLine = p end end
check(alertLine and alertLine:find("Honest Vest", 1, true) and not alertLine:find("Mislabelled Grips", 1, true),
  "alert: a Leatherworker isn't alerted for the mislabelled plans (" .. tostring(alertLine) .. ")")
M.hover, M.shift, M.tipLines = { id = 900400 }, true, {}
GameTooltip._scripts.OnTooltipSetUnit(GameTooltip)
stip = table.concat(M.tipLines, "\n")
local vest, grips = stip:find("Honest Vest", 1, true), stip:find("Mislabelled Grips", 1, true)
check(vest and grips and vest < grips, "tooltip: still listed, grouped with Blacksmithing (after Leatherworking)")
check(ns.profession[275598] == 4 and ns.profession[275586] == 1,
  "profession (real data): Goregasher Grips are Blacksmithing, Bileblister Claws Leatherworking")

-- Skill range: recipes far above the character's skill are left out of alerts (option, off by default)
M.items[9801] = { name = "Pattern: Range Low", sub = 1 }    -- needs 100
M.items[9802] = { name = "Pattern: Range Edge", sub = 1 }   -- needs 135: 120 + 15
M.items[9803] = { name = "Pattern: Range Over", sub = 1 }   -- needs 136
M.items[9804] = { name = "Pattern: Range Unknown", sub = 1 } -- no skill data: always shown
M.items[9805] = { name = "Pattern: Range Far", sub = 1 }    -- needs 250
for id = 9801, 9805 do M.items[id].loaded = true end
ns.skill = ns.skill or {}
ns.skill[9801], ns.skill[9802], ns.skill[9803], ns.skill[9805] = 100, 135, 136, 250
ns.vendors[900600] = { 9801, 9802, 9803, 9804, 9805 }
ns.locations[900600] = { name = "Range Vendor", faction = "A", 1429, 80.0, 80.0 }
ns.onVendorChanged(900600); M.runTimers()
check(ns.skill[2406] ~= nil, "skill range (real data): recipes' required skill is in the generated data")
local oldRank = M.skills[2].rank
M.skills[2].rank = 120; M.fire("SKILL_LINES_CHANGED"); M.runTimers() -- Leatherworking 120
VendorRecipesDB.alts = false; ns.poolChanged()
local function shown() local t = rideTo(80.0, 80.0); local s = {}
  for _, n in ipairs({ "Low", "Edge", "Over", "Unknown", "Far" }) do s[n] = M.has(t, "Range " .. n) end; return s end
local s = shown()
check(s.Low and s.Edge and s.Over and s.Unknown and s.Far, "skill range: off by default, every recipe alerted")
VendorRecipesDB.skillRange = true; ns.poolChanged()
s = shown()
check(s.Low and s.Edge and not s.Over and s.Unknown and not s.Far,
  "skill range: Leatherworking 120 and +15 alerts up to 135, and recipes without skill data")
VendorRecipesDB.skillAhead = 0; ns.poolChanged()
s = shown()
check(s.Low and not s.Edge and s.Unknown, "skill range: +0 alerts only what you can learn now")
M.skills[2].rank = 140; M.fire("SKILL_LINES_CHANGED"); M.runTimers()
s = shown()
check(s.Edge and s.Over and not s.Far, "skill range: a skill-up to 140 brings recipes up to 140 in")
VendorRecipesDB.alts = true; ns.poolChanged()
VendorRecipesDB.skillAhead = 15
local function altsFor(itemID, inRange) return table.concat(Ch.AltsNeeding(itemID, inRange), ",") end
check(altsFor(9805, true):find("Tribe") and not altsFor(9805, true):find("Fresh"),
  "skill range: each alt goes by its own skill (Tribe 300 gets the 250 recipe, Fresh 50 doesn't): " .. altsFor(9805, true))
check(altsFor(9805):find("Fresh"), "skill range: the merchant window's alt list still names every alt")
M.printed = {}
shown()
local rangeLine
for _, p in ipairs(M.printed) do if p:find("Range Vendor", 1, true) then rangeLine = p end end
check(rangeLine and rangeLine:find("Range Far", 1, true) ~= nil,
  "skill range: an alt in range still brings the recipe to the alert (" .. tostring(rangeLine) .. ")")
VendorRecipesDB.skillRange, VendorRecipesDB.skillAhead = false, 15
M.skills[2].rank = oldRank; M.fire("SKILL_LINES_CHANGED"); M.runTimers(); ns.poolChanged()

-- Clicking a vendor line sets Blizzard's map pin; it never drives the world map (that left the map's own
-- markers blocked in combat, blamed on Vendor Recipes)
local mapCalls, waypoint, tracked = 0, nil, nil
WorldMapFrame = { IsShown = function() return false end, SetMapID = function() mapCalls = mapCalls + 1 end }
ToggleWorldMap = function() mapCalls = mapCalls + 1 end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { uiMapID = m, x = x, y = y } end }
C_Map.CanSetUserWaypointOnMap = function() return true end
C_Map.SetUserWaypoint = function(p) waypoint = p end
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) tracked = on end }
local vendorLine
for _, l in ipairs(VendorRecipesPopup.lines or {}) do if l.spawn and l._shown then vendorLine = l; break end end
check(vendorLine ~= nil, "map pin: the popup has a vendor line")
if vendorLine then
  M.printed = {}
  vendorLine:Click()
  check(mapCalls == 0, "map pin: the world map isn't opened or moved by the click")
  check(waypoint and waypoint.uiMapID == vendorLine.spawn[1] and waypoint.x == vendorLine.spawn[2] and tracked == true,
    "map pin: Blizzard's pin set on the vendor, with its arrow")
  check(M.has(M.printed, "map pin set on .*%(%d+%.%d, %d+%.%d%)"), "map pin: says where (" .. tostring(M.printed[1]) .. ")")
  C_Map.CanSetUserWaypointOnMap = function() return false end
  waypoint, M.printed = nil, {}
  vendorLine:Click()
  check(waypoint == nil and M.has(M.printed, "can't hold a pin there"), "map pin: a map without pins gets the place in chat")
end

-- Event vendors' calendar: secret values and another addon's month change don't error, and aren't read
local reads, shownMonth, secretEvents = 0, 11, false
C_Calendar = {
  GetMonthInfo = function() return { month = shownMonth, year = 2026 } end,
  GetNumDayEvents = function() return 1 end,
  GetDayEvent = function()
    reads = reads + 1
    if secretEvents then return { title = M.S("Feast of Winter Veil"), calendarType = M.S("HOLIDAY") } end
    return { title = "Feast of Winter Veil", calendarType = "HOLIDAY" }
  end,
}
local ok, err = pcall(M.fire, "CALENDAR_UPDATE_EVENT_LIST")
check(ok and reads == 1, "calendar: read while it shows this month (" .. tostring(err) .. ")")
secretEvents = true
-- the mock's secrets can't error on == against text (Lua 5.1 calls __eq only between two tables), so watch
-- that the code asks issecretvalue about the event's values before using them
local realIsSecret, askedType = issecretvalue, false
issecretvalue = function(v) if realIsSecret(v) then askedType = true end return realIsSecret(v) end
ok, err = pcall(M.fire, "CALENDAR_UPDATE_EVENT_LIST")
issecretvalue = realIsSecret
check(ok and askedType, "calendar: secret event values are checked before use, no error (" .. tostring(err) .. ")")
secretEvents, shownMonth, reads = false, 1, 0
ok, err = pcall(M.fire, "CALENDAR_UPDATE_EVENT_LIST")
check(ok and reads == 0, "calendar: not read while another addon shows another month")
C_Calendar = nil

-- Merchant window tint: green when known, yellow when an alt still needs it, nothing otherwise; in
-- Blizzard's window and in DaylightUI's
local function rgb(c) return c and ("%g,%g,%g"):format(c[1], c[2], c[3]) or "none" end
local GREEN, YELLOW = "0.2,1,0.2", "1,0.82,0"
M.items[9901] = { name = "Pattern: Tint Known", sub = 1, loaded = true }
M.items[9902] = { name = "Pattern: Tint Alt", sub = 1, loaded = true }
M.items[9903] = { name = "Pattern: Tint New", sub = 1, loaded = true }
M.items[9904] = { name = "Tint Thread", loaded = true }
M.items[9905] = { name = "Pattern: Tint Late", sub = 1, loaded = false }
M.known[9901], M.known[9902], M.known[9905] = true, true, true
local realAltsNeeding = Ch.AltsNeeding
Ch.AltsNeeding = function(itemID) return itemID == 9902 and { "Alty" } or {} end

M.merchant = { 9901, 9902, 9903, 9904 }
MerchantFrame_UpdateMerchantInfo()
check(rgb(M.tint.button1) == GREEN and rgb(M.tint.button2) == YELLOW, "merchant tint: known green, alt's yellow")
check(not M.tint.button3 and not M.tint.button4, "merchant tint: an unknown recipe and a thread stay as they are")
M.merchant = {}

local D = M.daylight
local known, alt, new, thread = D.tile(9901), D.tile(9902), D.tile(9903), D.tile(9904)
for _, t in ipairs(D.tiles) do D.fill(t) end
check(rgb(known.icon.color) == GREEN and rgb(known.name.color) == GREEN, "DaylightUI: a known recipe's icon and name are green")
check(rgb(alt.icon.color) == YELLOW and rgb(alt.name.color) == YELLOW, "DaylightUI: yellow when an alt needs it")
check(not new.icon.color and not thread.icon.color, "DaylightUI: an unknown recipe and a thread stay as they are")
known.id = 9904; D.fill(known)
check(not known.icon.color, "DaylightUI: a tile reused for another item isn't green")
local sold, sample, other, blank = D.tile(9901, "buyback"), D.tile(9901), D.tile(9901), D.tile(nil)
D.fill(sold); D.fill(sample, true); D.fill(other, false, "bagslot"); D.fill(blank)
check(not sold.icon.color and not sample.icon.color and not other.icon.color and not blank.icon.color,
  "DaylightUI: buy back, samples, other frames and items without an ID are left alone")
local late = D.tile(9905)
D.fill(late)
check(not late.icon.color, "DaylightUI: a recipe still loading waits")
M.loadAll()
check(rgb(late.icon.color) == GREEN, "DaylightUI: green once it has loaded")
Ch.AltsNeeding = realAltsNeeding
