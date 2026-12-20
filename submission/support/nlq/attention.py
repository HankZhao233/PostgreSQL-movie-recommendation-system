"""Reproduce the attention and class probabilities used in the Task 4 figures."""
import json
from pathlib import Path

import torch

from model import HOME, LABELS, SEEDS, Net, clean, encode, fname

QUESTIONS = ["中国电影有哪些", "中国电影有多少部"]


@torch.inference_mode()
def measure():
    vocab = json.loads((HOME / "weights/model.json").read_text(encoding="utf8"))["vocab"]
    tokens = encode(QUESTIONS, vocab, "cpu")
    assert not tokens.eq(2).any()
    predictions = []
    for seed in SEEDS:
        net = Net(len(vocab) + 3, "pos")
        net.load_state_dict(torch.load(fname("pos", seed), map_location="cpu", weights_only=True))
        net.eval()
        predictions.append(net(tokens).softmax(-1))
        if seed != 17:
            continue
        # Capture the second block's Q/K/V before the heads are combined.
        captured = {}
        def capture(module, inputs, output):
            captured["qkv"] = output
        handle = net.b.qkv.register_forward_hook(capture)
        logits = net(tokens)
        handle.remove()
        b, n = tokens.shape
        q, k, v = captured["qkv"].reshape(b, n, 3, 4, 12).permute(2, 0, 3, 1, 4)
        mask = tokens.eq(0)
        scores = (q @ k.transpose(-2, -1)) / 12**0.5
        weights = scores.masked_fill(mask[:, None, None, :], -1e8).softmax(-1)
        # Reconstruct the block output and check it against the actual prediction.
        x = net.a(net.emb(tokens) + net.pos, mask)
        x = x + net.b.out((weights @ v).transpose(1, 2).reshape(b, n, 48))
        torch.testing.assert_close(net.head((x + net.b.ff(x))[:, 0]), logits)
        torch.testing.assert_close(weights.sum(-1), torch.ones_like(weights[..., 0]))
        assert not weights.masked_select(mask[:, None, None, :]).any()
    avg = torch.stack(predictions).mean(0)
    rows = []
    for i, question in enumerate(QUESTIONS):
        labels = ["CLS", *clean(question)]
        rows.append(dict(question=question, tokens=labels,
                         attention=weights[i, :, 0, :len(labels)].tolist(),
                         probabilities=dict(zip(LABELS, avg[i].tolist()))))
    return dict(architecture="pos", layer=2, query="CLS", seed=17,
                ensemble_seeds=SEEDS, examples=rows)


if __name__ == "__main__":
    dest = Path(__file__).resolve().parents[1] / "out" / "qa4-attention.json"
    dest.parent.mkdir(exist_ok=True)
    dest.write_text(json.dumps(measure(), ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    print(dest)
