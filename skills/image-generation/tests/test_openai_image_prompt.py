import base64, http.server, json, os, shutil, subprocess, threading
import pytest

PNG_B64 = "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEklEQVR4nGP8z4AdMOEQH6QSAM1BAQ/oQeJvAAAAAElFTkSuQmCC"  # an 8x8 red PNG, so the test needs no image library
pytestmark = pytest.mark.skipif(not all(shutil.which(x) for x in ("bash", "curl", "jq")),
                                reason="openai-image.sh needs bash, curl and jq")
SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "openai-image.sh")
PROMPT = 'CONSTRAINTS: no text anywhere; absolutely no subtitles @home <b> "quoted" end.'


def png_b64():
    return PNG_B64


@pytest.fixture
def fake_api():
    got = {}

    class H(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            body = self.rfile.read(int(self.headers["Content-Length"]))
            got["path"], got["ctype"], got["body"] = self.path, self.headers["Content-Type"], body
            out = json.dumps({"data": [{"b64_json": png_b64()}], "usage": {"output_tokens": 1}}).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)

        def log_message(self, *a):
            pass

    srv = http.server.HTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    yield f"http://127.0.0.1:{srv.server_port}", got
    srv.shutdown()


def multipart_field(got, name):
    boundary = got["ctype"].split("boundary=")[1].encode()
    for part in got["body"].split(b"--" + boundary):
        head, _, value = part.partition(b"\r\n\r\n")
        if f'name="{name}"'.encode() in head:
            return value[:-2].decode()          # drop the trailing \r\n
    return None


def test_edit_prompt_reaches_api_intact(fake_api, tmp_path):
    base, got = fake_api
    ref = tmp_path / "ref.png"; ref.write_bytes(base64.b64decode(PNG_B64))
    env = dict(os.environ, OPENAI_IMAGE_API_KEY="dummy", OPENAI_IMAGE_API_BASE=base)
    r = subprocess.run(["bash", SCRIPT, "--prompt", PROMPT, "--ref", str(ref), "--draft", "--output", str(tmp_path / "o.png")],
                       env=env, capture_output=True, text=True, cwd=tmp_path)
    assert r.returncode == 0, r.stderr
    assert got["path"] == "/v1/images/edits"
    assert multipart_field(got, "prompt") == PROMPT
    assert (tmp_path / "o.png").exists()


def run_script(base, tmp_path, *args):
    env = dict(os.environ, OPENAI_IMAGE_API_KEY="dummy", OPENAI_IMAGE_API_BASE=base)
    return subprocess.run(["bash", SCRIPT, "--prompt", "a red square", "--output", str(tmp_path / "o.png"), *args],
                          env=env, capture_output=True, text=True, cwd=tmp_path)


def test_default_is_26_sunburst_max_without_complexity(fake_api, tmp_path):
    base, got = fake_api
    r = run_script(base, tmp_path)
    assert r.returncode == 0, r.stderr
    body = json.loads(got["body"])
    assert (body["model"], body["quality"]) == ("gpt-image-2.6-sunburst", "max")
    assert "complexity" not in body and "frame_count" not in body


def test_complexity_and_gif_fields_reach_api(fake_api, tmp_path):
    base, got = fake_api
    r = run_script(base, tmp_path, "--complexity", "low", "--output-format", "gif",
                   "--frame-count", "4", "--frame-duration-ms", "150", "--size", "auto")
    assert r.returncode == 0, r.stderr
    body = json.loads(got["body"])
    assert (body["complexity"], body["output_format"], body["frame_count"], body["frame_duration_ms"], body["size"]) == \
           ("low", "gif", 4, 150, "auto")


def test_markup_is_sent_as_a_file_on_edits(fake_api, tmp_path):
    base, got = fake_api
    ref = tmp_path / "ref.png"; ref.write_bytes(base64.b64decode(PNG_B64))
    mk = tmp_path / "mk.png"; mk.write_bytes(base64.b64decode(PNG_B64))
    r = run_script(base, tmp_path, "--ref", str(ref), "--markup", str(mk), "--complexity", "low")
    assert r.returncode == 0, r.stderr
    assert got["path"] == "/v1/images/edits"
    assert b'name="markup"; filename="mk.png"' in got["body"]
    assert multipart_field(got, "complexity") == "low"


def test_svg_sends_author_model_and_gif_allows_small_frames(fake_api, tmp_path):
    base, got = fake_api
    r = run_script(base, tmp_path, "--output-format", "svg", "--model", "gpt-image-2.6-flare")
    assert r.returncode == 0, r.stderr
    assert json.loads(got["body"])["svg"] == {"model": "gpt-6.2-astra"}
    r = run_script(base, tmp_path, "--output-format", "svg", "--svg-model", "none")
    assert r.returncode == 0 and "svg" not in json.loads(got["body"])
    r = run_script(base, tmp_path, "--output-format", "gif", "--size", "512x512")
    assert r.returncode == 0, r.stderr


@pytest.mark.parametrize("args", [
    ["--model", "gpt-image-2.5-sunburst", "--complexity", "low"],   # complexity is 2.6-only
    ["--draft", "--output-format", "svg"],                          # svg/gif are 2.6-only
    ["--output-format", "gif", "--n", "2"],                         # svg/gif need n=1
    ["--frame-count", "4"],                                         # frame fields need gif
    ["--markup", "mk.png"],                                         # markup needs a --ref
    ["--model", "gpt-image-2", "--quality", "max"],                 # max needs 2.5/2.6
    ["--output-format", "gif", "--size", "500x500"],                # gif frames: multiples of 16
])
def test_rejects_invalid_combinations(fake_api, tmp_path, args):
    base, got = fake_api
    r = run_script(base, tmp_path, *args)
    assert r.returncode != 0 and "Error" in r.stderr and not got
