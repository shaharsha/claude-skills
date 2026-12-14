#!/usr/bin/env python3
"""Lip-sync face points without clicking: Gemini boxes the speaker's face on each part's middle frame.

Run after `episode.py PROJECT lipsync prep`. For every part that needs a point, it asks Gemini for the face of the
speaker, described by what they look like, and writes the box center into episode.json `lipsync.faces`. Then it
draws every point on <project>/review/lipsync_points_N.jpg: read those sheets and fix any wrong point by hand
before `lipsync run`. A drawn face that Gemini can't find is listed: pick that one by eye.

  GEMINI_API_KEY=... python3 lipsync_points.py PROJECT [shot ids ...] [--force] [--model gemini-3.8-flash]

How a speaker is described, first match wins:
  1. episode.json lipsync.look["<shot>|<speaker>"]   for one shot, e.g. "the taller man on the LEFT"
  2. lipsync.look["<speaker>"]                       for the whole video
  3. the character's "look", else "the person wearing <outfit>"
Describe people by what they wear and where they stand, never by name: the model doesn't know who "Dana" is.
"""
import base64
import glob
import json
import os
import re
import sys
import urllib.request

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "engine"))
API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
PROMPT = ("Find the face of {who} in this frame. Return only JSON: {{\"box_2d\": [ymin, xmin, ymax, xmax]}} with "
          "coordinates normalized to 0-1000, boxing that one person's face (forehead to chin). If that person's face "
          "is not visible, return {{\"box_2d\": null}}.")


def describe(data, shot, speaker):
    L = data.get("lipsync", {}).get("look", {})
    if f"{shot}|{speaker}" in L:
        return L[f"{shot}|{speaker}"]
    if speaker in L:
        return L[speaker]
    c = data.get("characters", {}).get(speaker, {})
    if c.get("look"):
        return c["look"]
    return f"the person wearing {c['outfit']}" if c.get("outfit") else speaker


def box_to_point(box, w, h):
    """Gemini's [ymin, xmin, ymax, xmax] on a 0-1000 grid -> the box center in pixels, or None."""
    if not (isinstance(box, list) and len(box) == 4):
        return None
    y0, x0, y1, x1 = box
    return [round((x0 + x1) / 2 / 1000 * w), round((y0 + y1) / 2 / 1000 * h)]


def write_faces(path, found):
    """Merge new points into episode.json as it is NOW (re-read after the Gemini calls, so edits made meanwhile
    survive), keep its indent, and replace the file in one step."""
    raw = open(path, encoding="utf-8").read()
    data = json.loads(raw)
    data.setdefault("lipsync", {}).setdefault("faces", {}).update(found)
    m = re.search(r"\n( +)\"", raw)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=len(m.group(1)) if m else None)
    os.replace(tmp, path)


def ask(png, who, key, model):
    body = {"contents": [{"parts": [{"inline_data": {"mime_type": "image/png",
                                                     "data": base64.b64encode(open(png, "rb").read()).decode()}},
                                    {"text": PROMPT.format(who=who)}]}]}
    req = urllib.request.Request(API.format(model=model), data=json.dumps(body).encode(),
                                 headers={"x-goog-api-key": key, "Content-Type": "application/json"})
    js = json.loads(urllib.request.urlopen(req, timeout=120).read())
    text = "".join(p.get("text", "") for p in js["candidates"][0]["content"]["parts"])
    m = re.search(r"\{.*\}", text, re.S)
    return json.loads(m.group(0)).get("box_2d") if m else None


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)
    import config
    from concurrent.futures import ThreadPoolExecutor
    root = args.pop(0)
    model = args[args.index("--model") + 1] if "--model" in args else "gemini-3.8-flash"
    force = "--force" in args
    want = [a for a in args if not a.startswith("--") and a != model]
    key = os.environ.get("GEMINI_API_KEY") or os.environ.get("GEMINI_IMAGE_API_KEY") or sys.exit("set GEMINI_API_KEY first")
    ep = config.load(root)
    path = os.path.join(ep.root, "episode.json")
    data = json.load(open(path, encoding="utf-8"))
    faces = data.setdefault("lipsync", {}).setdefault("faces", {})
    parts_dir, jobs, kept = ep.path("lipsync", "parts"), [], []
    for pf in sorted(glob.glob(os.path.join(parts_dir, "*_plan.json"))):
        plan = json.load(open(pf))
        sid = plan["id"]
        if want and sid not in want:
            continue
        for p in plan["parts"]:
            k = f"{sid}|{p['k']}"
            png = os.path.join(parts_dir, f"{sid}_{p['k']}_mid.png")
            if p["skip"]:
                continue
            if k in faces and not force:
                kept.append(k)
                continue
            if not os.path.exists(png):
                print(f"  {k}: no middle frame {png}; run `episode.py PROJECT lipsync prep {sid}` first")
                continue
            jobs.append((k, png, describe(data, sid, p["speaker"]), p["speaker"]))
    if kept:
        print(f"  {len(kept)} part(s) already have a point and were not checked again. After a new take or a "
              f"new prep of a shot, pass its id with --force: {', '.join(kept[:8])}{' ...' if len(kept) > 8 else ''}")

    def one(j):
        try:
            return j[0], ask(j[1], j[2], key, model)
        except Exception as e:  # noqa: BLE001  - one bad call must not lose the others
            return j[0], f"error {e}"

    with ThreadPoolExecutor(6) as ex:
        boxes = dict(ex.map(one, jobs))
    from review_clips import font
    tiles, fnt = [], font(28)
    for k, png, who, speaker in jobs:
        im = Image.open(png).convert("RGB")
        pt = box_to_point(boxes.get(k), *im.size)
        if not pt:
            print(f"  {k} ({who}): no face found ({boxes.get(k)}): pick it by eye on {png}")
            continue
        faces[k] = pt
        d = ImageDraw.Draw(im)
        y0, x0, y1, x1 = boxes[k]
        W, H = im.size
        d.rectangle([x0 / 1000 * W, y0 / 1000 * H, x1 / 1000 * W, y1 / 1000 * H], outline=(255, 0, 0), width=5)
        d.ellipse([pt[0] - 9, pt[1] - 9, pt[0] + 9, pt[1] + 9], fill=(255, 0, 0))
        d.text((10, 10), f"{k} {speaker}", font=fnt, fill=(255, 255, 0))
        tiles.append(im.resize((240, round(240 * H / W))))
    found = {j[0]: faces[j[0]] for j in jobs if j[0] in faces}
    write_faces(path, found)
    print(f"{len(found)}/{len(jobs)} face points written to episode.json lipsync.faces")
    os.makedirs(os.path.join(ep.root, "review"), exist_ok=True)
    for n in range(0, len(tiles), 24):
        part = tiles[n:n + 24]
        th = max(t.height for t in part)
        sheet = Image.new("RGB", (6 * 244, ((len(part) + 5) // 6) * (th + 4)), (20, 20, 20))
        for i, t in enumerate(part):
            sheet.paste(t, ((i % 6) * 244, (i // 6) * (th + 4)))
        out = os.path.join(ep.root, "review", f"lipsync_points_{n // 24}.jpg")
        sheet.save(out, quality=85)
        print(out)


if __name__ == "__main__":
    main()
