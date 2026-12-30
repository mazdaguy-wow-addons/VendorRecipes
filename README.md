# Vendor Recipes

Never ride past a recipe you need again. For **WoW Forever**.

When you come near a vendor selling a recipe for one of your professions that you haven't learned (and don't already carry), Vendor Recipes pops up a small alert and pins the vendor on your map and minimap.

- **Alerts as you travel**: a popup listing the recipes for sale nearby, with the vendor's location and distance. Several vendors in range? Page through them.
- **Map and minimap pins**, and TomTom waypoints if you use TomTom.
- **Hold Shift over a vendor** to see every recipe it sells, and which you already know.
- **Your alts count too**: recipes your other characters on the same ruleset and faction could learn are included, and recipes any of them already carries (bags, bank, or mailbox with Syndicator) are skipped.
- **Specializations**: recipes that need one are tagged, e.g. **[Tribal]** on Pattern: Devilsaur Gauntlets. Once a character has chosen a specialization, recipes for the others are left out (a setting shows them anyway). Characters that haven't chosen yet see them all.
- **Skill range** (optional): leave out recipes far above your skill, e.g. with Tailoring 75 only alert for recipes needing up to 90 (the range is yours to set). Each alt goes by its own skill, and recipes come into range as you skill up.
- **Limited supply**: recipes a vendor only stocks one at a time are tagged **[Limited]**. When one is sold out, it's still listed: come back later.
- **Merchant window tinting**: recipes you already know turn green, and yellow when one of your alts still needs them. Works in DaylightUI's vendor window too.
- **Learns as you play**: vendors and recipes missing from its database are picked up from merchant windows. A listed recipe that is never on sale (except limited-supply ones) stops being alerted after a few visits.
- **Seasonal vendors** (Winter Veil, Lunar Festival) are skipped outside their event.
- **Target button and raid marks**: a button on the popup targets the vendor, and marks the vendors around you with raid icons. A key binding (*Options → Key Bindings → AddOns → Vendor Recipes*) marks the vendor under your mouse.

## Install

- **CurseForge app**: search for *Vendor Recipes* with WoW Forever selected.
- **By hand**: download the zip from [Releases](https://github.com/mazdaguy-wow-addons/VendorRecipes/releases) and extract it into
  `World of Warcraft\_forever_\Interface\AddOns`, so that you get `AddOns\VendorRecipes\VendorRecipes.toc`.

The green **Code → Download ZIP** button on GitHub gives the development files, not a ready-to-play add-on. Use a release.

Each of your characters counts for the others once it has logged in with Vendor Recipes.

## Settings and commands

Settings: *Options → AddOns → Vendor Recipes*, `/vr config`, or right-click the minimap button (left-click lists the vendors in range).

| Command | What it does |
|---|---|
| `/vr` | Show the current settings and the list of commands |
| `/vr scan` | Check nearby vendors again |
| `/vr zone` | Pin every vendor in this zone that sells a recipe you need |
| `/vr clear` | Remove the pins and close the popup |
| `/vr move` | Show a sample alert you can drag where you want it |
| `/vr chars` | List the characters sharing recipes, with their professions and specializations |
| `/vr alts` | Turn sharing with your other characters on or off |
| `/vr forget <name>` | Forget a character you deleted |
| `/vr learned` | How many vendors and recipes were learned in game |

## Bugs and ideas

Open an [issue](https://github.com/mazdaguy-wow-addons/VendorRecipes/issues). Include the vendor's name and zone for a vendor or recipe that's wrong or missing.

## Credits

- Vendor and recipe data: [QuestieDB / Questie](https://github.com/Questie/Questie) (the Questie team allows reuse under the GPLv3).
- Additional vendors and limited-supply stock: **Ackis Recipe List**, by Ackis and its maintainers (all rights reserved by its authors; used for its facts about which vendor sells which recipe, with thanks).
- Limited-supply checks: [classicdb.ch](https://classicdb.ch) and [wow-professions.com](https://www.wow-professions.com).
- Specialization and skill requirements, which recipes are in the game, and the right profession of recipes Forever files under the wrong one: WoW Forever's own game tables, via [wago.tools](https://wago.tools).
- Libraries: LibStub, CallbackHandler-1.0, HereBeDragons-2.0, LibDataBroker-1.1 and LibDBIcon-1.0, each under its own license.
- Optional: [Syndicator](https://www.curseforge.com/wow/addons/syndicator) (your alts' bags, bank and mail), TomTom (waypoints).

## License

GNU General Public License v3.0 or later. See [LICENSE](LICENSE).
