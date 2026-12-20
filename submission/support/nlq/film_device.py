"""Device selection for FilmDB's PyTorch workloads."""
import os

import torch


def select_device(requested=None):
    name = (requested or os.getenv("FILMDB_DEVICE", "auto")).strip().lower()
    if name == "cpu":
        return name
    if name in ("auto", "cuda") and torch.cuda.is_available():
        return "cuda"
    if name in ("auto", "mps") and torch.backends.mps.is_available():
        return "mps"
    if name == "auto":
        return "cpu"
    raise ValueError(f"Unsupported or unavailable device {name!r}. Try FILMDB_DEVICE=cpu.")


def synchronize(device):
    if device == "cuda":
        torch.cuda.synchronize()
    elif device == "mps":
        torch.mps.synchronize()


if __name__ == "__main__":
    print(select_device())
