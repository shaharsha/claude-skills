#!/usr/bin/env python3
"""Image -> video clip with any fal image-to-video model (Kling, Seedance, ...), stdlib only.

  FAL_KEY=... python3 fal_video.py kling/v4.5-preview/image-to-video panel.png out.mp4 --prompt-file motion.txt \\
      --image-field start_image_url --args '{"duration": 6, "resolution": "1080p"}'
  FAL_KEY=... python3 fal_video.py bytedance/seedance-2.6/flash/image-to-video panel.png out.mp4 --prompt "..." \\
      --args '{"duration": "6", "generate_audio": false}'

--args is merged into the request as it is, so check the field names and types on the model's page first
(https://fal.ai/models/<model>/llms.txt): Kling's duration is a number, Seedance's is a string. Always send a
duration: several models default to 10 s or longer and bill for it. An existing output is never overwritten.
"""
import argparse, json, os, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lipsync_fal as fal  # noqa: E402


def build_args(image_url, prompt, image_field="image_url", extra=None):
    return {image_field: image_url, "prompt": prompt, **(extra or {})}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("model"); ap.add_argument("image"); ap.add_argument("out")
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--prompt"); g.add_argument("--prompt-file")
    ap.add_argument("--image-field", default="image_url", help="the model's name for the first frame")
    ap.add_argument("--args", default="{}", help="JSON object of further request fields (duration, resolution, ...)")
    a = ap.parse_args()
    extra = json.loads(a.args)
    if "duration" not in extra:
        ap.error('put a "duration" in --args: without it the model picks (and bills) its own default')
    key = os.environ.get("FAL_KEY") or sys.exit("set FAL_KEY (the full key exactly as fal shows it)")
    if os.path.exists(a.out):
        print(f"  {os.path.basename(a.out)}: exists, skipped")
        return
    prompt = a.prompt if a.prompt is not None else open(a.prompt_file, encoding="utf-8").read().strip()
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    t0 = time.time()
    try:
        url = fal.upload(a.image, key)
    except Exception as e:
        sys.exit(f"upload failed: {fal._why(e)}")
    msg = fal.submit_and_fetch(a.model, build_args(url, prompt, a.image_field, extra), a.out, key)
    print(f"  {os.path.basename(a.out)}: {msg} {time.time() - t0:.0f}s")
    if msg != "OK":
        sys.exit(1)


if __name__ == "__main__":
    main()
