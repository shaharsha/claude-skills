#!/usr/bin/env python3
"""Review sheets for many clips at once: one row per clip, six frames across it, plus a hard-cut scan.

  python3 review_clips.py PROJECT [--name batch] [shot ids or take names ...]
  e.g. python3 review_clips.py ~/videos/our-story --name retakes S05_t1 S05_t2 S12

Default: every clip in the project's clips folder (paths.clips, video/omni), takes excluded, 8 rows per sheet.
Writes <project>/review/clips/<name>_NN.jpg and prints the clips that contain a scene cut (scene score > 0.3):
read those frames before using the clip.
"""
import glob
import os
import re
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "engine"))
ROWS, COLS, TW = 8, 6, 150


def dur(p):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", p],
                         capture_output=True, text=True).stdout.strip()
    return float(out or 0)


def frame(p, t, d):
    f = os.path.join(d, "f.png")
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-ss", f"{t:.2f}", "-i", p, "-frames:v", "1",
                    "-vf", f"scale={TW}:-2", f], check=True)
    return Image.open(f).copy()


def cuts(p):
    log = subprocess.run(["ffmpeg", "-nostdin", "-i", p, "-vf", "select='gt(scene,0.3)',showinfo", "-an", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    return [float(x) for x in re.findall(r"pts_time:([\d.]+)", log)]


def sample_times(length, cols=COLS):
    """cols times spread over the clip, from 4% to 96% of it, never past its last frame."""
    return [min(length * (0.04 + 0.92 * k / (cols - 1)), max(0.0, length - 0.05)) for k in range(cols)]


def font(size):
    for f in ("/System/Library/Fonts/Helvetica.ttc", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def parse_args(args):
    """(sheet name, clip ids): --name NAME may come anywhere after the project."""
    args, name = list(args), "sheet"
    if "--name" in args:
        i = args.index("--name")
        name = args[i + 1]
        del args[i:i + 2]
    return name, args


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)
    import config
    ep = config.load(args.pop(0))
    name, args = parse_args(args)
    clips, out_dir = ep.path("clips"), os.path.join(ep.root, "review", "clips")
    ids = args or sorted(os.path.basename(p)[:-4] for p in glob.glob(os.path.join(clips, "*.mp4"))
                         if not re.search(r"_t\d+$", os.path.basename(p)[:-4]))
    os.makedirs(out_dir, exist_ok=True)
    fnt, flagged = font(20), []
    with tempfile.TemporaryDirectory() as d:
        for n in range(0, len(ids), ROWS):
            batch = ids[n:n + ROWS]
            th = frame(os.path.join(clips, f"{batch[0]}.mp4"), 0.1, d).height  # vertical or landscape
            sheet = Image.new("RGB", (90 + COLS * (TW + 4), len(batch) * (th + 4)), (20, 20, 20))
            dr = ImageDraw.Draw(sheet)
            for r, sid in enumerate(batch):
                p = os.path.join(clips, f"{sid}.mp4")
                L, c = dur(p), cuts(p)
                if c:
                    flagged.append((sid, c))
                dr.text((4, r * (th + 4) + 6), f"{sid}\n{L:.1f}s" + ("\nCUT" if c else ""), font=fnt,
                        fill=(255, 220, 0) if c else (230, 230, 230))
                for k, t in enumerate(sample_times(L)):
                    sheet.paste(frame(p, t, d), (90 + k * (TW + 4), r * (th + 4)))
            out = os.path.join(out_dir, f"{name}_{n // ROWS:02d}.jpg")
            sheet.save(out, quality=85)
            print(out, " ".join(batch))
    for sid, c in flagged:
        print(f"CUT {sid}: {', '.join(f'{x:.2f}s' for x in c)}")


if __name__ == "__main__":
    main()
