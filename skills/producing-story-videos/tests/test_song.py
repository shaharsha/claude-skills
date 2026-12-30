"""A finished song as the soundtrack: sung lines sit at their song times, the song reaches the file as it is,
one-face parts go to Eleven Lipsync, and a designed title image slams in."""
import json, os, subprocess, sys
import numpy as np
import pytest
from PIL import Image
import audio, config, generate, lipsync, render, timeline
from conftest import tiny_cfg

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts"))
import song_lines  # noqa: E402


def ff(*a):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *a], check=True)


def pcm(path, sr=48000):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(sr), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32)


def song_cfg():
    d = tiny_cfg()
    d.update(soundtrack="audio/song.wav", music_cues=[], groups={}, lines=[
        {"id": "s-1", "who": "maya", "text": "שורה ראשונה", "at": [0.5, 1.4]},
        {"id": "s-2", "who": "ido", "text": "שורה שנייה", "at": [1.6, 2.9]}],
        shots=[{"id": "S01", "img": "p01", "dur": 1.51, "lines": ["s-1"]},
               {"id": "S02", "img": "p02", "dur": 1.49, "lines": ["s-2"]},
               {"id": "S03", "img": "black", "dur": 1.0}])
    return d


def load(tmp_path, d):
    (tmp_path / "episode.json").write_text(json.dumps(d, ensure_ascii=False))
    return config.load(str(tmp_path))


@pytest.fixture
def song(tmp_path):
    return load(tmp_path, song_cfg())


def test_sung_lines_sit_at_their_song_time(song):
    shots, total = timeline.build_timeline(song)             # no line audio needed
    assert shots[0]["placed"]["s-1"] == pytest.approx((0.5, 1.4))
    st, en = shots[1]["placed"]["s-2"]
    assert (shots[1]["start"] + st, shots[1]["start"] + en) == pytest.approx((1.6, 2.9))
    assert total == pytest.approx(4.0, abs=1 / 24)


def test_shots_do_not_drift_over_many_cuts(tmp_path):
    d = song_cfg()
    d["lines"] = []
    d["shots"] = [{"id": f"S{i:03}", "img": "black", "dur": 0.645} for i in range(100)]   # 15.48 frames each
    shots, total = timeline.build_timeline(load(tmp_path, d))
    assert abs(total - 64.5) <= 1 / 24
    assert all(abs(s["start"] - i * 0.645) <= 1 / 24 for i, s in enumerate(shots))


def test_silent_scale_does_not_stretch_a_song(tmp_path):
    d = song_cfg()
    d["timing"] = {"silent_scale": 1.5}
    assert timeline.build_timeline(load(tmp_path, d))[1] == pytest.approx(4.0, abs=1 / 24)


def test_a_line_that_starts_before_its_shot_is_an_error(tmp_path):
    d = song_cfg()
    d["lines"][1]["at"] = [1.2, 2.9]
    with pytest.raises(ValueError, match="s-2.*before.*S02"):
        timeline.build_timeline(load(tmp_path, d))


def test_sung_line_needs_a_fixed_shot_length_and_a_soundtrack(tmp_path):
    d = song_cfg()
    del d["shots"][0]["dur"]
    with pytest.raises(config.ConfigError, match="S01.*dur"):
        load(tmp_path, d)
    d = song_cfg()
    del d["soundtrack"]
    with pytest.raises(config.ConfigError, match="soundtrack"):
        load(tmp_path, d)


def test_sung_lines_are_never_voiced(song):
    assert generate.line_jobs(song) == []


def test_soundtrack_reaches_the_file_untouched(song, tmp_path):
    os.makedirs(tmp_path / "audio")
    ff("-f", "lavfi", "-i", "sine=frequency=440:duration=4", "-af", "volume='if(lt(t,2),0.05,0.8)':eval=frame", "-ar", "48000",
       "-ac", "2", "-c:a", "pcm_s16le", str(tmp_path / "audio" / "song.wav"))
    shots, total = timeline.build_timeline(song)
    out = pcm(audio.mix(song, shots, total, str(tmp_path / "build")))
    src = pcm(str(tmp_path / "audio" / "song.wav"))
    n = min(len(src), len(out))
    assert abs(len(out) / 48000 - total) < 0.01
    assert np.abs(src[:n] - out[:n]).max() < 1e-3             # the quiet half stays quiet: no loudnorm, no ducking


def test_soundtrack_length_mismatch_warns(song, tmp_path, capsys):
    os.makedirs(tmp_path / "audio")
    ff("-f", "lavfi", "-i", "sine=frequency=440:duration=6", str(tmp_path / "audio" / "song.wav"))
    shots, total = timeline.build_timeline(song)
    audio.mix(song, shots, total, str(tmp_path / "build"))
    assert "6.0" in capsys.readouterr().out


def test_song_lines_cuts_each_line_from_the_vocals(song, tmp_path):
    voc = str(tmp_path / "vocals.wav")
    ff("-f", "lavfi", "-i", "sine=frequency=440:duration=4", "-af", "volume='if(between(t,1.6,2.9),1,0)':eval=frame", voc)
    song_lines.cut(song, voc)
    a, b = pcm(song.line_audio("s-1")), pcm(song.line_audio("s-2"))
    assert len(a) / 48000 == pytest.approx(0.9, abs=0.05) and len(b) / 48000 == pytest.approx(1.3, abs=0.05)
    assert np.abs(a).max() < 0.01 < np.abs(b).max()


def test_one_face_shots_go_to_eleven(song, monkeypatch, capsys):
    song.data["lipsync"] = {"shots": ["S01", "S02"], "one_face": ["S01"], "faces": {"S02|0": [400, 500]}}
    shots, _ = timeline.build_timeline(song)
    for sid in ("S01", "S02"):
        s = {x["id"]: x for x in shots}[sid]
        os.makedirs(song.path("lipsync", "parts"), exist_ok=True)
        json.dump(lipsync.inputs(song, s), open(song.path("lipsync", "parts", f"{sid}_inputs.json"), "w"))
    calls = []
    monkeypatch.setattr(lipsync.subprocess, "run", lambda cmd, **k: calls.append(cmd))
    lipsync.run(song, shots)
    by = {os.path.basename(c[1]): json.load(open(c[c.index("--jobs") + 1])) for c in calls}
    assert [os.path.basename(j["out"]) for j in by["lipsync_eleven.py"]] == ["S01_0.mp4"]
    assert not by["lipsync_eleven.py"][0].get("face") and by["lipsync_fal.py"][0]["face"].startswith("400,500@")
    assert "no face point" not in capsys.readouterr().out


def test_one_face_does_not_make_older_projects_stale(tiny):
    tiny.data["lipsync"] = {"shots": ["S02"], "faces": {"S02|0": [1, 2]}}
    s2 = timeline.build_timeline(tiny, {"01-1": 1.0, "02-1": 1.5, "02-2": 1.2, "02-3": 0.8})[0][1]
    assert set(lipsync.manifest(tiny, s2)) == {"inputs", "faces"}


def test_image_overlay_slams_in(tmp_path):
    d = song_cfg()
    d["styles"]["title"] = {"kind": "image", "image": "title.png", "width": 540, "center": [0.5, 0.5], "anim": "slam"}
    d["shots"] = [{"id": "S01", "img": "black", "dur": 2.0, "overlays": [{"style": "title", "t0": 0.5, "t1": None}]}]
    d["lines"] = []
    Image.new("RGBA", (200, 100), (255, 0, 0, 255)).save(tmp_path / "title.png")
    ep = load(tmp_path, d)
    shots, _ = timeline.build_timeline(ep)
    render.render_shot((ep, shots[0], str(tmp_path / "b"), False))
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(tmp_path / "b" / "seg" / "S01.mp4"), "-vf", "scale=108:192", "-f",
                          "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
    f = np.frombuffer(raw, np.uint8).reshape(-1, 192, 108, 3)
    width = [int((f[i, 96, :, 0] > 60).sum()) for i in (5, 15, 40)]
    assert width[0] == 0 and width[1] > width[2] and width[2] == pytest.approx(54, abs=3)   # absent, oversized, settled


def test_a_new_title_image_rerenders_the_shot(tmp_path):
    d = song_cfg()
    d["styles"]["title"] = {"kind": "image", "image": "title.png", "width": 540, "center": [0.5, 0.5]}
    d["shots"][2]["overlays"] = [{"style": "title", "t0": 0, "t1": None}]
    Image.new("RGBA", (20, 10), (255, 0, 0, 255)).save(tmp_path / "title.png")
    ep = load(tmp_path, d)
    s3 = timeline.build_timeline(ep)[0][2]
    before = render.shot_key(ep, s3)
    Image.new("RGBA", (400, 300), (0, 255, 0, 255)).save(tmp_path / "title.png")
    assert render.shot_key(ep, s3) != before


def test_an_english_line_in_a_hebrew_video_keeps_its_punctuation(song):
    import textlayers as TL
    TL.configure(song)
    f = TL.font(song.font("bold"), 60)
    assert [TL.direction_of(s) for s in ("Go home!", "שלום!", "ה-tram נסע!", "11!")] == ["ltr", "rtl", "rtl", "rtl"]
    im = np.array(TL.text_layer(["Go home!"], f))[..., 3]
    TL.DIRECTION = "ltr"
    assert (im == np.array(TL.text_layer(["Go home!"], f))[..., 3]).all()
