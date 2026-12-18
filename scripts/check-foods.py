# Sanity checks for foods.json. Exit non-zero on any failure.
import json, sys
d = json.load(open(sys.argv[1] if len(sys.argv) > 1 else 'foods.json'))
F = {f['id']: f for f in d['foods']}
BOUNDS = {  # carbs per 100 g
 'bread': (20, 85), 'grain': (10, 80), 'cereal': (55, 95), 'fruit': (3, 85), 'vegetable': (0, 30), 'drink': (0, 15),
 'alcohol': (0, 20), 'dairy': (0, 20), 'meat': (0, 15), 'fish': (0, 25), 'nut': (5, 55), 'sweet': (5, 100), 'snack': (5, 85),
 'condiment': (0, 75), 'spread': (0, 100), 'dish': (3, 40), 'fastfood': (5, 60), 'pizza': (25, 40), 'mexican': (5, 45),
 'sandwich': (15, 45), 'sushi': (15, 30), 'soup': (1, 15), 'legume': (2, 35), 'egg': (0, 15)}
errs = []
for f in d['foods']:
    i, c, fib, p, fat, g, kcal = f['id'], f['carbs'], f['fiber'], f['protein'], f['fat'], f['grams'], f['kcal']
    if f['category'] not in BOUNDS: errs.append(f'{i}: unknown category'); continue
    lo, hi = BOUNDS[f['category']]
    per100 = c / g * 100
    if not lo <= per100 <= hi: errs.append(f'{i}: {per100:.1f} g carbs/100 g outside {lo}-{hi}')
    if fib > c: errs.append(f'{i}: fiber > carbs')
    if c + p + fat > g: errs.append(f'{i}: macros exceed serving weight')
    if f['category'] != 'alcohol':  # alcohol adds 7 kcal/g not in macros
        atw = 4 * (c - fib) + 2 * fib + 4 * p + 9 * fat
        if abs(atw - kcal) > max(0.2 * kcal, 12): errs.append(f'{i}: kcal {kcal} vs Atwater {atw:.0f}')
    if not f['aliases'] and not f['vision']: pass
    if f.get('source') is None and d.get('source') is None: errs.append(f'{i}: no source')
def rng(i, lo, hi):
    if not lo <= F[i]['carbs'] <= hi: errs.append(f'ANCHOR {i}: {F[i]["carbs"]} not in {lo}-{hi}')
rng('white_bread', 12, 16); rng('banana', 25, 29); rng('white_rice', 43, 47); rng('apple', 23, 27)
rng('cola', 37, 41); rng('cheese_pizza', 30, 36); rng('pepperoni_pizza', 30, 36); rng('glucose_tab', 4, 4)
print(f"{len(d['foods'])} foods, {len(errs)} problems")
for e in errs: print(' -', e)
sys.exit(1 if errs else 0)
