#!/usr/bin/env python3
"""Train the float MLP 196 -> 64 (ReLU) -> 10 on 14x14 average-pooled MNIST.

Fixed seeds and single-threaded deterministic CPU execution.
Writes ml/out/float_model.npz (weights as float32 arrays).
"""
import argparse
import os
import random

import numpy as np
import torch
import torch.nn as nn

import mnist

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
SEED = 20261204


class MLP(nn.Module):
    def __init__(self):
        super().__init__()
        self.fc1 = nn.Linear(196, 64)
        self.fc2 = nn.Linear(64, 10)

    def forward(self, x):
        return self.fc2(torch.relu(self.fc1(x)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=20)
    ap.add_argument("--batch", type=int, default=128)
    ap.add_argument("--lr", type=float, default=1e-3)
    args = ap.parse_args()

    random.seed(SEED)
    np.random.seed(SEED)
    torch.manual_seed(SEED)
    torch.set_num_threads(1)
    torch.use_deterministic_algorithms(True)

    xtr_img, ytr = mnist.load("train")
    xte_img, yte = mnist.load("test")
    xtr = torch.from_numpy(mnist.input_float(xtr_img))
    ytr_t = torch.from_numpy(ytr.astype(np.int64))
    xte = torch.from_numpy(mnist.input_float(xte_img))
    yte_t = torch.from_numpy(yte.astype(np.int64))

    model = MLP()
    opt = torch.optim.Adam(model.parameters(), lr=args.lr)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs)
    loss_fn = nn.CrossEntropyLoss()
    gen = torch.Generator().manual_seed(SEED)

    n = xtr.shape[0]
    for epoch in range(args.epochs):
        model.train()
        perm = torch.randperm(n, generator=gen)
        total = 0.0
        for i in range(0, n, args.batch):
            idx = perm[i:i + args.batch]
            opt.zero_grad()
            loss = loss_fn(model(xtr[idx]), ytr_t[idx])
            loss.backward()
            opt.step()
            total += loss.item() * len(idx)
        sched.step()
        model.eval()
        with torch.no_grad():
            acc = (model(xte).argmax(1) == yte_t).float().mean().item()
        print(f"epoch {epoch + 1:2d}  loss {total / n:.4f}  test acc {100 * acc:.2f}%")

    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, "float_model.npz")
    np.savez(path,
             w1=model.fc1.weight.detach().numpy().astype(np.float32),
             b1=model.fc1.bias.detach().numpy().astype(np.float32),
             w2=model.fc2.weight.detach().numpy().astype(np.float32),
             b2=model.fc2.bias.detach().numpy().astype(np.float32),
             seed=SEED, epochs=args.epochs)
    print(f"wrote {path}")


if __name__ == "__main__":
    main()
