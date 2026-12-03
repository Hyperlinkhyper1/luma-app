"""The luma server's local Whisper worker.

GET  /health      -> {"ready": bool, "busy": bool, "error": str|None}
POST /transcribe  -> {"text": str, "language": str, "duration": float}
                     body: the recording; ?format=wav&language=en optional

One recording at a time. A second one while busy gets 429 straight away, so
luma-sync can send it to OpenRouter instead of making the user wait.
"""

import io
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

MODEL_DIR = os.environ.get("WHISPER_MODEL_DIR", "/models/whisper")
PORT = int(os.environ.get("WHISPER_PORT", "8090"))
THREADS = int(os.environ.get("WHISPER_THREADS", "4"))
MAX_BYTES = 12 * 1024 * 1024

_model = None
_load_error = None
_busy = threading.Lock()


def _load():
    global _model, _load_error
    try:
        from faster_whisper import WhisperModel

        started = time.time()
        _model = WhisperModel(
            MODEL_DIR, device="cpu", compute_type="int8", cpu_threads=THREADS
        )
        print(f"[whisper] model loaded in {time.time() - started:.1f}s", flush=True)
    except Exception as e:  # noqa: BLE001 - reported on /health
        _load_error = str(e)[:300]
        print(f"[whisper] could not load the model: {e}", file=sys.stderr, flush=True)


class Handler(BaseHTTPRequestHandler):
    server_version = "luma-whisper"

    def log_message(self, fmt, *args):
        pass

    def _json(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if urlparse(self.path).path != "/health":
            return self._json(404, {"error": "not_found"})
        self._json(
            200,
            {
                "ready": _model is not None,
                "busy": _busy.locked(),
                "error": _load_error,
            },
        )

    def do_POST(self):
        url = urlparse(self.path)
        if url.path != "/transcribe":
            return self._json(404, {"error": "not_found"})
        if _model is None:
            return self._json(503, {"error": "loading"})
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0 or length > MAX_BYTES:
            return self._json(413, {"error": "too_large"})
        audio = self.rfile.read(length)
        if not _busy.acquire(blocking=False):
            return self._json(429, {"error": "busy"})
        try:
            query = parse_qs(url.query)
            language = (query.get("language") or [None])[0]
            started = time.time()
            segments, info = _model.transcribe(
                io.BytesIO(audio),
                language=language,
                beam_size=1,
                vad_filter=True,
                condition_on_previous_text=False,
            )
            text = " ".join(s.text.strip() for s in segments).strip()
            took = time.time() - started
            print(
                f"[whisper] {info.duration:.1f}s of audio in {took:.1f}s",
                flush=True,
            )
            self._json(
                200,
                {"text": text, "language": info.language, "duration": info.duration},
            )
        except Exception as e:  # noqa: BLE001 - luma-sync falls back
            print(f"[whisper] transcription failed: {e}", file=sys.stderr, flush=True)
            self._json(500, {"error": "failed"})
        finally:
            _busy.release()


if __name__ == "__main__":
    threading.Thread(target=_load, daemon=True).start()
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
