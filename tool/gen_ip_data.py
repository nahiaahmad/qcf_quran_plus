"""Generate lib/src/data/ip_data.dart (the Indo-Pak Muṣḥaf text) and its
verse-by-verse check, for the qcf_quran_plus fork (ShiaNur b32, 2026-12-22).

Inputs:
  1. QUL «QPC Nastaleeq script – word by word» JSON (qpc-nastaleeq-script-
     word-by-word), downloaded by the owner with her QUL account.
  2. lib/src/data/dk_data.dart (the Madinah text the app draws; its \\n sit at
     the page's line breaks) and lib/src/data/quran_data.dart (verse order).
Outputs:
  3. lib/src/data/ip_data.dart
  4. a JSON report and a Markdown report of the check.

The QUL words' letters and marks are never changed: they are joined with one
space, and «\\n» takes the place of the space wherever the Madinah verse
breaks its line after the same word. Spacing only: a space INSIDE a word
position (the print's two-piece spellings, e.g. «مَّا نِعَتُهُمْ» 59:2) is
kept as a no-break space, so it is never read as a word break (IpQuran draws
it as a space); spacing before or after a word's text is padding and is
dropped. Every such word is listed in the report.

Alignment (ALIGN below, a closed list): each Madinah word pairs with one
Indo-Pak word, except (1) the quarter sign «۞» standing alone as the first
Madinah word (198 verses): the Indo-Pak text marks quarters in the margin and
carries no «۞», so it pairs with nothing; (2) 15:7, 27:20, 36:22: one Madinah
word is two Indo-Pak words; (3) 37:130: two Madinah words are one Indo-Pak
word. Any other difference in count STOPS the run: nothing is written. A
Madinah line break inside a pair of (2)/(3), or right after a lone «۞», also
stops it (there is none).

Usage: python3 -I tool/gen_ip_data.py <qul.json> <dk_data.dart> \\
           <quran_data.dart> <ip_data.dart> <report.json> <report.md>
"""
import json
import re
import sys
import unicodedata as U

qulp, dkp, qdp, outp, repj, repm = sys.argv[1:7]

# ── 1. The Madinah text and the verse order ────────────────────────────────
src = open(dkp, encoding='utf-8').read()
m = re.search(r'const List<String> dkAyahText = \[(.*?)\n\];', src, flags=re.S)
dk = [s.replace('\\n', '\n')
      for s in re.findall(r"^\s*'((?:[^'\\]|\\.)*)',\s*$", m.group(1), flags=re.M)]
assert len(dk) == 6236, len(dk)
qd = open(qdp, encoding='utf-8').read()
order = [(int(a), int(b)) for a, b in re.findall(
    r'"sora":\s*(\d+),.*?"aya_no":\s*(\d+),\s*"aya_text"', qd, flags=re.S)]
assert len(order) == 6236, len(order)

# ── 2. The QUL words, by verse, in order ───────────────────────────────────
raw = json.load(open(qulp, encoding='utf-8'))
words = {}          # (s, a) -> {position: text}


def add_word(s, a, pos, text):
    words.setdefault((int(s), int(a)), {})
    d = words[(int(s), int(a))]
    if int(pos) in d and d[int(pos)] != text:
        raise SystemExit(f'two texts for {s}:{a}:{pos}')
    d[int(pos)] = text


entries = raw.values() if isinstance(raw, dict) else raw
shape = None
for e in entries:
    if isinstance(e, dict) and 'words' in e and isinstance(e['words'], list):
        shape = shape or 'verse'
        vk = e.get('verse_key') or f"{e['surah']}:{e['ayah']}"
        s, a = vk.split(':')
        for w in e['words']:
            loc = w.get('location')
            pos = w.get('position') or (loc.split(':')[2] if loc else None)
            add_word(s, a, pos, w['text'])
    elif isinstance(e, dict) and ('location' in e or 'word' in e):
        shape = shape or 'word'
        if 'location' in e and e['location']:
            s, a, pos = e['location'].split(':')
        else:
            s, a, pos = e['surah'], e['ayah'], e['word']
        add_word(s, a, pos, e['text'])
    else:
        raise SystemExit(f'unknown entry shape: {str(e)[:200]}')

missing = [k for k in order if k not in words]
extra = [k for k in words if k not in set(order)]
if missing or extra:
    raise SystemExit(f'verse sets differ: missing {missing[:10]} extra {extra[:10]}')

NBSP = '\u00A0'
ip_words = {}
spacing = []   # every word whose spacing was touched (never a letter or mark)
for k, d in words.items():
    pos = sorted(d)
    if pos != list(range(1, len(pos) + 1)):
        raise SystemExit(f'{k}: word positions not 1..n: {pos}')
    ws = []
    for p in pos:
        src_w = d[p]
        if '\n' in src_w:
            raise SystemExit(f'{k}: a word with a line break: {src_w!r}')
        w = src_w.strip()
        w = ''.join(NBSP if c.isspace() else c for c in w)
        if not w:
            raise SystemExit(f'{k}: an empty word at {p}')
        if w != src_w:
            what = []
            pad = (src_w[:len(src_w) - len(src_w.lstrip())]
                   + src_w[len(src_w.rstrip()):])
            if pad:
                what.append('padding dropped: '
                            + ' '.join(f'U+{ord(c):04X}' for c in pad))
            if any(c.isspace() for c in src_w.strip()):
                what.append('inner space kept as U+00A0')
            spacing.append({'word': f'{k[0]}:{k[1]}:{p}', 'source': src_w,
                            'kept': w, 'what': '; '.join(what)})
        ws.append(w)
    ip_words[k] = ws

# ── 3. Word counts, verse number included ──────────────────────────────────
DIGITS = set('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹')


def dk_split(text):
    """Madinah words in order, and the word indexes after which a line ends."""
    out, breaks = [], []
    for li, line in enumerate(text.split('\n')):
        ws = line.split()
        out.extend(ws)
        if li < len(text.split('\n')) - 1 and out:
            breaks.append(len(out) - 1)
    return out, breaks


# The closed alignment list (see the docstring). Value: for the verse, the
# Madinah word index → how many Indo-Pak words it pairs with; a tuple key
# (j, j + 1) → both Madinah words pair with one Indo-Pak word.
QUARTER = '\u06DE'
ALIGN = {
    (15, 7): {0: 2},     # لَّوْمَا → لَوْ | مَا
    (27, 20): {3: 2},    # مَالِيَ → مَا | لِيَ
    (36, 22): {0: 2},    # وَمَالِيَ → وَمَا | لِيَ
    (37, 130): {(2, 3): 1},  # إِلْ | يَاسِينَ → اِلْ يَاسِيْنَ
}


def units_of(k, d):
    """The verse's pairs: (Madinah word indexes, Indo-Pak word count)."""
    special = ALIGN.get(k, {})
    out, j = [], 0
    while j < len(d):
        if (j, j + 1) in special:
            out.append(([j, j + 1], special[(j, j + 1)]))
            j += 2
            continue
        if j == 0 and d[0] == QUARTER:
            out.append(([0], 0))
        else:
            out.append(([j], special.get(j, 1)))
        j += 1
    return out


count_diff = []
pairs = {}     # k -> (units, [(madinah words, indopak words)])
aligned = {'quarter_alone': 0, 'one_to_two': 0, 'two_to_one': 0}
for i, k in enumerate(order):
    d, _ = dk_split(dk[i])
    ws = ip_words[k]
    us = units_of(k, d)
    if sum(n for _, n in us) != len(ws):
        count_diff.append((k, len(d), len(ws), d, ws))
        continue
    if not (ws and ws[-1][0] in DIGITS):
        raise SystemExit(f'{k}: the last QUL word is not the verse number: {ws[-1]!r}')
    out, at = [], 0
    for js, n in us:
        out.append(([d[j] for j in js], ws[at:at + n]))
        at += n
        if n == 0: aligned['quarter_alone'] += 1
        elif len(js) == 1 and n == 2: aligned['one_to_two'] += 1
        elif len(js) == 2: aligned['two_to_one'] += 1
    pairs[k] = (us, out)

if count_diff:
    with open(repj, 'w', encoding='utf-8') as f:
        json.dump({'stopped': 'word counts differ',
                   'verses': [{'verse': f'{k[0]}:{k[1]}', 'madinah': n1, 'indopak': n2,
                               'madinah_words': a, 'indopak_words': b}
                              for k, n1, n2, a, b in count_diff]},
                  f, ensure_ascii=False, indent=1)
    print(f'STOP: {len(count_diff)} verses differ in word count; nothing written. See {repj}')
    for k, n1, n2, a, b in count_diff[:20]:
        print(f'  {k[0]}:{k[1]} madinah {n1} indopak {n2}')
    sys.exit(2)

# ── 4. The data file ───────────────────────────────────────────────────────
ip_text = []
for i, k in enumerate(order):
    _, breaks = dk_split(dk[i])
    us, _ = pairs[k]
    ws = ip_words[k]
    # Madinah break after word j → Indo-Pak break after the last word of the
    # pair that ends with j.
    ip_breaks, at = set(), 0
    for js, n in us:
        at += n
        for j in js:
            if j in breaks:
                if j != js[-1] or n == 0:
                    raise SystemExit(f'{k}: a Madinah line break inside an aligned pair')
                ip_breaks.add(at - 1)
    parts = []
    for j, w in enumerate(ws):
        parts.append(w)
        if j < len(ws) - 1:
            parts.append('\n' if j in ip_breaks else ' ')
    ip_text.append(''.join(parts))
    # The same pieces as the Madinah verse.
    assert ip_text[-1].count('\n') == dk[i].count('\n'), k


def dart(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('\n', '\\n') + "'"


with open(outp, 'w', encoding='utf-8') as f:
    f.write('// GENERATED by tool/gen_ip_data.py from QUL «QPC Nastaleeq script – word by\n'
            '// word» (King Fahd Glorious Quran Printing Complex). Do not edit by hand.\n'
            '// The words are the source\'s own, joined by single spaces; line breaks (\\n)\n'
            '// sit after exactly the same words as dk_data.dart, so every page keeps the\n'
            '// same 15 lines and the same verses. Check: tool/gen_ip_data.py report.\n'
            '// ignore_for_file: lines_longer_than_80_chars\n\n'
            '/// The Indo-Pak (QPC Nastaleeq) text of every verse, in Muṣḥaf order\n'
            '/// (index = verse id - 1); the verse number with its stop sign is the\n'
            '/// last word.\n'
            'const List<String> ipAyahText = [\n')
    for t in ip_text:
        f.write(f'  {dart(t)},\n')
    f.write('];\n')

# ── 5. Letters: marks removed, known spellings folded ──────────────────────
# Removed: every combining mark (Mn), the small high/low letters and signs
# (U+06D6–U+06ED), tatweel, digits, the verse sign, ZWJ/ZWNJ, and the stop
# signs this font draws from U+FD30–U+FDFF. Folded: ٱ→ا, أ/إ/آ→ا, ى/ی→ي,
# the standing (dagger) alif ٰ→ا, and the Persian/Urdu letter forms the
# Indo-Pak text uses for the same letter (ک→ك, ہ/ۃ→ه/ة, ی→ي) — each fold is
# counted in the report.
FOLDS = {
    '\u0671': '\u0627', '\u0623': '\u0627', '\u0625': '\u0627', '\u0622': '\u0627',
    '\u0649': '\u064A', '\u06CC': '\u064A', '\u06D2': '\u064A',
    '\u06A9': '\u0643', '\u06C1': '\u0647', '\u06C3': '\u0629', '\u06BE': '\u0647',
    '\u0670': '\u0627',
}
fold_counts = {}


def skel(word, side):
    w = U.normalize('NFD', word)
    out = []
    for c in w:
        o = ord(c)
        if c == '\u0670':           # the standing alif is a mark in Unicode
            pass
        elif U.category(c) == 'Mn':
            continue
        if 0x06D6 <= o <= 0x06ED or o in (0x0640, 0x06DD, 0x200C, 0x200D, 0x06DE):
            continue
        if 0xFD30 <= o <= 0xFDFF:
            continue
        if c in DIGITS or c.isspace():
            continue
        if c in FOLDS:
            fold_counts[(side, c)] = fold_counts.get((side, c), 0) + 1
            c = FOLDS[c]
        out.append(c)
    return ''.join(out)


# ── 5b. Placement folds (shown to d5 beside the brief's folds) ─────────────
# The two prints place the same letters differently in three known places.
# Each fold below is narrow, named and counted; none removes a letter that
# could change a reading (a standing alif still counts as an alif, so
# «مَٰلِكِ» against «مَلِكِ» would still be a leftover):
#   P1 (Madinah only) the standing alif on a silent seat, «ىٰ» / «وٰ» (عَلَىٰ,
#      ٱلصَّلَوٰةَ), is read before its seat, as Indo-Pak writes it
#      (عَلٰي, الصَّلٰوةَ). A seat with a vowel of its own is not silent.
#   P2 hamza + long ā: Madinah «ءَا» (bare hamza then alif) and Indo-Pak «اٰ»
#      (alif carrying only a standing alif) are both one alif here, as «آ»
#      already is (ءَامَنُوا۟ / اٰمَنُوْا, ٱلْقُرْءَانُ / الْقُرْاٰنُ).
#   P3 (Indo-Pak only) the standing alif of the Divine Name, «للّٰه», which the
#      Madinah print leaves implied (ٱللَّهِ / اللّٰهِ).
VOWELS = {chr(c) for c in range(0x064B, 0x0653)}
DAGGER = '\u0670'
place_counts = {}


def clusters(word):
    """(base, marks) in order; marks are the combining marks after a base."""
    out = []
    for c in U.normalize('NFD', word):
        if U.category(c) == 'Mn' and out:
            out[-1][1].append(c)
        else:
            out.append([c, []])
    return out


def skel2(word, side):
    cs = clusters(word)
    out = []
    for n, (b, ms) in enumerate(cs):
        o = ord(b)
        nxt = cs[n + 1][0] if n + 1 < len(cs) else ''
        prv = cs[n - 1][0] if n else ''
        silent = DAGGER in ms and not (VOWELS & set(ms))
        if (0x06D6 <= o <= 0x06ED or o in (0x0640, 0x06DD, 0x200C, 0x200D, 0x06DE)
                or 0xFD30 <= o <= 0xFDFF or b in DIGITS or b.isspace()):
            continue
        if side == 'madinah' and b == '\u0621' and nxt == '\u0627':
            place_counts['P2 madinah ءا'] = place_counts.get('P2 madinah ءا', 0) + 1
            continue
        if side == 'madinah' and b in ('\u0649', '\u0648') and silent:
            place_counts['P1 madinah ىٰ/وٰ'] = place_counts.get('P1 madinah ىٰ/وٰ', 0) + 1
            out.append('\u0627')
            out.append(FOLDS.get(b, b))
            continue
        out.append(FOLDS.get(b, b))
        if DAGGER in ms:
            if side == 'indopak' and b == '\u0627' and silent:
                place_counts['P2 indopak اٰ'] = place_counts.get('P2 indopak اٰ', 0) + 1
            elif (side == 'indopak' and b == '\u0644' and prv == '\u0644'
                  and '\u0651' in ms and nxt == '\u0647'):
                place_counts['P3 indopak للّٰه'] = place_counts.get('P3 indopak للّٰه', 0) + 1
            else:
                out.append('\u0627')
    return ''.join(out)


left = []      # every word whose letters still differ after P1–P3
basic_left = []  # every word whose letters differ under the brief's folds alone
for i, k in enumerate(order):
    d, _ = dk_split(dk[i])
    ws = ip_words[k]
    _, out = pairs[k]
    for j, (ma, ib) in enumerate(out[:-1]):              # numbers compared below
        if not ib:
            continue                                     # the lone «۞»
        a, b = ' '.join(ma), ' '.join(ib)
        sa, sb = skel(a, 'madinah'), skel(b, 'indopak')
        if sa != sb:
            basic_left.append((k, j + 1))
            pa, pb = skel2(a, 'madinah'), skel2(b, 'indopak')
            if pa != pb:
                left.append({'verse': f'{k[0]}:{k[1]}', 'word': j + 1,
                             'madinah': a, 'indopak': b,
                             'madinah_letters': pa, 'indopak_letters': pb})
    # The verse number itself.
    na = ''.join(c for c in d[-1] if c in DIGITS)
    nb = ''.join(c for c in ws[-1] if c in DIGITS)
    if na != nb or int(na.translate(str.maketrans('٠١٢٣٤٥٦٧٨٩', '0123456789'))) != k[1]:
        left.append({'verse': f'{k[0]}:{k[1]}', 'word': len(ws), 'madinah': d[-1],
                     'indopak': ws[-1], 'madinah_letters': na, 'indopak_letters': nb,
                     'note': 'verse number'})

# Group the leftovers by their letter pair, so a spelling that recurs is
# read once with every verse that carries it.
groups = {}
for x in left:
    groups.setdefault((x['madinah_letters'], x['indopak_letters']), []).append(x)

report = {
    'source': qulp,
    'verses': len(order),
    'words_indopak': sum(len(v) for v in ip_words.values()),
    'word_counts_equal_after_alignment': len(order),
    'aligned': aligned,
    'line_breaks_equal': len(order),
    'folds': {f'{s} U+{ord(c):04X} {c}→{FOLDS[c]}': n for (s, c), n in sorted(fold_counts.items())},
    'spacing': spacing,
    'leftover_words_brief_folds_only': len(basic_left),
    'placement_folds': place_counts,
    'leftover_words': len(left),
    'leftover_groups': len(groups),
    'groups': [{'madinah_letters': a, 'indopak_letters': b, 'count': len(v),
                'verses': [f"{x['verse']}#{x['word']}" for x in v],
                'example_madinah': v[0]['madinah'], 'example_indopak': v[0]['indopak']}
               for (a, b), v in sorted(groups.items(), key=lambda kv: -len(kv[1]))],
    'all': left,
}
with open(repj, 'w', encoding='utf-8') as f:
    json.dump(report, f, ensure_ascii=False, indent=1)

with open(repm, 'w', encoding='utf-8') as f:
    f.write('# Indo-Pak text check (QPC Nastaleeq vs the Madinah text we draw)\n\n')
    f.write(f'- Verses: {len(order)}; word counts equal after the closed alignment (verse number included): {len(order)}/{len(order)}\n')
    f.write(f"- Aligned: lone «۞» with no Indo-Pak word {aligned['quarter_alone']}; one Madinah word = two Indo-Pak {aligned['one_to_two']}; two = one {aligned['two_to_one']}\n")
    f.write(f'- Line breaks on the same words: {len(order)}/{len(order)}\n')
    f.write(f'- Words whose letters differ under the brief\'s folds alone: {len(basic_left)}\n')
    f.write(f'- After the three placement folds P1–P3 (below): {len(left)} '
            f'({len(groups)} distinct spellings), every one listed\n')
    f.write(f'- Words whose spacing was touched (no letter or mark): {len(spacing)}\n\n')
    f.write('## Spacing (letters and marks untouched)\n\n| word | source | kept | what |\n|---|---|---|---|\n')
    for x in spacing:
        f.write(f"| {x['word']} | {x['source']!r} | {x['kept']!r} | {x['what']} |\n")
    f.write('\n## Placement folds (P1–P3, see tool/gen_ip_data.py §5b)\n\n')
    for kf, n in sorted(place_counts.items()):
        f.write(f'- {kf}: {n}\n')
    f.write('\n## Folds applied\n\n')
    for kf, n in report['folds'].items():
        f.write(f'- {kf}: {n}\n')
    f.write('\n## Every leftover, grouped by spelling\n\n| # | Madinah | Indo-Pak | letters (M → I) | count | verses |\n|---|---|---|---|---|---|\n')
    for n, g in enumerate(report['groups'], 1):
        f.write(f"| {n} | {g['example_madinah']} | {g['example_indopak']} | "
                f"{g['madinah_letters']} → {g['indopak_letters']} | {g['count']} | "
                f"{', '.join(g['verses'])} |\n")

print(f'OK: {len(order)} verses, word counts and line breaks equal; '
      f'{len(left)} leftover words in {len(groups)} spellings. Wrote {outp}, {repj}, {repm}')
