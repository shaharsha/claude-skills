import json, os, subprocess, sys
import pytest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts"))
import change_voice as CV  # noqa: E402

LINES = [{"text": "The rain is late, the tram is slow", "start": 0.0, "end": 1.0},
         {"text": "עוד לילה אחד", "start": 1.0, "end": 2.0}]


def test_score_counts_words_per_line():
    assert CV.score(LINES, "the rain is late the ham is slow עוד לילה אחד".split()) == [(7, 8), (3, 3)]
    assert CV.score(LINES, []) == [(0, 8), (0, 3)]


def test_score_ignores_case_punctuation_and_niqqud():
    assert CV.score([{"text": "עוֹד לַיְלָה, אחד!", "start": 0, "end": 1}], ["עוד", "לילה", "אחד"]) == [(3, 3)]


def test_best_take_per_line_prefers_the_overall_winner_on_a_tie():
    scores = {"t1": [(7, 8), (1, 3)], "t2": [(7, 8), (3, 3)], "t3": [(8, 8), (0, 3)]}
    assert CV.pick(scores) == ["t3", "t2"]
    assert CV.pick({"a": [(5, 5), (2, 5)], "b": [(5, 5), (5, 5)]}) == ["b", "b"]


def tone(path, expr, sec=2):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", f"sine=frequency=300:duration={sec}", "-af",
                    f"volume='{expr}':eval=frame", str(path)], check=True)


def level(path, a, b):
    r = subprocess.run(["ffmpeg", "-nostdin", "-ss", str(a), "-t", str(b - a), "-i", str(path), "-af", "volumedetect", "-f", "null",
                        "-"], capture_output=True, text=True).stderr
    return float(r.split("mean_volume:")[1].split("dB")[0])


def test_compose_takes_each_line_from_its_take_at_the_originals_level(tmp_path):
    src, a, b, out = (tmp_path / n for n in ("src.wav", "a.wav", "b.wav", "out.wav"))
    tone(src, "if(lt(t,1),0.5,0.1)")
    tone(a, "if(lt(t,1),1.5,0)")          # take a: silent in line 2
    tone(b, "if(lt(t,1),0,1.5)")          # take b: silent in line 1
    lines = [dict(LINES[0], end=.95), dict(LINES[1], start=1.1)]   # clear of the switch, which ffmpeg places ~20 ms late
    CV.compose(str(src), {"a": str(a), "b": str(b)}, ["a", "b"], lines, str(out))
    assert level(out, .2, .8) == pytest.approx(level(src, .2, .8), abs=1)
    assert level(out, 1.2, 1.8) == pytest.approx(level(src, 1.2, 1.8), abs=1)
    d = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(out)],
                             capture_output=True, text=True).stdout)
    assert d == pytest.approx(2.0, abs=.02)
