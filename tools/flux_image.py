#!/usr/bin/env python3
"""Draw one image on the free FLUX.1-schnell Space and save a PNG.

No API key. If the Space asks for a free Hugging Face login, set HF_TOKEN
in the environment. The token is never printed. Drafts stay under art-drafts/.
"""

import argparse
import os
import sys
from pathlib import Path

from gradio_client import Client
from PIL import Image


SPACE = "black-forest-labs/FLUX.1-schnell"
MIN_SIDE = 256
MAX_SIDE = 2048
STEP = 32


def _side(name: str, value: int) -> int:
    if value < MIN_SIDE or value > MAX_SIDE or value % STEP != 0:
        raise SystemExit(
            f"{name} must be a multiple of {STEP} from {MIN_SIDE} to {MAX_SIDE}"
        )
    return value


def _draft_path(raw: str) -> Path:
    root = Path.cwd().resolve()
    drafts = (root / "art-drafts").resolve()
    out = Path(raw)
    if not out.is_absolute():
        out = root / out
    out = out.resolve()
    if drafts != out and drafts not in out.parents:
        raise SystemExit("output must be a file under art-drafts/")
    if (root / "assets").resolve() in out.parents:
        raise SystemExit("drafts do not go in assets/")
    return out


def _image_file(result) -> Path:
    if isinstance(result, (list, tuple)) and result:
        return _image_file(result[0])
    if isinstance(result, dict):
        for key in ("path", "name", "url"):
            if result.get(key):
                return _image_file(result[key])
        raise SystemExit("the Space returned an image dict with no file")
    if isinstance(result, str):
        path = Path(result)
        if path.is_file():
            return path
        raise SystemExit("the Space did not return a local image file")
    raise SystemExit("the Space returned an unexpected image result")


def main() -> None:
    parser = argparse.ArgumentParser(description="Free FLUX.1-schnell draft PNG")
    parser.add_argument("prompt")
    parser.add_argument("--seed", type=int, default=0)
    parser.add_argument("--randomize", action="store_true")
    parser.add_argument("--width", type=int, default=1024)
    parser.add_argument("--height", type=int, default=1024)
    parser.add_argument("--steps", type=int, default=4)
    parser.add_argument("--out", default="art-drafts/flux.png")
    args = parser.parse_args()
    width = _side("width", args.width)
    height = _side("height", args.height)
    if args.steps < 1:
        raise SystemExit("steps must be at least 1")
    out = _draft_path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)

    token = os.environ.get("HF_TOKEN") or None
    try:
        client = Client(SPACE, token=token, verbose=False)
        result = client.predict(
            args.prompt,
            args.seed,
            args.randomize,
            width,
            height,
            args.steps,
            api_name="/infer",
        )
    except Exception as exc:
        message = str(exc)
        if token and token in message:
            message = message.replace(token, "[redacted]")
        if any(word in message.lower() for word in ("401", "403", "login", "token", "quota", "zerogpu")):
            raise SystemExit(
                "The Space asked for a free Hugging Face login. "
                "Set HF_TOKEN in the environment and run again."
            ) from None
        raise SystemExit(f"FLUX request failed: {message}") from None

    source = _image_file(result)
    with Image.open(source) as image:
        image.convert("RGB").save(out, format="PNG")
    print(out)


if __name__ == "__main__":
    main()
