# Vendor Recipes

## 1.7.1

- Fix: Small position corrections for seven vendors (QuestieDB 1.1.20).

## 1.7.0

- **DaylightUI support**: in DaylightUI's vendor window, the icon and name of recipes you already know now turn green, or yellow when one of your alts still needs them, as in Blizzard's merchant window.

## 1.6.1

- Fix: Pexmit's position in Mount Hyjal, and tiny position corrections for three other vendors (QuestieDB 1.1.19).

## 1.6.0

- New option: **Hide recipes far above my skill**, with a **Skill range** slider (Options → AddOns → Vendor Recipes, off by default). Only recipes needing at most that many points above your skill are alerted: with Tailoring 75 and a range of 15, recipes up to 90 show, and the Tailoring 250 ones wait. Each alt goes by its own skill, and recipes come into range as you skill up. The popup, chat alerts, map pins and vendor marks follow it; holding Shift over a vendor and the merchant window still show every recipe.
- Data: each recipe's required skill, from Forever's game tables.

## 1.5.0

- Clicking a vendor in an alert now sets Blizzard's map pin on it, with its arrow on screen, instead of opening the world map there. Opening the map from an addon left the map's own markers blocked in combat (an error blamed on Vendor Recipes).
- Fix: an error from the event vendor check when the game hides calendar details or another addon changes the calendar's month.

## 1.4.5

- Fix: Pexmit's position, and small position corrections for four other vendors (QuestieDB 1.1.16).

## 1.4.4

- Fix: Seersa Copperpinch's position in Thunder Bluff, and Molkar now shows for both factions (QuestieDB 1.1.15).

## 1.4.3

- Fix: recipe names and a vendor position updated to match Forever.

## 1.4.2

- Fix: recipes that Forever files under the wrong profession are now alerted to the right one.
- Fix: a few vendor map positions corrected.

## 1.4.1

- Map pin tooltips now show the **[Limited]** and specialization tags too, like the popup and the Shift tooltip.

## 1.4.0

First public release, for WoW Forever.

- Limited-supply recipes (a vendor stocks one at a time) are tagged **[Limited]** and are never dropped for being sold out. Recipes dropped that way by earlier versions come back.
- Specializations: recipes that need one show it, e.g. **[Tribal]** for Pattern: Devilsaur Gauntlets. Once a character has chosen a specialization, recipes for the others aren't alerted (new setting: *Show recipes for other specializations*, off by default). `/vr chars` shows each character's specialization.
- Data: vendor listings from later expansions that Classic vendors never had are removed (e.g. Nergal doesn't sell Pattern: Devilsaur Leggings), and recipes Forever hasn't released yet (Ahn'Qiraj vendors) are left out until it does.
- New icon for the minimap button and the AddOns list.
