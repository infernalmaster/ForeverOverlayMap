# /// script
# dependencies = ["pillow", "numpy"]
# ///
"""The picture the sea goes out by beyond the edge of a continent's data: overlay_sea.py <addon>/Art/sea.png"""
import sys
import numpy as np
from PIL import Image
v, u = np.mgrid[0:64, 0:64] / 63.; t = np.clip(1 - np.hypot(u, v), 0, 1); a = t * t * (3 - 2 * t)
im = np.full((64, 64, 4), 255, "u1"); im[..., 3] = (a * 255).round(); Image.fromarray(im).save(sys.argv[1])
