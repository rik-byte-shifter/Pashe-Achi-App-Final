import json
from pathlib import Path

import pandas as pd
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import classification_report, confusion_matrix, f1_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline

ROOT = Path(__file__).resolve().parent
ASSETS = ROOT.parent.parent / 'assets' / 'ml'
ASSETS.mkdir(parents=True, exist_ok=True)

df = pd.read_csv(ROOT / 'alerts.csv').dropna(subset=['text', 'type', 'severity'])
df['text'] = df.text.astype(str).str.strip()
df['source'] = df.get('source', 'synthetic').fillna('synthetic')

hand = df[df.source != 'synthetic']
syn = df[df.source == 'synthetic']

if len(syn) > 0:
    syn_tr, syn_te = train_test_split(syn, test_size=0.15, stratify=syn['type'], random_state=7)
else:
    syn_tr, syn_te = syn, syn.iloc[0:0]

if len(hand) >= 14:
    hand_tr, hand_te = train_test_split(hand, test_size=0.6, stratify=hand['type'], random_state=7)
elif len(hand) > 0:
    hand_tr, hand_te = train_test_split(hand, test_size=0.5, random_state=7)
else:
    # All synthetic: hold out part of synthetic as the evaluation set.
    hand_tr, hand_te = syn.iloc[0:0], syn_te.copy()
    syn_te = syn_te.iloc[0:0]

train = pd.concat([syn_tr, hand_tr], ignore_index=True)
test_real = hand_te if len(hand_te) else syn_tr.sample(frac=0.15, random_state=3)
test_syn = syn_te if len(syn_te) else test_real


def make():
    return Pipeline([
        ('tfidf', TfidfVectorizer(
            analyzer='char_wb',
            ngram_range=(2, 4),
            max_features=6000,
            sublinear_tf=True,
            lowercase=True,
        )),
        ('clf', LogisticRegression(C=4.0, max_iter=3000, class_weight='balanced')),
    ])


def run(col, out_json):
    pipe = make().fit(train.text, train[col].astype(str))
    for name, te in [('held-out test', test_real), ('synthetic test', test_syn)]:
        if len(te) == 0:
            continue
        pred = pipe.predict(te.text)
        print(f'== {col} / {name}: macro-F1 = {f1_score(te[col].astype(str), pred, average="macro"):.3f}')
        print(classification_report(te[col].astype(str), pred, zero_division=0))
        print(confusion_matrix(te[col].astype(str), pred, labels=pipe.classes_))
    vectorizer, clf = pipe.named_steps['tfidf'], pipe.named_steps['clf']
    payload = {
        'classes': clf.classes_.tolist(),
        'vocab': {k: int(i) for k, i in vectorizer.vocabulary_.items()},
        'idf': [round(float(x), 5) for x in vectorizer.idf_],
        'coef': [[round(float(x), 5) for x in row] for row in clf.coef_],
        'intercept': [round(float(x), 5) for x in clf.intercept_],
    }
    Path(out_json).write_text(json.dumps(payload, ensure_ascii=False), encoding='utf-8')
    print('Wrote', out_json)
    return pipe


type_pipe = run('type', ASSETS / 'alert_type.json')
sev_pipe = run('severity', ASSETS / 'alert_severity.json')
sample = test_real.sample(min(12, len(test_real)), random_state=1).text.tolist()
probs = type_pipe.predict_proba(sample)
(ROOT / 'parity.json').write_text(json.dumps([
    {'text': t, 'label': type_pipe.classes_[p.argmax()], 'confidence': float(p.max())}
    for t, p in zip(sample, probs)
], ensure_ascii=False, indent=2), encoding='utf-8')
print('Wrote parity.json; train rows=', len(train), 'held-out=', len(test_real))
