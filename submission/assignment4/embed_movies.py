import argparse
import csv
import hashlib
import json
from pathlib import Path

import torch
import torch.nn.functional as F
from transformers import AutoModel, AutoTokenizer

MODEL = "sentence-transformers/all-mpnet-base-v2"
REVISION = "e8c3b32edf5434bc2275fc9bab85f82640a19130"
tokenizer = AutoTokenizer.from_pretrained(MODEL, revision=REVISION)
model = AutoModel.from_pretrained(MODEL, revision=REVISION).eval()
capacity = 384 - tokenizer.num_special_tokens_to_add(pair=False)


@torch.inference_mode()
def embed_plot(text):
    ids = tokenizer.encode(text.strip(), add_special_tokens=False,
                           truncation=False, verbose=False)
    if not ids:
        raise ValueError("Empty plot")
    chunks = [ids[i:i + capacity] for i in range(0, len(ids), capacity)]
    total = torch.zeros(model.config.hidden_size, dtype=torch.float32)
    for start in range(0, len(chunks), 16):
        group = chunks[start:start + 16]
        parts = [{"input_ids": tokenizer.build_inputs_with_special_tokens(chunk)}
                 for chunk in group]
        batch = tokenizer.pad(parts, padding=True, return_tensors="pt")
        hidden = model(**batch).last_hidden_state
        mask = batch["attention_mask"].unsqueeze(-1)
        pooled = (hidden * mask).sum(dim=1) / mask.sum(dim=1)
        unit = F.normalize(pooled, p=2, dim=1)
        weights = torch.tensor([len(chunk) for chunk in group])
        total += (unit * weights[:, None]).sum(dim=0)
    size = total.norm()
    if not torch.isfinite(size) or size.item() <= 1e-12:
        raise ValueError("Invalid plot vector")
    return (total / size).tolist()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, default=Path(__file__).with_name("kaggle_plots.csv"))
    parser.add_argument("--output", type=Path, default=Path("movie_vectors_mpnet768.csv"))
    args = parser.parse_args()
    output = args.output
    partial = output.with_suffix(".partial")
    with args.input.open(encoding="utf-8-sig", newline="") as src, \
         partial.open("w", encoding="utf-8", newline="") as dest:
        writer = csv.writer(dest)
        writer.writerow(["movieid", "plot_md5", "embedding"])
        for n, row in enumerate(csv.DictReader(src), start=1):
            text = row["plot_summary"]
            digest = hashlib.md5(text.encode("utf-8")).hexdigest()
            writer.writerow([row["movieid"], digest, json.dumps(embed_plot(text))])
            if n % 250 == 0:
                print(f"{n} movies encoded", flush=True)
    partial.replace(output)
