"""Trains the category model: python3 train.py (needs numpy).

One linear layer over hashed pieces of words, in 8-bit numbers. The same
features are counted in lib/services/smart_categories.dart; the check values
at the end of the model file keep the two sides equal.
"""
import json, os, random, re, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '../../assets/categories/model.bin')
BUCKETS = 1 << 14
CLASSES = ['cat_groceries', 'cat_restaurants', 'cat_transport', 'cat_housing',
           'cat_health', 'cat_shopping', 'cat_entertainment', 'none']
LATIN = dict(zip('абвгдеёжзийклмнопрстуфхцчшщъыьэюяңөү',
                 'a b v g d e e zh z i i k l m n o p r s t u f h ts ch sh sch _ y _ e iu ia n o u'.split()))
# Different ways to write the same sound.
SAME = [('yu', 'iu'), ('ju', 'iu'), ('ya', 'ia'), ('ja', 'ia'), ('kh', 'h'), ('ck', 'k'), ('c', 'k'), ('y', 'i'),
        ('j', 'i'), ('w', 'v'), ('q', 'k'), ('ph', 'f'), ('x', 'ks')]


def words(text):
    text = ''.join(LATIN.get(c, c) for c in text.lower()).replace('_', '')
    text = text.replace('ch', '\1')
    for a, b in SAME:
        text = text.replace(a, b)
    text = text.replace('\1', 'ch')
    text = re.sub(r'(.)\1+', r'\1', re.sub(r'[^a-z]+', ' ', text))
    return [w for w in text.split() if len(w) > 1][:12]


def fnv(s):
    h = 0x811c9dc5
    for b in s.encode():
        h = ((h ^ b) * 0x01000193) & 0xffffffff
    return h


def features(text):
    found = set()
    ws = words(text)
    for w in ws:
        padded = f'<{w}>'
        found.add(fnv(padded) % BUCKETS)
        for n in (3, 4, 5):
            for i in range(len(padded) - n + 1):
                found.add(fnv(padded[i:i + n]) % BUCKETS)
    for a, b in zip(ws, ws[1:]):
        found.add(fnv(f'{a} {b}') % BUCKETS)
    return sorted(found)


def load():
    rows = []  # text, class, weight
    current = None
    for line in open(f'{HERE}/words.txt', encoding='utf8'):
        line = line.strip()
        if line.startswith('['):
            current = CLASSES.index(line[1:-1])
        elif line and not line.startswith('#'):
            rows += [(w.strip(), current, 4.0) for w in line.split(',') if w.strip()]
    for line in open(f'{HERE}/brands.tsv', encoding='utf8'):
        if line.startswith('#'):
            continue
        c, name = line.rstrip('\n').split('\t')
        rows.append((name, CLASSES.index(c), 1.5))
    return rows


def compose(rows, rng):
    """Names of shops: a kind and a proper name, in any order."""
    kinds = [[w for w, c, _ in rows if c == k and _ == 4.0 and len(w) > 3] for k in range(8)]
    people = [w for l in open(f'{HERE}/people.txt', encoding='utf8') if not l.startswith('#') for w in l.split()]
    roots = [p for p in people if p[-1] not in 'аяь']
    places = ('Ала-Тоо Манас Бишкек Ош Каракол Токмок Нарын Талас Иссык-Куль Ак-Буура Чуй Асанбай Джал Восток Запад Южный Центр '
              'Люкс Плюс Элит Премиум Стиль Звезда Мир Дом Сити Экспресс Береке Жибек Ырыс Алтын Ак-Кеме Нур Жылдыз Достук '
              'Кут Сапат Эталон Орион Олимп Галактика Радуга Уют Комфорт Лидер Мастер Алатау Тянь-Шань Нова Альфа Омега Арзан '
              'Экономный Любимый Наш Ваш Гранд Royal City Star Plus Best Lux Asia Bishkek House Center Group 24').split()
    result = []
    for c in range(7):
        for _ in range(2600):
            kind = rng.choice(kinds[c])
            name = rng.choice(places) if rng.random() < .55 else rng.choice(people)
            result.append((f'{kind} {name}' if rng.random() < .7 else f'{name} {kind}', c, 1.0))
    for _ in range(4200):
        first = rng.choice(people)
        root = rng.choice(roots)
        last = root + rng.choice(['ов', 'ова', 'ев', 'ева', 'бек', 'бекова', 'алиев', 'алиева', ' уулу', ' кызы', 'баев', 'баева', 'улов'])
        form = rng.random()
        result.append((first if form < .15 else f'{first} {last[0]}' if form < .4 else f'{last} {first}' if form < .75
                       else f'ИП {last}' if form < .85 else f'{first} {last}', 7, 1.0))
    for p in places:
        result.append((p, 7, 3.0))
    for _ in range(1500):
        result.append((rng.choice(['ОсОО', 'ИП', 'ЗАО', 'OsOO', '']) + ' ' + rng.choice(places) + ' ' + rng.choice(places), 7, 1.0))
    return result


def train(rows, seed=1, epochs=14, l2=2e-6):
    rng = np.random.default_rng(seed)
    x = [np.array(features(t), dtype=np.int64) for t, _, _ in rows]
    keep = [i for i, f in enumerate(x) if len(f)]
    x = [x[i] for i in keep]
    y = np.array([rows[i][1] for i in keep]); s = np.array([rows[i][2] for i in keep])
    s *= (len(y) / np.bincount(y, s, 8) / 8)[y] ** .5
    w = np.zeros((BUCKETS, 8), np.float32); b = np.zeros(8, np.float32); g2 = np.full_like(w, 1e-6); gb = np.full(8, 1e-6)
    for e in range(epochs):
        order = rng.permutation(len(x))
        for part in np.array_split(order, len(x) // 64):
            idx = np.concatenate([x[i] for i in part]); lens = np.array([len(x[i]) for i in part])
            row = np.repeat(np.arange(len(part)), lens); norm = 1 / np.sqrt(lens)
            z = np.zeros((len(part), 8)); np.add.at(z, row, w[idx]); z = z * norm[:, None] + b
            p = np.exp(z - z.max(1, keepdims=True)); p /= p.sum(1, keepdims=True)
            target = np.full((len(part), 8), .01); target[np.arange(len(part)), y[part]] = .93
            d = (p - target) * s[part][:, None] / 64
            u, inv = np.unique(idx, return_inverse=True)
            g = np.zeros((len(u), 8)); np.add.at(g, inv, (d * norm[:, None])[row]); g += l2 * w[u]
            g2[u] += g * g; w[u] -= .25 * g / np.sqrt(g2[u])
            gb += d.sum(0) ** 2; b -= .05 * d.sum(0) / np.sqrt(gb)
    return w, b


def predict(w, b, text):
    f = features(text)
    z = (w[f].sum(0) / np.sqrt(len(f)) if f else 0) + b
    p = np.exp(z - z.max()); return p / p.sum()


def report(w, b, rows, limit, show=False):
    right = wrong = silent = 0
    for text, c, *_ in rows:
        p = predict(w, b, text); k = int(p.argmax())
        guess = k if k != 7 and p[k] >= limit else 7
        if guess == c: right += 1
        elif guess == 7: silent += 1
        else: wrong += 1
        if show and guess != c: print('  ', text, '|', CLASSES[c][4:], '->', CLASSES[k][4:], round(float(p[k]), 2))
    n = len(rows)
    return f'right {right / n:.1%}, silent {silent / n:.1%}, wrong {wrong / n:.1%}'


if __name__ == '__main__':
    rng = random.Random(7)
    base = load()
    check = [(t, CLASSES.index(c)) for c, t in (l.rstrip('\n').split('\t') for l in open(f'{HERE}/check.tsv', encoding='utf8') if not l.startswith('#'))]
    known = {t.lower() for t, _ in check}
    base = [r for r in base if r[0].lower() not in known]
    # A tenth of the brands near Kyrgyzstan is kept away to see how it does on new names.
    held = {r[0].lower() for r in base if r[2] == 1.5 and rng.random() < .1}
    if 'final' not in sys.argv:
        part = [r for r in base if r[0].lower() not in held]
        w, b = train(part + compose(part, rng))
        for limit in (.4, .5, .6):
            print(limit, 'brands:', report(w, b, [r for r in base if r[0].lower() in held], limit), '| check:', report(w, b, check, limit))
        report(w, b, check, .5, show=True)
    else:
        w, b = train(base + compose(base, rng))
        print('check:', report(w, b, check, .5))
        scale = np.abs(w).max(0) / 127
        packed = np.round(w / scale).astype(np.int8)
        print('packed:', report(packed * scale, b, check, .5))
        os.makedirs(os.path.dirname(OUT), exist_ok=True)
        with open(OUT, 'wb') as f:
            f.write(np.array([BUCKETS, 8], '<u4').tobytes() + scale.astype('<f4').tobytes() + b.astype('<f4').tobytes() + packed.tobytes())
        probe = [t for t, _ in check[::6]]
        json.dump([[t, features(t)[:5], [round(float(x), 3) for x in predict(packed * scale, b, t)]] for t in probe],
                  open(os.path.join(HERE, '../../test/fixtures/categories.json'), 'w'), ensure_ascii=False)
