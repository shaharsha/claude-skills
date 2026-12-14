import os, sys

import numpy as np
import pytest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts"))
import lipsync_points as LP  # noqa: E402
import review_clips as RC  # noqa: E402
import split_line as SL  # noqa: E402


def test_cut_falls_in_the_silent_gap_between_parts():
    sr = SL.SR
    x = np.concatenate([np.ones(sr) * .5, np.zeros(int(sr * .3)), np.ones(sr) * .5])  # 1 s speech, 0.3 s silence, 1 s speech
    words = [{"start": 0.1, "end": 0.95}, {"start": 1.35, "end": 2.2}]
    cuts = SL.cut_points(words, [1, 1], x)
    assert cuts[0] == 0 and abs(cuts[-1] - 2.3) < 1e-6 and 1.0 <= cuts[1] <= 1.3


def test_word_count_mismatch_is_refused():
    with pytest.raises(ValueError):
        SL.cut_points([{"start": 0, "end": 1}], [1, 1], np.zeros(SL.SR))


def test_sample_times_stay_inside_the_clip():
    t = RC.sample_times(4.0)
    assert len(t) == RC.COLS and t[0] > 0 and t[-1] <= 3.95 and t == sorted(t)
    assert all(v >= 0 for v in RC.sample_times(0.02))


def test_box_center_in_pixels():
    assert LP.box_to_point([100, 200, 300, 400], 720, 1280) == [216, 256]
    assert LP.box_to_point(None, 720, 1280) is None and LP.box_to_point("error x", 720, 1280) is None


def test_speaker_description_order():
    data = {"characters": {"maya": {"outfit": "a red jacket"}, "ido": {"look": "the tall man with curly hair"}},
            "lipsync": {"look": {"S05|maya": "the woman on the LEFT", "noa": "the girl in the yellow dress"}}}
    assert LP.describe(data, "S05", "maya") == "the woman on the LEFT"
    assert LP.describe(data, "S06", "maya") == "the person wearing a red jacket"
    assert LP.describe(data, "S06", "ido") == "the tall man with curly hair"
    assert LP.describe(data, "S06", "noa") == "the girl in the yellow dress"


def test_review_clips_reads_name_anywhere():
    assert RC.parse_args(["S05", "--name", "b1", "S06"]) == ("b1", ["S05", "S06"])
    assert RC.parse_args([]) == ("sheet", [])


def test_write_faces_merges_into_the_current_file_and_keeps_indent(tmp_path):
    import json
    p = tmp_path / "episode.json"
    p.write_text(json.dumps({"title": "x", "lipsync": {"faces": {"S01|0": [1, 2]}}}, indent=2))
    data = json.loads(p.read_text())
    data["title"] = "edited by someone else"           # a change made while the Gemini calls ran
    p.write_text(json.dumps(data, indent=2))
    LP.write_faces(str(p), {"S02|0": [3, 4]})
    out = p.read_text()
    assert json.loads(out) == {"title": "edited by someone else", "lipsync": {"faces": {"S01|0": [1, 2], "S02|0": [3, 4]}}}
    assert '\n  "title"' in out and not (tmp_path / "episode.json.tmp").exists()
