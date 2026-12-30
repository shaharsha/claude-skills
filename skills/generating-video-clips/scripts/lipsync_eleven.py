#!/usr/bin/env python3
"""Lip-sync a video to an audio track with Eleven Lipsync (eleven_lipsync_v1) on the ElevenLabs API, stdlib only.

  ELEVENLABS_API_KEY=... python3 lipsync_eleven.py video.mp4 audio.wav out.mp4
  ELEVENLABS_API_KEY=... python3 lipsync_eleven.py --jobs jobs.json [--concurrency 2]
      jobs.json: the file `lipsync_parts.py split` writes: [{"video": ..., "audio": ..., "out": ...}, ...]

For parts with ONE visible face: the API has no speaker point, so a job with a "face" is left alone here. For a
jobs file with both kinds, run this first and lipsync_fal.py second: each skips what the other made. The audio must not be longer than the video. The key needs the lip-sync read and write
permissions. Without ELEVENLABS_API_KEY the first line of ~/.config/elevenlabs/api_key is used.
Existing outputs are skipped (--force to redo); a failure leaves no file. An account runs 2 jobs at a time: a third gets
HTTP 429 `concurrent_limit_exceeded`, creates nothing, and is retried here until a slot is free.
"""
import argparse, json, mimetypes, os, sys, time, urllib.error, urllib.request, uuid
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lipsync_fal import _download, _retrying, _why  # noqa: E402

API = "https://api.elevenlabs.io/v1/lipsync"
MODEL = "eleven_lipsync_v1"
KEY_FILE = os.path.expanduser("~/.config/elevenlabs/api_key")


def api_key():
    key = os.environ.get("ELEVENLABS_API_KEY")
    if not key and os.path.exists(KEY_FILE):
        key = open(KEY_FILE).readline().strip()
    return key or sys.exit("set ELEVENLABS_API_KEY")


def multipart(files, fields):
    """-> (content type, body). files: {field: path}, fields: {field: text}."""
    b = uuid.uuid4().hex
    out = b""
    for name, value in fields.items():
        out += f'--{b}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
    for name, path in files.items():
        ctype = mimetypes.guess_type(path)[0] or "application/octet-stream"
        ext = os.path.splitext(path)[1]
        out += (f'--{b}\r\nContent-Disposition: form-data; name="{name}"; filename="{name}{ext}"\r\n'
                f"Content-Type: {ctype}\r\n\r\n").encode() + open(path, "rb").read() + b"\r\n"
    return f"multipart/form-data; boundary={b}", out + f"--{b}--\r\n".encode()


def _when_free(submit, sleep, max_wait, pause=15):
    """Submit; while the account's job slots are taken (HTTP 429, nothing created or billed), wait and try again."""
    waited = 0
    while True:
        try:
            return submit()
        except urllib.error.HTTPError as e:
            if e.code != 429 or waited >= max_wait:
                raise
        sleep(pause)
        waited += pause


def run(video, audio, out, key, opener=urllib.request.urlopen, sleep=time.sleep, poll=5, max_wait=1800):
    def call(req, timeout):
        with opener(req, timeout=timeout) as r:
            return json.loads(r.read())
    try:
        ctype, body = multipart({"video_file": video, "audio_file": audio}, {"model_id": MODEL})
        job = _when_free(lambda: call(urllib.request.Request(API, data=body, method="POST",
                                                             headers={"xi-api-key": key, "Content-Type": ctype}), 600),
                         sleep, max_wait)
    except Exception as e:  # no job was created
        return _why(e)
    where = f"(lipsync_id {job.get('lipsync_id')})"
    try:
        waited = 0
        while job.get("status") not in ("completed", "failed", "rejected"):
            if waited >= max_wait:
                return f"timed out after {max_wait}s {where}"
            sleep(poll)
            waited += poll
            job = _retrying(lambda: call(urllib.request.Request(f"{API}/{job['lipsync_id']}",
                                                                headers={"xi-api-key": key}), 120), sleep)
        if job["status"] != "completed":
            return f"{job['status']}: {job.get('error')} {where}"
        res = (job.get("outputs") or {}).get("synced_video")
        url = res.get("url") if isinstance(res, dict) else res
        if not url:
            return f"no video in result {where}"
        data = _retrying(lambda: _download(url, opener), sleep)
    except Exception as e:
        return f"{_why(e)} {where}"
    tmp = out + ".part"
    with open(tmp, "wb") as fh:
        fh.write(data)
    os.replace(tmp, out)
    return "OK"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("video", nargs="?"); ap.add_argument("audio", nargs="?"); ap.add_argument("out", nargs="?")
    ap.add_argument("--jobs"); ap.add_argument("--concurrency", type=int, default=2)
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args()
    if a.jobs:
        root = os.path.dirname(os.path.abspath(a.jobs))
        jobs = [{k: (os.path.join(root, v) if k in ("video", "audio", "out") else v) for k, v in j.items()}
                for j in json.load(open(a.jobs))]
    elif a.video and a.audio and a.out:
        jobs = [{"video": a.video, "audio": a.audio, "out": a.out}]
    else:
        ap.error("give video audio out, or --jobs jobs.json")
    key = api_key()

    def one(j):
        name = os.path.basename(j["out"])
        if j.get("face"):
            return name, "OK, left for lipsync_fal.py (it has a face point, which this model can't use)"
        if os.path.exists(j["out"]) and not a.force:
            return name, "OK, exists, skipped (--force to sync again)"
        t0 = time.time()
        os.makedirs(os.path.dirname(os.path.abspath(j["out"])), exist_ok=True)
        return name, f"{run(j['video'], j['audio'], j['out'], key)} {time.time() - t0:.0f}s"

    bad = []
    with ThreadPoolExecutor(a.concurrency) as ex:
        for name, msg in ex.map(one, jobs):
            print(f"  {name}: {msg}", flush=True)
            if not msg.startswith("OK"):
                bad.append(name)
    if bad:
        sys.exit(f"failed: {bad}")


if __name__ == "__main__":
    main()
