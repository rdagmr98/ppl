# Segna "lock": true sulle domande le cui opzioni l'app non deve mescolare
# (lib/models.dart, Question.shuffled). Da rilanciare dopo ogni modifica al DB:
#   python tool/mark_lock.py assets/ppl_quiz.json
import json, re, sys

path = sys.argv[1]
d = json.load(open(path, encoding='utf-8'))

# Stessa regex di Question._letterRef: i riferimenti che l'app rimappa.
REMAP = re.compile(r"([Oo]pzion[ei]\s+)([A-D](?:\s*\([^()]*\))?(?:\s*(?:,|e|ed|o|oppure)\s*[A-D](?:\s*\([^()]*\))?)*)(?![\w.])", re.A)
# Opzioni che dipendono dalla posizione ("tutte le precedenti", "A e B").
POS_OPT = re.compile(r"\btutte\b|\bentramb|nessuna delle|\bsia (la|il|lo|l')|precedent|le altre|\b[A-D]\)? e [A-D]\b|rispost[ae] [A-D]\b|^\s*[A-D]\s*\.?$|posizion[ei] [A-D]\b", re.I)
# Spiegazioni che citano le opzioni per numero o ordine.
POS_EXP = re.compile(r"opzion[ei] [1-4]\b|(prim|second|terz|quart|ultim)[ae] (opzion|rispost|alternativ)|(opzion|rispost|alternativ)[ei] (precedent|successiv)", re.I)
# Lettere che non sono opzioni (spazi aerei, modi transponder...).
NOT_OPT = re.compile(r"(classe|classi|class|modo|modi|mode|tabella|categoria|gafor|zona|twenty|juliet|lettera|spazio classificato|codice)\W*\s*(\S+\s*[,e]\s*)?$", re.I)


def locked(q):
    if any(POS_OPT.search(o) for o in q['options']):
        return True
    e = q.get('explanation') or ''
    if POS_EXP.search(e):
        return True
    refs = [l for m in REMAP.finditer(e) for l in re.findall(r"\([^()]*\)|\b([A-D])\b", m.group(2), re.A) if l]
    if any(ord(l) - 65 >= len(q['options']) for l in refs):
        return True
    # ponytail: ogni altra lettera isolata blocca, anche se è "A parità di": meglio
    # una domanda non mescolata che una spiegazione con la lettera sbagliata.
    rest = REMAP.sub('', e)
    return any(not NOT_OPT.search(rest[max(0, m.start() - 35):m.start()])
               for m in re.finditer(r"\b[A-D]\b(?![.\-]\w)", rest))


n = 0
for s in d['subjects']:
    for q in s['questions']:
        q.pop('lock', None)
        if locked(q):
            q['lock'] = True
            n += 1
json.dump(d, open(path, 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
print('lock', n)
