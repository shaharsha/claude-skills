#!/usr/bin/env python3
"""Cut every sung line (a line with "at": [start, end] in song seconds) out of a vocals-only track, for lip-sync.

  python3 song_lines.py PROJECT vocals.wav

Give it the separated vocals, never the full song: drums and other voices in the audio move the mouth. It writes
one file per line to the project's lines folder (paths.lines), where `episode.py PROJECT lipsync prep` reads them.
The build itself plays the soundtrack, not these files. Run it again after changing a line's "at" or the vocals.
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "engine"))
import config  # noqa: E402


def cut(ep, vocals):
    sung = [l for l in ep.lines.values() if l.get("at")]
    os.makedirs(ep.path("lines"), exist_ok=True)
    for l in sung:
        a, b = l["at"]
        subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", "-ss", f"{a:.4f}", "-t", f"{b - a:.4f}",
                        "-i", vocals, "-map", "0:a:0", "-ac", "1", "-b:a", "192k", ep.line_audio(l["id"])], check=True)
    return [l["id"] for l in sung]


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    done = cut(config.load(sys.argv[1]), sys.argv[2])
    print(f"{len(done)} sung line(s) cut from {sys.argv[2]}")
