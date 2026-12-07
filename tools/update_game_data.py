"""Refreshes tools/game_data.json from WoW Forever's own game tables (wago.tools, latest Forever build).

    python -I tools/update_game_data.py

Two things generate_data.py needs that QuestieDB and Ackis Recipe List don't have:
  * released: the recipe items Forever's client has full data for (ItemSparse). Recipes of content
    Forever hasn't opened yet (e.g. the Ahn'Qiraj vendors) are in Item but not ItemSparse: the game
    can't even name them, and their vendors don't sell them yet.
  * specialty: the specialization a recipe requires (ItemSparse.RequiredAbility), e.g. 10660 Tribal
    Leatherworking for Pattern: Devilsaur Gauntlets.
Run it after a Forever patch, then regenerate Data.lua.
"""
import csv, io, json, os, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'game_data.json')
CLASS_RECIPE = 9


def get(url):
    request = urllib.request.Request(url, headers={'User-Agent': 'vendor-recipes-data'})
    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read().decode('utf8')


def main():
    build = json.loads(get('https://wago.tools/api/builds'))['wowf'][0]['version']
    items = {int(r['ID']): r for r in csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/Item/csv?build={build}')))}
    sparse = {int(r['ID']): r for r in csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/ItemSparse/csv?build={build}')))}
    spells = {int(r['ID']): r['Name_lang'] for r in csv.DictReader(io.StringIO(get(f'https://wago.tools/db2/SpellName/csv?build={build}')))}

    recipes = sorted(i for i, r in items.items() if int(r.get('ClassID') or 0) == CLASS_RECIPE)
    released = [i for i in recipes if i in sparse]
    specialty = {}
    for i in released:
        ability = int(sparse[i].get('RequiredAbility') or 0)
        if ability:
            specialty[str(i)] = ability
    data = {
        'build': build,
        'released': released,
        'specialty': specialty,
        'specialty_names': {str(a): spells.get(a, '?') for a in sorted(set(specialty.values()))},
    }
    with open(OUT, 'w', encoding='utf8', newline='\n') as f:
        json.dump(data, f, indent=1, sort_keys=True)
        f.write('\n')
    print(f'Forever build {build}: {len(recipes)} recipe items, {len(released)} in the game, '
          f'{len(specialty)} needing a specialization ({", ".join(data["specialty_names"].values())})')


if __name__ == '__main__':
    main()
