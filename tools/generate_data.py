"""Builds Data.lua (vendor NPC -> recipe items) for WoW Forever.

Sources, merged:
  * QuestieDB's baked Vanilla database: item `vendors` field.
  * QuestieDB NPC spawns (zone + coordinates) and friendlyToFaction, for the proximity alerts.
  * Ackis Recipe List profession modules, when installed: AddVendor / AddLimitedVendor /
    AddRepVendor on recipes tagged V.ORIG.

ARL's V.ORIG tags the recipe's origin, not the vendor's, so its data also names vendors and
items from later expansions. Everything is therefore filtered through Questie's Era tables:
the item must be an Era profession recipe and the NPC must exist in Era.

Forever has no Ackis Recipe List, so the Classic Era install's modules are read (optional third
argument) and filtered through Forever's own QuestieDB tables. Vendors missing from both are
learned in game (Learn.lua) when the merchant window opens.

Usage: python -I generate_data.py <Forever Interface/AddOns> <output Data.lua> [<AddOns dir with AckisRecipeList_*>]
"""
import base64, glob, os, re, struct, sys

ITEM_NAME, ITEM_CLASS, ITEM_SUBCLASS, ITEM_VENDORS = 1, 12, 13, 14
NPC_NAME, NPC_SPAWNS, NPC_FRIENDLY_TO = 1, 7, 13
MAX_SPAWNS = 10  # wandering vendors; a handful of points is enough to place them
# Engineers' summoned bots: Questie recorded them wherever a player happened to drop one, so their
# spawns are noise. Kept as vendors (their recipes still show on Shift-hover) but never placed.
SUMMONED = {242498, 254695}  # Reagent Bot, Repair Bot
CLASS_RECIPE = 9
# Season of Discovery recipes. QuestieDB's Forever tables carry them (with their SoD vendors, some
# of them Era NPCs) since 1.0.14, but Forever doesn't sell them: Zarena Cromwind, Kzixx and Zixil
# were seen without theirs, and the SoD-only vendors have no Forever spawns. Forever's own new
# recipes are numbered from 249000 up. A recipe from this range that is on sale after all is still
# learned in game (Learn.lua) when its merchant window opens.
SOD_ITEMS = range(209000, 240000)
SUBCLASS_BOOK = 0  # warlock grimoires and the like, not profession recipes
# Limited-supply recipes ARL doesn't mark: {(vendor npcID, recipe itemID): stock}. Checked 2026-12-07
# against classicdb.ch's vendor stock and wow-professions.com's Classic vendor pages, after they went
# missing on several visits in Forever (sold out, not gone).
LIMITED = {
    (777, 20576): 1,    # Amy Davenport: Pattern: Black Whelp Tunic
    (2381, 4355): 1,    # Micha Yance: Pattern: Icy Cloak
    (2679, 7290): 1,    # Wenna Silkbeard: Pattern: Red Whelp Gloves
    (2697, 7289): 1,    # Clyde Ranthal: Pattern: Black Whelp Cloak
    (2816, 13288): 1,   # Androd Fadran: Pattern: Raptor Hide Belt
    (7852, 15734): 1,   # Pratt McGrubben: Pattern: Living Shoulders
    (11189, 14468): 1,  # Qia: Pattern: Runecloth Bag
    (11189, 16221): 1,  # Qia: Formula: Enchant Chest - Major Health
    (11874, 15726): 1,  # Masat T'andr: Pattern: Green Dragonscale Breastplate
    (12246, 12239): 1,  # Super-Seller 680 (wanders): Recipe: Dragonbreath Chili
    (2682, 14639): 1,   # Fradd Swiftgear: Schematic: Minor Recombobulator
    (2683, 14639): 1,   # Namdo Bizzfizzle: Schematic: Minor Recombobulator
    (6731, 7361): 1,    # Harlown Darkweave: Pattern: Herbalist's Gloves
    (11185, 18652): 1,  # Xizzer Fizzbolt: Schematic: Gyrofreeze Ice Reflector
    (11185, 18656): 1,  # Xizzer Fizzbolt: Schematic: Powerful Seaforium Charge
    (12957, 15751): 1,  # Blimo Gadgetspring: Pattern: Blue Dragonscale Breastplate
}
# Vendor listings from later expansions (Cataclysm 4.0.3a and retail) that ARL/Questie carry but no
# Classic vendor ever had; missing on every visit in Forever too. {(vendor npcID, recipe itemID)}
NOT_SOLD = {
    (2664, 13948),   # Kelsey Yance: Recipe: Mightfish Steak (Classic: Vivianna, Sheendra Tallgrass)
    (4894, 21099),   # Craig Nollward: Recipe: Smoked Sagefish
    (4894, 21219),   # Craig Nollward: Recipe: Sagefish Delight
    (11188, 20013),  # Evie Whirlbrew: Recipe: Living Action Potion (Classic: Rin'wosho the Trader)
    (12959, 15772),  # Nergal: Pattern: Devilsaur Leggings (a drop in Classic; Nergal sells only the Gauntlets)
    (15174, 13496),  # Calandrath: Recipe: Greater Nature Protection Potion (a drop in Classic)
}


def cbor(b, i=0):
    ib = b[i]; mt = ib >> 5; ai = ib & 31; i += 1
    if mt == 7:
        if ai == 25: return struct.unpack('>e', b[i:i + 2])[0], i + 2  # half precision, e.g. 10.0 or 49.5
        if ai == 26: return struct.unpack('>f', b[i:i + 4])[0], i + 4
        if ai == 27: return struct.unpack('>d', b[i:i + 8])[0], i + 8
        return {20: False, 21: True, 22: None}.get(ai), i
    if ai < 24: v = ai
    elif ai == 24: v = b[i]; i += 1
    elif ai == 25: v = struct.unpack('>H', b[i:i + 2])[0]; i += 2
    elif ai == 26: v = struct.unpack('>I', b[i:i + 4])[0]; i += 4
    else: v = struct.unpack('>Q', b[i:i + 8])[0]; i += 8
    if mt == 0: return v, i
    if mt == 1: return -1 - v, i
    if mt in (2, 3): return b[i:i + v].decode('utf8', 'replace'), i + v
    if mt == 4:
        out = []
        for _ in range(v):
            x, i = cbor(b, i); out.append(x)
        return out, i
    if mt == 5:
        out = {}
        for _ in range(v):
            k, i = cbor(b, i); x, i = cbor(b, i); out[k] = x
        return out, i
    raise ValueError('unsupported CBOR major type %d' % mt)


def decode(s):
    return cbor(base64.b64decode(s))[0]


def load_questie(toc):
    """Returns ({itemID: row}, {npcID: row}, {itemID: [npcID]}, {npcID: spawns}) for Era.

    Large values are split: the field line holds a `~N~` header and the base64 continues in
    `-1`..`-N` sub-keys, concatenated in order.
    """
    items, npcs, vendors, raw_spawns = {}, {}, {}, {}
    for line in open(toc, encoding='utf8'):
        m = re.match(r'## X-(Item|Npc)-(\d+)-(\w+?)(-\d+)?: (.*)', line.rstrip('\n'))
        if not m: continue
        kind, id, key, chunk, value = m[1], int(m[2]), m[3], m[4], m[5]
        if kind == 'Npc' and key == str(NPC_SPAWNS):
            raw_spawns[id] = raw_spawns.get(id, '') + ('' if re.fullmatch(r'~\d+~', value) else value)
        elif chunk:
            continue
        elif key == 'S':
            (items if kind == 'Item' else npcs)[id] = decode(value)
        elif kind == 'Item' and key == str(ITEM_VENDORS):
            vendors[id] = decode(value)
    spawns = {}
    for id, v in raw_spawns.items():
        if not v: continue
        zones = decode(v)
        if isinstance(zones, list):  # a Lua sequence {[1] = ...} (zone 1 is Dun Morogh)
            zones = {i + 1: c for i, c in enumerate(zones) if c}
        spawns[id] = zones
    return items, npcs, vendors, spawns


def load_ui_maps(addons):
    """Questie's AreaTable zone ID -> UiMapID, overrides applied."""
    src = open(os.path.join(addons, 'QuestieDB', 'support', 'Forever', 'Zones', 'areaIdToUiMapId.lua'), encoding='utf8').read()
    tables = dict(re.findall(r'ZoneDB\.private\.(\w+) = \[\[return \{(.*?)\}\]\]', src, re.S))
    maps = {int(a): int(b) for a, b in re.findall(r'\[(\d+)\] = (\d+)', tables['areaIdToUiMapId'])}
    maps.update({int(a): int(b) for a, b in re.findall(r'\[(\d+)\] = (\d+)', tables['areaIdToUiMapIdOverride'])})
    return maps


def load_game_data():
    """tools/game_data.json (update_game_data.py): ({released recipe itemIDs} or None, {itemID: spec spellID},
    {itemID: recipe subclass of the profession it really teaches, where Forever's category is wrong},
    {itemID: profession skill it requires})."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'game_data.json')
    if not os.path.exists(path):
        return None, {}, {}, {}
    import json
    data = json.load(open(path, encoding='utf8'))
    return set(data['released']), {int(k): v for k, v in data['specialty'].items()}, \
        {int(k): v for k, v in data.get('profession', {}).items()}, \
        {int(k): v for k, v in data.get('skill', {}).items()}


def load_arl(addons):
    """Returns ({itemID: set(npcID)}, {(npcID, itemID): stock}) from every installed ARL profession
    module; the second holds the vendors that sell a recipe in limited supply (AddLimitedVendor)."""
    vendors, limited = {}, {}
    for path in glob.glob(os.path.join(addons, 'AckisRecipeList_*', 'Recipes.lua')):
        src = open(path, encoding='utf8').read()
        for block in re.split(r'\n\s*recipe = AddRecipe\(', src)[1:]:
            if not re.match(r'\s*\d+,\s*V\.ORIG\b', block) or 'recipe:Retire' in block:
                continue
            item = re.search(r'recipe:SetRecipeItem\((\d+)', block)
            if not item: continue
            npcs = set()
            for args in re.findall(r'recipe:AddVendor\(([^)]*)\)', block):
                npcs.update(int(x) for x in re.findall(r'\d+', args))
            for args in re.findall(r'recipe:AddLimitedVendor\(([^)]*)\)', block):
                numbers = [int(x) for x in re.findall(r'\d+', args)]  # npcID, quantity pairs
                for npc, stock in zip(numbers[0::2], numbers[1::2]):
                    npcs.add(npc)
                    limited[(npc, int(item[1]))] = stock
            for args in re.findall(r'recipe:AddRepVendor\(([^)]*)\)', block):
                npcs.update(int(p) for p in (a.strip() for a in args.split(',')) if p.isdigit())
            if npcs:
                vendors.setdefault(int(item[1]), set()).update(npcs)
    return vendors, limited


def main(addons, out, arl_dir=None):
    items, npcs, questie_vendors, spawns = load_questie(os.path.join(addons, 'QuestieDB', 'QuestieDB_Forever.toc'))
    ui_maps = load_ui_maps(addons)
    arl_dir = arl_dir or addons
    arl_vendors, arl_limited = load_arl(arl_dir)
    released, specialty, profession, skill = load_game_data()

    def is_era_recipe(id):
        row = items.get(id)
        return row is not None and row.get(ITEM_CLASS) == CLASS_RECIPE \
            and row.get(ITEM_SUBCLASS, SUBCLASS_BOOK) != SUBCLASS_BOOK and id not in SOD_ITEMS \
            and (released is None or id in released)

    vendors = {}
    for source in (questie_vendors, arl_vendors):
        for item, sellers in source.items():
            if not is_era_recipe(item): continue
            for npc in sellers:
                if npc in npcs and (npc, item) not in NOT_SOLD:
                    vendors.setdefault(npc, set()).add(item)
    recipes = sorted({i for s in vendors.values() for i in s})
    limited = dict(arl_limited)
    limited.update(LIMITED)
    limited = {k: v for k, v in limited.items() if k[0] in vendors and k[1] in vendors[k[0]]}

    with open(out, 'w', encoding='utf8', newline='\n') as f:
        f.write('-- GENERATED by tools/generate_data.py from QuestieDB + Ackis Recipe List (WoW Forever).\n')
        f.write('-- Do not edit by hand.\n')
        f.write('local _, ns = ...\n\n')
        f.write('-- [vendor npcID] = { recipe itemID, ... }\n')
        f.write('ns.vendors = {\n')
        for npc in sorted(vendors):
            f.write('  [%d] = { %s }, -- %s\n' % (npc, ', '.join(map(str, sorted(vendors[npc]))), npcs[npc].get(NPC_NAME)))
        f.write('}\n\n')
        f.write('-- [vendor npcID] = { name = English name, faction = "A"|"H"|"AH" (absent: hostile to both by default),\n')
        f.write('--                    summoned = true (an engineer\'s bot: no fixed spot), uiMapID, x, y, ... }\n')
        f.write('-- Coordinates are 0-1 map fractions, one triple per spawn point.\n')
        f.write('ns.locations = {\n')
        unplaced = []
        for npc in sorted(vendors):
            points = []
            for zone, coords in ({} if npc in SUMMONED else spawns.get(npc) or {}).items():
                ui_map = ui_maps.get(zone)
                if not ui_map: continue
                for c in coords:
                    if len(points) < MAX_SPAWNS * 3 and c[0] >= 0 and c[1] >= 0:
                        points += [str(ui_map), '%.4f' % (c[0] / 100), '%.4f' % (c[1] / 100)]
            if not points and npc not in SUMMONED: unplaced.append(npc)
            faction = npcs[npc].get(NPC_FRIENDLY_TO)
            name = (npcs[npc].get(NPC_NAME) or '').replace('\\', '').replace('"', "'")
            fields = ['name = "%s"' % name] + (['faction = "%s"' % faction] if faction else []) \
                + (['summoned = true'] if npc in SUMMONED else []) + points
            f.write('  [%d] = { %s },\n' % (npc, ', '.join(fields)))
        f.write('}\n\n')
        f.write('-- English fallback names, used until the client has the item cached\n')
        f.write('ns.names = {\n')
        for id in recipes:
            f.write('  [%d] = "%s",\n' % (id, (items[id].get(ITEM_NAME) or '').replace('"', "'")))
        f.write('}\n\n')
        f.write('-- [vendor npcID] = { [recipe itemID] = stock }: sold in limited supply (restocks over time),\n')
        f.write('-- so often sold out. Never dropped for being missing from the merchant window.\n')
        f.write('ns.limited = {\n')
        for npc in sorted({k[0] for k in limited}):
            pairs = sorted((i, s) for (n, i), s in limited.items() if n == npc)
            f.write('  [%d] = { %s }, -- %s\n' % (npc, ', '.join('[%d] = %d' % p for p in pairs), npcs[npc].get(NPC_NAME)))
        f.write('}\n\n')
        f.write('-- [recipe itemID] = specialization spellID it requires (Forever ItemSparse.RequiredAbility)\n')
        f.write('ns.specialty = {\n')
        for id in recipes:
            if id in specialty:
                f.write('  [%d] = %d,\n' % (id, specialty[id]))
        f.write('}\n\n')
        # every mislabelled recipe, not only the vendors' here: Learn.lua adds vendors from merchant windows
        f.write('-- [recipe itemID] = recipe subclass of the profession it really teaches (1 Leatherworking, 2 Tailoring,\n')
        f.write('-- 3 Engineering, 4 Blacksmithing, ...), where Forever files the item under another one\n')
        f.write('ns.profession = {\n')
        for id in sorted(profession):
            f.write('  [%d] = %d,\n' % (id, profession[id]))
        f.write('}\n\n')
        # every released recipe, not only the vendors' here: Learn.lua adds vendors from merchant windows
        f.write('-- [recipe itemID] = profession skill it requires (Forever ItemSparse.RequiredSkillRank)\n')
        f.write('ns.skill = {\n')
        for id in sorted(skill):
            f.write('  [%d] = %d,\n' % (id, skill[id]))
        f.write('}\n')
    print('ARL modules: %d, %d vendors, %d recipes (%d limited, %d with a specialization), %d vendors without a location: %s' % (
        len(glob.glob(os.path.join(arl_dir, 'AckisRecipeList_*', 'Recipes.lua'))), len(vendors), len(recipes),
        len(limited), sum(1 for i in recipes if i in specialty), len(unplaced), unplaced))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
