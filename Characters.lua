-- Every character's professions, known recipes and recipe items (bags, bank), saved account-wide
-- so the characters of one ruleset (PvE, PvP, RP-PvE, RP-PvP; Hardcore apart) pool them:
--   * a recipe counts as owned when any of them carries it (bags, bank, or Syndicator's mailbox cache),
--   * a vendor recipe is alerted when any of them has the profession and hasn't learned it.
-- Only characters of the current faction are pooled (mail doesn't cross factions). A character's
-- known recipes are read from the recipe tooltips while it is logged in, so each one has to log in
-- once with this addon before it counts.
local _, ns = ...
local C = ns.Compat

local Ch = {}
ns.Characters = Ch

local db, me, myKey
local professionNames -- [localized profession] = true, every recipe subclass name

local function recipeProfessions()
  if professionNames then return professionNames end
  professionNames = {}
  for sub = 1, 20 do
    local name = C.GetItemSubClassInfo(C.ITEM_CLASS_RECIPE, sub)
    if name and name ~= "" then professionNames[name] = true end
  end
  return professionNames
end

local function shortName(name)
  -- "Testguy Beastweaver" -> "Beastweaver" when it shares this character's first name
  local first, rest = name:match("^(%S+)%s+(.+)$")
  local myFirst = me and me.name:match("^(%S+)")
  if first and rest and first == myFirst then return rest end
  return name
end
Ch.ShortName = shortName

---------------------------------------------------------------------------------------------------
-- This character
---------------------------------------------------------------------------------------------------

function Ch.Init(saved)
  db = saved
  db.characters = db.characters or {}
  local name, group = C.PlayerName(), C.Group()
  myKey = name .. "@" .. group
  me = db.characters[myKey] or {}
  db.characters[myKey] = me
  me.name, me.group = name, group
  me.faction = UnitFactionGroup("player")
  me.class = select(2, UnitClass("player"))
  me.syndicator = C.SyndicatorKey()
  me.professions = me.professions or {}
  me.known = me.known or {}
  me.bags = me.bags or {}
  me.bank = me.bank or {}
  me.updated = time()
end

function Ch.Me() return me end
function Ch.Group() return me and me.group end

---@return boolean changed A profession was learned or dropped
---@return boolean ranked A profession's skill changed (other skill lines, e.g. weapons, don't count)
function Ch.UpdateProfessions()
  if not me then return false, false end
  local lines, recipeProfs = C.SkillLines(), recipeProfessions()
  local profs = {}
  local changed, ranked = false, false
  for name, rank in pairs(lines) do
    if recipeProfs[name] then
      profs[name] = rank
      if me.professions[name] == nil then changed = true elseif me.professions[name] ~= rank then ranked = true end
    end
  end
  for name in pairs(me.professions) do
    if profs[name] == nil then changed = true end
  end
  -- a dropped profession forgets its recipes (relearning it starts over)
  for itemID, prof in pairs(me.known) do
    if type(prof) == "string" and not profs[prof] then me.known[itemID] = nil end
  end
  me.professions = profs
  return changed, ranked
end

function Ch.HasProfession(prof) return me ~= nil and prof ~= nil and me.professions[prof] ~= nil end

local function knowsSpell(spellID)
  if IsPlayerSpell then return C.Safe(IsPlayerSpell, spellID) == true end
  return IsSpellKnown ~= nil and C.Safe(IsSpellKnown, spellID) == true
end

---Read which profession specializations this character has chosen (Tribal Leatherworking, ...).
---@return boolean changed
function Ch.UpdateSpecs()
  if not me then return false end
  local specs, changed = {}, me.specs == nil
  for spellID in pairs(ns.SPECS) do
    if knowsSpell(spellID) then
      specs[spellID] = true
      if not (me.specs and me.specs[spellID]) then changed = true end
    elseif me.specs and me.specs[spellID] then
      changed = true
    end
  end
  me.specs = specs
  return changed
end

---@param record table? A character (default: this one)
---@return boolean inRange The recipe's skill is at most the "skill range" setting above the character's
---  skill in its profession; or that setting is off, or the skill it needs isn't known
function Ch.InSkillRange(itemID, record)
  record = record or me
  if not record or not (db and db.skillRange) then return true end
  local needs = ns.skill and ns.skill[itemID]
  local rank = record.professions[C.RecipeProfession(itemID)]
  if not needs or not rank then return true end
  return needs <= rank + (db.skillAhead or 15)
end

---@param record table? A character (default: this one)
---@return boolean fits The recipe needs no specialization, or one this character has or can still
---  choose; or the "other specializations" setting shows them all
function Ch.SpecFits(itemID, record)
  record = record or me
  if not record or (db and db.otherSpecs) then return true end
  local spec = ns.specialty and ns.specialty[itemID]
  return not spec or not ns.specConflicts(spec, record.specs)
end

function Ch.MarkKnown(itemID)
  if me then me.known[itemID] = C.RecipeProfession(itemID) or true end
end

---@return integer[]? gone Recipe items no longer in the bags (used up when learned, or sold, mailed, banked)
function Ch.SnapshotBags()
  if not me then return nil end
  local before, gone = me.bags, nil
  me.bags = C.RecipesIn(C.BagIDs())
  for itemID in pairs(before) do
    if not me.bags[itemID] then
      gone = gone or {}
      gone[#gone + 1] = itemID
    end
  end
  return gone
end

function Ch.SnapshotBank()
  if me then me.bank = C.RecipesIn(C.BankIDs()) end
end

---------------------------------------------------------------------------------------------------
-- The pool: this character and its alts on the same ruleset and faction
---------------------------------------------------------------------------------------------------

local function inPool(record)
  if record == me then return true end
  return db.alts ~= false and record.group == me.group and record.faction == me.faction
end

-- The pool only changes with the alts setting or /vr forget, but is asked for with every recipe
-- looked up: built once and kept.
local pool, poolAlts

local function byName(a, b)
  if a == me then return true elseif b == me then return false end
  return a.name < b.name
end

---@return table records { record, ... }, this character first (shared: don't change it)
function Ch.Pool()
  if not me then return {} end
  if pool and poolAlts == db.alts then return pool end
  local list = { me }
  for _, record in pairs(db.characters) do
    if record ~= me and inPool(record) then list[#list + 1] = record end
  end
  table.sort(list, byName)
  pool, poolAlts = list, db.alts
  return list
end

---@param inRange boolean? Only characters within the "skill range" setting of it (alerts)
---@return string[] names Other pooled characters with the recipe's profession who haven't learned it
---  (and haven't chosen a specialization that rules it out)
function Ch.AltsNeeding(itemID, inRange)
  local names = {}
  if not me or db.alts == false then return names end
  local prof = C.RecipeProfession(itemID)
  if not prof then return names end
  for _, record in ipairs(Ch.Pool()) do
    if record ~= me and record.professions[prof] and not record.known[itemID] and Ch.SpecFits(itemID, record)
      and (not inRange or Ch.InSkillRange(itemID, record)) then
      names[#names + 1] = shortName(record.name)
    end
  end
  return names
end

-- Syndicator (bundled with Baganator) caches every character's bags, bank and mailbox. Only the
-- recipes are kept, until the mail changes (Ch.InvalidateCaches) or 5 minutes pass: the other
-- characters' bags can't change while this one is logged in, and this one's are read directly.
local SYNDICATOR_KEEP = 300
local synCache, synTime = {}, {}
local function syndicatorItems(key)
  if not key or not (Syndicator and Syndicator.API and Syndicator.API.GetByCharacterFullName) then return nil end
  if synCache[key] and GetTime() - synTime[key] < SYNDICATOR_KEEP then return synCache[key] end
  local ok, data = pcall(Syndicator.API.GetByCharacterFullName, key)
  if ok and data == nil and key:match("%-RPPvP$") then -- saved by an older Syndicator, which named RP-PvP "PvP"
    ok, data = pcall(Syndicator.API.GetByCharacterFullName, (key:gsub("%-RPPvP$", "-PvP")))
  end
  local items = {}
  local function walk(t, depth)
    if type(t) ~= "table" or depth > 4 then return end
    if type(t.itemID) == "number" then
      if C.IsRecipe(t.itemID) then items[t.itemID] = true end
      return
    end
    for _, v in pairs(t) do walk(v, depth + 1) end
  end
  if ok and type(data) == "table" then
    walk(data.bags, 0)
    walk(data.bank, 0)
    walk(data.bankTabs, 0) -- Forever's character bank tabs: Syndicator keeps the bank here, not in bank
    walk(data.mail, 0)
  end
  synCache[key], synTime[key] = items, GetTime()
  return items
end

function Ch.InvalidateCaches() wipe(synCache) end

---@return string? owner Name of the pooled character holding the recipe item, nil when nobody has it
function Ch.Owner(itemID)
  if not me then return nil end
  if (C.Safe(C.GetItemCount, itemID, true) or 0) > 0 or me.bags[itemID] or me.bank[itemID] then return me.name end
  for _, record in ipairs(Ch.Pool()) do
    if record.bags[itemID] or record.bank[itemID] then return record.name end
    local syn = syndicatorItems(record.syndicator)
    if syn and syn[itemID] then return record.name end
  end
  return nil
end

function Ch.Forget(name)
  name = name and name:lower()
  for key, record in pairs(db.characters) do
    if record ~= me and (record.name:lower() == name or shortName(record.name):lower() == name) then
      db.characters[key] = nil
      pool = nil
      return record.name
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Known recipes: the tooltip of every recipe of this character's professions, a few per frame
---------------------------------------------------------------------------------------------------

local queue, queued, ticker = {}, {}, nil
local waiting = {} -- items whose data is loading

local function enqueue(itemID)
  if queued[itemID] or waiting[itemID] then return end
  queued[itemID] = true
  queue[#queue + 1] = itemID
end

local function step()
  for _ = 1, 15 do
    local itemID = table.remove(queue)
    if not itemID then
      if ticker then ticker:Cancel(); ticker = nil end
      if Ch.onSweepDone then Ch.onSweepDone() end
      return
    end
    queued[itemID] = nil
    if not me.known[itemID] then
      local status = ns.getRecipeStatus(itemID) -- marks known recipes
      if status == ns.STATUS_LOADING then
        waiting[itemID] = true
        Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
          waiting[itemID] = nil
          enqueue(itemID)
          Ch.Run()
        end)
      end
    end
  end
end

function Ch.Run()
  if not ticker and #queue > 0 then ticker = C_Timer.NewTicker(0.05, step) end
end

---Read these recipes' tooltips again (a recipe item left the bags: perhaps it was just learned).
function Ch.Recheck(itemIDs)
  if not me then return end
  for _, itemID in ipairs(itemIDs) do
    ns.forgetRecipeStatus(itemID)
    if not me.known[itemID] then enqueue(itemID) end
  end
  Ch.Run()
end

---Re-check every recipe of this character's professions it isn't known to have learned.
function Ch.Sweep()
  if not me then return end
  local seen = {}
  for _, list in pairs(ns.vendors) do
    for _, itemID in ipairs(list) do
      if not seen[itemID] then
        seen[itemID] = true
        if not me.known[itemID] and Ch.HasProfession(C.RecipeProfession(itemID)) then enqueue(itemID) end
      end
    end
  end
  Ch.Run()
end
