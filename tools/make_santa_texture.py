"""Santa's suit for the "skin-ong-gia-noel" skin: Male_Adult_14's body texture (Rocketbox, MIT)
with the shirt and trousers dyed red, the belt and shoes black, the hands left as they are.
Writes assets/skins/santa_body.jpg. Run from the project root:
    python3 tools/make_santa_texture.py
The hat and beard are meshes added in scripts/humanoid_model.gd (look "Male_Adult_14:santa").
"""
import numpy as np
from PIL import Image

SOURCE = "assets/rocketbox/townsfolk/textures/Male_Adult_14_body.jpg"
OUT = "assets/skins/santa_body.jpg"
RED = np.array([0.78, 0.07, 0.07])


def main() -> None:
    image = np.asarray(Image.open(SOURCE).convert("RGB")).astype(np.float32) / 255.0
    height, width, _ = image.shape
    ys, xs = np.mgrid[0:height, 0:width]
    u, v = xs / width, ys / height
    lum = image @ np.array([0.299, 0.587, 0.114])
    hi, lo = image.max(axis=2), image.min(axis=2)
    sat = np.where(hi > 0, (hi - lo) / np.maximum(hi, 1e-6), 0)
    # The hands sit at the bottom corners; the shoes between them (UV layout of the Rocketbox body).
    hands = (v > 0.8) & ((u < 0.33) | (u > 0.67))
    shoes = (v > 0.72) & (u > 0.22) & (u < 0.78) & ~((u > 0.3) & (u < 0.7) & (v < 0.86))
    # The belt is the dark strip along the top of each trouser leg.
    belt = (v < 0.03) & ((u < 0.3) | (u > 0.7))
    cloth = ~hands & ~shoes & ~belt & (lum > 0.08)
    # Dyed red, keeping the folds: the cloth's own light and shade scale the red.
    shade = np.clip(lum / np.median(lum[cloth]), 0.35, 1.6)[..., None]
    out = image.copy()
    out[cloth] = np.clip(RED * shade[cloth] ** 1.1, 0, 1)
    out[belt | (shoes & (sat > 0.15))] = (image[belt | (shoes & (sat > 0.15))] * 0.25)
    Image.fromarray((out * 255).astype(np.uint8)).save(OUT, quality=90)
    print("saved", OUT)


if __name__ == "__main__":
    main()
