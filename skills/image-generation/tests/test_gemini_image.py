import base64, http.server, json, os, shutil, subprocess, threading
import pytest

PNG_B64 = "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEklEQVR4nGP8z4AdMOEQH6QSAM1BAQ/oQeJvAAAAAElFTkSuQmCC"  # an 8x8 red PNG
SVG_B64 = base64.b64encode(b'<svg xmlns="http://www.w3.org/2000/svg"><text>x</text></svg>').decode()
pytestmark = pytest.mark.skipif(not all(shutil.which(x) for x in ("bash", "curl", "jq")),
                                reason="gemini-image.sh needs bash, curl and jq")
SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "gemini-image.sh")


@pytest.fixture
def fake_api():
    got = {"parts": [{"inlineData": {"mimeType": "image/png", "data": PNG_B64}}]}

    class H(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            got["path"] = self.path
            got["body"] = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            out = json.dumps({"candidates": [{"content": {"parts": got["parts"]}}],
                              "usageMetadata": {"promptTokenCount": 10, "candidatesTokenCount": 1120,
                                                "candidatesTokensDetails": [{"modality": "IMAGE", "tokenCount": 1120}],
                                                "thoughtsTokenCount": 400}}).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)

        def log_message(self, *a):
            pass

    srv = http.server.HTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    yield f"http://127.0.0.1:{srv.server_port}", got
    srv.shutdown()


def run(base, tmp_path, *args, prompt="a red square"):
    env = dict(os.environ, GEMINI_IMAGE_API_KEY="dummy", GEMINI_IMAGE_API_BASE=base)
    cmd = ["bash", SCRIPT, "--output", str(tmp_path / "o.png"), *args]
    if prompt is not None:
        cmd += ["--prompt", prompt]
    return subprocess.run(cmd, env=env, capture_output=True, text=True, cwd=tmp_path)


def png(tmp_path, name):
    p = tmp_path / name; p.write_bytes(base64.b64decode(PNG_B64)); return str(p)


def test_default_is_nano_banana_3_without_thinking(fake_api, tmp_path):
    base, got = fake_api
    r = run(base, tmp_path)
    assert r.returncode == 0, r.stderr
    assert got["path"].endswith("/models/gemini-nano-banana-3:generateContent")
    cfg = got["body"]["generationConfig"]
    assert cfg["imageConfig"] == {"imageSize": "1K"}       # no aspect: the API matches the --ref, else 1:1
    assert "thinkingConfig" not in cfg
    assert "cost≈$0.037" in r.stderr                      # 1120*30 + 400*7.5 + 10*1.5 per 1M


def test_aspect_is_sent_when_given(fake_api, tmp_path):
    base, got = fake_api
    r = run(base, tmp_path, "--aspect", "8:1")
    assert r.returncode == 0, r.stderr
    assert got["body"]["generationConfig"]["imageConfig"]["aspectRatio"] == "8:1"


def test_flash_keeps_minimal_thinking(fake_api, tmp_path):
    base, got = fake_api
    r = run(base, tmp_path, "--model", "flash")
    assert r.returncode == 0, r.stderr
    assert got["body"]["generationConfig"]["thinkingConfig"]["thinkingLevel"] == "minimal"
    assert "cost" not in r.stderr                          # no rate table for older models


def test_transparent_background_and_8k(fake_api, tmp_path):
    base, got = fake_api
    r = run(base, tmp_path, "--background", "transparent", "--size", "8K", "--thinking", "high")
    assert r.returncode == 0, r.stderr
    cfg = got["body"]["generationConfig"]
    assert cfg["imageConfig"]["background"] == "TRANSPARENT" and cfg["imageConfig"]["imageSize"] == "8K"
    assert cfg["thinkingConfig"]["thinkingLevel"] == "high"


def test_upscale_sends_images_only(fake_api, tmp_path):
    base, got = fake_api
    r = run(base, tmp_path, "--task", "upscale", "--ref", png(tmp_path, "a.png"), prompt=None)
    assert r.returncode == 0, r.stderr
    parts = got["body"]["contents"][0]["parts"]
    assert len(parts) == 1 and "inline_data" in parts[0]
    assert got["body"]["generationConfig"]["imageConfig"] == {"imageSize": "2K", "task": "UPSCALE"}


def test_mask_tags_base_and_mask_then_text(fake_api, tmp_path):
    base, got = fake_api
    r = run(base, tmp_path, "--ref", png(tmp_path, "a.png"), "--mask", png(tmp_path, "m.png"))
    assert r.returncode == 0, r.stderr
    parts = got["body"]["contents"][0]["parts"]
    assert [p.get("imageMetadata", {}).get("referenceType") for p in parts[:2]] == ["BASE_IMAGE", "MASK"]
    assert parts[2] == {"text": "a red square"}


def test_layers_save_every_image(fake_api, tmp_path):
    base, got = fake_api
    got["parts"] = [{"inlineData": {"mimeType": "image/jpeg", "data": PNG_B64}}] + \
                   [{"inlineData": {"mimeType": "image/png", "data": PNG_B64}}] * 2
    r = run(base, tmp_path, "--ref", png(tmp_path, "a.png"))
    assert r.returncode == 0, r.stderr
    assert (tmp_path / "o.jpg").exists() and (tmp_path / "o-2.png").exists() and (tmp_path / "o-3.png").exists()
    assert r.stdout.strip().endswith("o.jpg")


def test_svg_task_saves_svg_and_preview(fake_api, tmp_path):
    base, got = fake_api
    got["parts"] = [{"inlineData": {"mimeType": "image/svg+xml", "data": SVG_B64}},
                    {"inlineData": {"mimeType": "image/png", "data": PNG_B64}}]
    r = run(base, tmp_path, "--task", "svg")
    assert r.returncode == 0, r.stderr
    assert got["body"]["generationConfig"]["imageConfig"]["task"] == "SVG_LAYERING"
    assert (tmp_path / "o.svg").read_bytes().startswith(b"<svg") and (tmp_path / "o-preview.png").exists()


@pytest.mark.parametrize("args,prompt", [
    (["--model", "flash", "--background", "transparent"], "x"),   # nb3-only option
    (["--model", "pro", "--size", "8K"], "x"),                    # 8K is nb3-only
    (["--task", "upscale"], None),                                # upscale needs a --ref
    (["--task", "upscale", "--ref", "PNG"], "x"),                 # upscale takes no prompt
    (["--task", "upscale", "--ref", "PNG", "--aspect", "1:1"], None),
    (["--task", "svg", "--search"], "x"),
    (["--mask", "PNG"], "x"),                                     # mask needs a --ref
    (["--thinking", "max"], "x"),
])
def test_rejects_invalid_combinations(fake_api, tmp_path, args, prompt):
    base, got = fake_api
    args = [png(tmp_path, "a.png") if a == "PNG" else a for a in args]
    r = run(base, tmp_path, *args, prompt=prompt)
    assert r.returncode != 0 and "Error" in r.stderr and "body" not in got
