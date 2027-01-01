"""Takes what inn3d.py baked into the app's asset catalog: python3 scripts/looks/inn3d_pack.py BAKED [name ...]   (needs numpy and ImageMagick)

The corners' dark goes into the colour as well, because SceneKit lets it shade the surroundings' light only. Colour and bumps are 768 across,
the measures 384, the light in wax and embers 256 to 384: about one texel to a pixel on a phone.
"""
import json, os, shutil, subprocess, sys
import numpy as np

CATALOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../apps/ios/MagicMobile/Assets.xcassets/Looks/Tavern")
SIZES = {"lantern": 768, "stub": 256}


def magick(*args, data=None): return subprocess.run(["magick", *args], input=data, stdout=subprocess.PIPE, check=True).stdout


def read(path):
    w, h = map(int, magick("identify", "-format", "%w %h", path).split())
    return np.frombuffer(magick(path, "-alpha", "off", "-depth", "8", "rgb:-"), np.uint8).reshape(h, w, 3).astype(float)


def contents(folder, body):
    with open(os.path.join(folder, "Contents.json"), "w") as f: json.dump({**body, "info": {"author": "xcode", "version": 1}}, f, indent=2)


def picture(name, pixels, size, quality):
    folder = os.path.join(CATALOG, name + ".imageset"); os.makedirs(folder, exist_ok=True)
    h, w = pixels.shape[:2]; file = os.path.join(folder, name + ".jpg")
    magick("-size", f"{w}x{h}", "-depth", "8", "rgb:-", "-resize", f"{size}x{size}", "-sampling-factor", "4:4:4", "-quality", str(quality), file, data=pixels.clip(0, 255).round().astype(np.uint8).tobytes())
    contents(folder, {"images": [{"filename": name + ".jpg", "idiom": "universal"}]})
    return os.path.getsize(file)


def main(baked, names):
    total = 0
    for name in names:
        size, made = SIZES.get(name, 768), "inn3d-" + name
        maps = {key: read(f"{baked}/T_{name}_{key}.png") for key in ("BC", "N", "ORM", "E")}
        shade = 0.25 + 0.75 * (maps["ORM"][..., :1] / 255) ** 0.9
        kb = [picture(made + "-bc", maps["BC"] * shade, size, 80), picture(made + "-n", maps["N"], size, 82), picture(made + "-orm", maps["ORM"], size // 2, 80), picture(made + "-e", maps["E"], min(size, 384 if name in ("hearth", "lantern") else 256), 84)]
        folder = os.path.join(CATALOG, made + ".dataset"); os.makedirs(folder, exist_ok=True)
        shutil.copy(f"{baked}/{name}.mesh", f"{folder}/{made}.mesh")
        contents(folder, {"data": [{"filename": made + ".mesh", "idiom": "universal"}]})
        kb.append(os.path.getsize(f"{folder}/{made}.mesh")); total += sum(kb)
        print(name, [k // 1024 for k in kb], "KB")
    print("together", round(total / 1e6, 2), "MB")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:] or ["candle1", "candle2", "candle3", "lantern", "mug", "hearth", "stub", "board"])
