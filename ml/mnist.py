"""MNIST loading and the fixed input pipeline (pooling and input quantisation).

Downloads MNIST once through torchvision into ml/data/, then reads the raw
IDX files with NumPy, so evaluation does not need torch.
"""
import gzip
import os

import numpy as np

DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
RAW_DIR = os.path.join(DATA_DIR, "MNIST", "raw")

FILES = {
    "train": ("train-images-idx3-ubyte", "train-labels-idx1-ubyte"),
    "test": ("t10k-images-idx3-ubyte", "t10k-labels-idx1-ubyte"),
}


def ensure_downloaded():
    if all(os.path.exists(os.path.join(RAW_DIR, f)) or os.path.exists(os.path.join(RAW_DIR, f + ".gz"))
           for pair in FILES.values() for f in pair):
        return
    import torchvision  # only needed for the download
    torchvision.datasets.MNIST(DATA_DIR, train=True, download=True)
    torchvision.datasets.MNIST(DATA_DIR, train=False, download=True)


def _read_idx(name):
    path = os.path.join(RAW_DIR, name)
    if os.path.exists(path):
        with open(path, "rb") as f:
            data = f.read()
    else:
        with gzip.open(path + ".gz", "rb") as f:
            data = f.read()
    magic = int.from_bytes(data[0:4], "big")
    ndim = magic & 0xFF
    dims = [int.from_bytes(data[4 + 4 * i:8 + 4 * i], "big") for i in range(ndim)]
    return np.frombuffer(data, dtype=np.uint8, offset=4 + 4 * ndim).reshape(dims)


def load(split):
    """Return (images uint8 [N,28,28], labels uint8 [N])."""
    ensure_downloaded()
    img_name, lbl_name = FILES[split]
    return _read_idx(img_name), _read_idx(lbl_name)


def pool_sums(images):
    """2x2 sum pooling 28x28 -> 14x14, flattened row-major. int64 in 0..1020."""
    x = images.astype(np.int64).reshape(-1, 14, 2, 14, 2)
    return x.sum(axis=(2, 4)).reshape(-1, 196)


def input_float(images):
    """Float model input: 2x2 average pooled pixels in [0, 1]."""
    return (pool_sums(images) / 1020.0).astype(np.float32)


def input_q(images):
    """Integer model input: round(avg_pixel / 255 * 127) in 0..127, computed
    with integers only: (127 * sum + 510) // 1020."""
    q = (127 * pool_sums(images) + 510) // 1020
    assert q.min() >= 0 and q.max() <= 127
    return q
