#!/usr/bin/env python3
"""Cut one finished take into consecutive lines, so a long speech shows as short, readable subtitles.

Generate a long speech as one line (one take keeps one performance), then list its parts in episode.json as
separate lines whose texts, joined, are the take's words. This script finds the last word of each part with
ElevenLabs forced alignment and cuts at the quietest point of the pause after it. The take is kept exactly as it
was heard; the source file is left untouched. Put the part ids in the shot instead of the source id.

  ELEVENLABS_API_KEY=... python3 split_line.py PROJECT SOURCE_ID PART_ID PART_ID [...]
  e.g. python3 split_line.py ~/videos/our-story 04-2 04-2a 04-2b 04-2c

Writes the parts to the project's lines folder (paths.lines) and the cut times to <lines>/_split/<SOURCE_ID>.json.
"""
import json
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "engine"))
sys.path.insert(0, os.path.join(HERE, "..", "..", "elevenlabs-tts", "scripts"))

SR, FADE = 44100, 0.008


def pcm(path):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", path, "-f", "s16le", "-ac", "1", "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.int16).astype(np.float32) / 32768


def quietest(x, lo, hi, win=0.010, hop=0.0025):
    """Center of the quietest 10 ms window between lo and hi seconds."""
    best, at, t = None, (lo + hi) / 2, lo
    while t + win <= hi:
        a, b = int(t * SR), int((t + win) * SR)
        e = float(np.sqrt(np.mean(x[a:b] ** 2))) if b > a else 1.0
        if best is None or e < best:
            best, at = e, t + win / 2
        t += hop
    return at


def cut_points(words, counts, x):
    """[0, cut1, ..., duration]: each cut sits in the quietest spot between a part's last word and the next one's
    first. `words` are the aligner's words (dicts with start/end); `counts` is the word count of each part."""
    if len(words) != sum(counts):
        raise ValueError(f"alignment has {len(words)} words, the parts have {sum(counts)}")
    dur = len(x) / SR
    cuts, k = [0.0], 0
    for n in counts[:-1]:
        k += n
        end, start = words[k - 1]["end"], words[k]["start"]
        cuts.append(quietest(x, max(0.0, min(end, start) - 0.03), min(dur, max(end, start) + 0.03)))
    return cuts + [dur]


def main():
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    import config  # noqa: E402
    from align_narration import align, strip_tags  # noqa: E402
    from generate import pron  # noqa: E402
    root, src_id, parts = sys.argv[1], sys.argv[2], sys.argv[3:]
    ep = config.load(root)
    key = os.environ.get("ELEVENLABS_API_KEY") or sys.exit("set ELEVENLABS_API_KEY first")
    text = {l["id"]: l["text"] for l in ep.data["lines"]}
    missing = [p for p in parts if p not in text]
    if missing:
        sys.exit(f"add these lines to episode.json first: {missing}")
    spoken = [strip_tags(pron(ep, text[p])) for p in parts]
    src = ep.line_audio(src_id)
    res = align(src, " ".join(spoken), key)
    words = [w for w in res.get("words", []) if w.get("text", "").strip()]
    x = pcm(src)
    try:
        cuts = cut_points(words, [len(s.split()) for s in spoken], x)
    except ValueError as e:
        sys.exit(f"{e}: {[w['text'] for w in words]}")
    os.makedirs(ep.path("lines", "_split"), exist_ok=True)
    json.dump({"source": src_id, "parts": parts, "cuts": cuts, "loss": res.get("loss"), "words": words},
              open(ep.path("lines", "_split", f"{src_id}.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"{src_id}: {cuts[-1]:.2f}s, alignment loss {res.get('loss')}")
    for i, p in enumerate(parts):
        a, b = cuts[i], cuts[i + 1]
        af = (f"atrim=start={a:.4f}:end={b:.4f},asetpts=PTS-STARTPTS,"
              f"afade=t=in:d={FADE},afade=t=out:st={b - a - FADE:.4f}:d={FADE}")
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", src, "-af", af, "-ar", str(SR), "-b:a", "160k",
                        ep.line_audio(p)], check=True)
        print(f"  {p}: {a:6.2f} - {b:6.2f}  {spoken[i]}")


if __name__ == "__main__":
    main()
