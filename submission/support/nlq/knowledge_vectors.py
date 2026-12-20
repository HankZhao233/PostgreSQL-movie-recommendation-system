"""Embed training questions for pgvector. No test labels or answers enter the index."""
import csv
import hashlib
import json
import re
from pathlib import Path

import torch
from model import LABELS, cases, clean, corpus
from probe import Embedder, infer

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / 'out'

# Same closed vocabulary as qa4.fields. Remove filter values only in the retrieval branch.
FILTER = re.compile(
    r'0年?(?:到|至|和|-)0年?|0年(?:及?以前|及?以后|及?之前|及?之后)?|'
    r'中国|国产|美国|日本|法国|德国|英国|印度|韩国|意大利|西班牙|香港|'
    r'动作|剧情|爱情|科幻|喜剧|犯罪|动画|恐怖|奇幻|冒险|悬疑|战争|纪录|'
    r'葛优|成龙|刘德华|周星驰|李连杰|汤姆汉克斯|冯小刚|张艺谋|诺兰')


def masked(q):
    return FILTER.sub('', clean(q)) or '空'


def vector(row):
    return '[' + ','.join(format(x, '.9g') for x in row.tolist()) + ']'


def load_head():
    return torch.load(HERE / 'weights/qmean.pt', map_location='cpu', weights_only=True)


def encode_questions(encoder, questions):
    # Identical padding and BF16 compute shape in the CLI and in the evaluation.
    return torch.cat([encoder.embed([q])['qmean'] for q in questions])


def write_queries(path, items, features, head, search=None):
    probabilities = torch.cat([infer(row, head) for row in features.split(1)])
    if search is None:
        search = features - head['mu']
    with path.open('w', encoding='utf8', newline='') as f:
        w = csv.writer(f)
        for (i, question), x, probs in zip(items, search, probabilities, strict=True):
            w.writerow([i, question, vector(x),
                        json.dumps(dict(zip(LABELS, probs.tolist())))])


def prepare_live(items):
    if not all((OUT / f'qa4-kb-{name}').is_file() for name in ('forms.csv', 'center.pt')):
        raise SystemExit('请先运行 python -B nlq/knowledge_vectors.py 构建知识库。')
    center = torch.load(OUT / 'qa4-kb-center.pt', map_location='cpu', weights_only=True)
    encoder = Embedder()
    full = encode_questions(encoder, [q for _, q in items])
    short = encode_questions(encoder, [masked(q) for _, q in items])
    write_queries(OUT / 'qa4-kb-live.csv', items, full, load_head(), short-center)


def main():
    OUT.mkdir(exist_ok=True)
    items = [(i, q) for i, _, _, _, q in cases()]
    reserved = {clean(q) for _, q in items}
    bank = [r for r in corpus() if r[0] not in reserved]
    digest = hashlib.sha256(repr(bank).encode()).hexdigest()
    assert digest == json.loads((HERE / 'weights/model.json').read_text('utf8'))['sha256']
    assert len(bank) == 3455 and len(items) == 126
    head = load_head()
    encoder = Embedder()
    train, stats = encoder.batches([q for q, _ in bank])
    with (OUT / 'qa4-kb-bank.csv').open('w', encoding='utf8', newline='') as f:
        w = csv.writer(f)
        for j, ((q, label), row) in enumerate(zip(bank, train['qmean'], strict=True), 1):
            w.writerow([j, q, LABELS[label], vector(row-head['mu'])])
    test = encode_questions(encoder, [q for _, q in items])
    write_queries(OUT / 'qa4-kb-queries.csv', items, test, head)
    print(dict(bank=stats, questions=len(test), train_sha256=digest))
    forms = sorted({(masked(q), y) for q, y in bank})
    assert len(forms) == len(dict(forms)), 'Conflicting labels after removing filter values'
    short, _ = encoder.batches([q for q, _ in forms])
    center = short['qmean'].mean(0)
    torch.save(center, OUT / 'qa4-kb-center.pt')
    with (OUT / 'qa4-kb-forms.csv').open('w', encoding='utf8', newline='') as f:
        w = csv.writer(f)
        for j, ((q, label), row) in enumerate(zip(forms, short['qmean'], strict=True), 1):
            w.writerow([j, q, LABELS[label], vector(row-center)])
    queries = encode_questions(encoder, [masked(q) for _, q in items])
    write_queries(OUT / 'qa4-kb-short.csv', items, test, head, queries-center)
    print('Unique retrieval forms:', len(forms))


if __name__ == '__main__':
    main()
