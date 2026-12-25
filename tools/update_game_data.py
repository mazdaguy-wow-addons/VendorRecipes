"""Refreshes tools/game_data.json from WoW Forever's own game tables (wago.tools, latest Forever build).

    python -I tools/update_game_data.py

Two things generate_data.py needs that QuestieDB and Ackis Recipe List don't have:
  * released: the recipe items Forever's client has full data for (ItemSparse). Recipes of content
    Forever hasn't opened yet (e.g. the Ahn'Qiraj vendors) are in Item but not ItemSparse: the game
    can't even name them, and their vendors don't sell them yet.
  * specialty: the specialization a recipe requires (ItemSparse.RequiredAbility), e.g. 10660 Tribal
    Leatherworking for Pattern: Devilsaur Gauntlets.
  * profession: recipes whose item category (Item.SubclassID, what the client's GetItemInfoInstant
    returns) names another profession than the one whose recipe list they teach into
    (SkillLineAbility of the taught spell). Forever mislabels a few, e.g. the plate Plans: Goregasher
    Grips are filed as Leatherworking but teach Blacksmithing. Saved as the right recipe subclass.
  * skill: the profession skill a recipe requires (ItemSparse.RequiredSkillRank), for the option
    that leaves out recipes far above a character's skill.
Run it after a Forever patch, then regenerate Data.lua.
"""
import csv, io, json, os, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'game_data.json')
CLASS_RECIPE = 9
# profession skill line -> recipe item subclass (Leatherworking 1, Tailoring 2, ... Fishing 9)
SKILL_SUBCLASS = {165: 1, 197: 2, 202: 3, 164: 4, 185: 5, 171: 6, 129: 7, 333: 8, 356: 9}


def get(url):
    request = urllib.request.Request(url, headers={'User-Agent': 'vendor-recipes-data'})
    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read().decode('utf8')


def main():
    build = json.loads(get('https://wago.tools/api/builds'))['wowf'][0]['version']
    items = {int(r['ID']): r for r in csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/Item/csv?build={build}')))}
    sparse = {int(r['ID']): r for r in csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/ItemSparse/csv?build={build}')))}
    spells = {int(r['ID']): r['Name_lang'] for r in csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/SpellName/csv?build={build}')))}

    def table(name):
        return csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/{name}/csv?build={build}')))
    effect_spell = {int(r['ID']): int(r['SpellID']) for r in table('ItemEffect')}
    item_spells = {}
    for r in table('ItemXItemEffect'):
        item_spells.setdefault(int(r['ItemID']), set()).add(effect_spell.get(int(r['ItemEffectID'])))
    spell_skills = {}
    for r in table('SkillLineAbility'):
        if int(r['SkillLine']) in SKILL_SUBCLASS:
            spell_skills.setdefault(int(r['Spell']), set()).add(int(r['SkillLine']))
    # a recipe item casts a "Learning" spell whose effect triggers the recipe spell
    triggers = {}
    for r in table('SpellEffect'):
        t = int(r.get('EffectTriggerSpell') or 0)
        if t: triggers.setdefault(int(r['SpellID']), set()).add(t)

    recipes = sorted(i for i, r in items.items() if int(r.get('ClassID') or 0) == CLASS_RECIPE)
    released = [i for i in recipes if i in sparse]
    specialty = {}
    for i in released:
        ability = int(sparse[i].get('RequiredAbility') or 0)
        if ability:
            specialty[str(i)] = ability
    profession = {}
    for i in released:
        taught = set()
        for s in item_spells.get(i, ()):
            for t in {s} | triggers.get(s, set()):
                taught |= spell_skills.get(t, set())
        if len(taught) == 1:  # one profession's recipe list, and it isn't the one the category names
            sub = SKILL_SUBCLASS[taught.pop()]
            if sub != int(items[i].get('SubclassID') or 0):
                profession[str(i)] = sub
    skill = {str(i): int(sparse[i].get('RequiredSkillRank') or 0) for i in released
             if int(sparse[i].get('RequiredSkillRank') or 0) > 0}
    data = {
        'build': build,
        'skill': skill,
        'released': released,
        'specialty': specialty,
        'profession': profession,
        'specialty_names': {str(a): spells.get(a, '?') for a in sorted(set(specialty.values()))},
    }
    with open(OUT, 'w', encoding='utf8', newline='\n') as f:
        json.dump(data, f, indent=1, sort_keys=True)
        f.write('\n')
    print(f'Forever build {build}: {len(recipes)} recipe items, {len(released)} in the game, '
          f'{len(specialty)} needing a specialization ({", ".join(data["specialty_names"].values())}), '
          f'{len(profession)} filed under the wrong profession')


if __name__ == '__main__':
    main()
