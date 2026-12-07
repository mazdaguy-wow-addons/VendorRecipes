-- World event vendors only appear while their event runs; their recipes are hidden from alerts otherwise.
-- Dates follow Questie (Database/Corrections/Holidays/QuestieEvent.lua), in server (realm) time.
local _, ns = ...

-- [vendor npcID] = event key. ARL's AddWorldEvent tags only cover recipes from later expansions,
-- so the Era event vendors are listed by hand.
local SEASONAL_VENDORS = {
  [13420] = "WINTER_VEIL", -- Penney Copperpinch      Recipe: Gingerbread Cookie, Recipe: Egg Nog
  [13429] = "WINTER_VEIL", -- Nardstrum Copperpinch
  [13432] = "WINTER_VEIL", -- Seersa Copperpinch
  [13433] = "WINTER_VEIL", -- Wulmort Jinglepocket
  [13435] = "WINTER_VEIL", -- Khole Jinglepocket
  [15909] = "LUNAR_FESTIVAL", -- Fariel Starsong (Moonglade): firework schematics
}

-- { startDay, startMonth, startHour, endDay, endMonth, endHour }; an end month before the start
-- month wraps into the next year.
local FIXED_DATES = {
  WINTER_VEIL = { 15, 12, 10, 2, 1, 10 }, -- 10:00 to 10:00: Questie 12.7.0 for Forever (Era, not Titan; 06:00 is Titan and TBC)
}

-- The Lunar Festival follows the lunar new year. [year] = dates as above.
local LUNAR_FESTIVAL = {
  [2026] = { 16, 2, 6, 9, 3, 6 },
  [2027] = { 5, 2, 6, 19, 2, 6 },
  [2028] = { 24, 1, 6, 14, 2, 6 },
}

-- Calendar holiday titles (enUS), only consulted for years missing from the tables above.
local CALENDAR_TITLES = {
  WINTER_VEIL = "Feast of Winter Veil",
  LUNAR_FESTIVAL = "Lunar Festival",
}

local function stamp(month, day, hour) return (month * 100 + day) * 100 + hour end

local function withinDates(now, d)
  local current = stamp(now.month, now.monthDay, now.hour)
  local first, last = stamp(d[2], d[1], d[3]), stamp(d[5], d[4], d[6])
  if first <= last then return current >= first and current < last end
  return current >= first or current < last -- wraps past New Year
end

local calendarHolidays -- [title] = true for today's calendar holidays, once the calendar has loaded

local function readCalendar()
  if not (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent) then return end
  local now = C_DateAndTime.GetCurrentCalendarTime()
  local holidays = {}
  for i = 1, C_Calendar.GetNumDayEvents(0, now.monthDay) do
    local event = C_Calendar.GetDayEvent(0, now.monthDay, i)
    if event and event.title and (event.calendarType == "HOLIDAY" or event.calendarType == nil) then
      holidays[event.title] = true
    end
  end
  calendarHolidays = holidays
end

local function isEventActive(key)
  local now = C_DateAndTime.GetCurrentCalendarTime()
  local dates = FIXED_DATES[key] or (key == "LUNAR_FESTIVAL" and LUNAR_FESTIVAL[now.year])
  if dates then return withinDates(now, dates) end
  -- Unknown year: trust the calendar; until it has loaded, don't hide anything.
  if calendarHolidays then return calendarHolidays[CALENDAR_TITLES[key]] == true end
  return true
end

local cache, cacheTime = {}, 0

---False for an event vendor whose event isn't running (when that filter is on).
function ns.isVendorInSeason(npcID)
  local key = SEASONAL_VENDORS[npcID]
  if not key or (VendorRecipesDB and VendorRecipesDB.seasonal == false) then return true end
  if GetTime() - cacheTime > 60 then
    wipe(cache)
    cacheTime = GetTime()
  end
  if cache[key] == nil then cache[key] = isEventActive(key) end
  return cache[key]
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    if C_Calendar and C_Calendar.OpenCalendar then C_Calendar.OpenCalendar() end
  else
    readCalendar()
    cacheTime = 0
  end
end)
