"""The luma AI Lab trainer.

Runs inside Google Colab. The notebook (luma_ai_lab.ipynb) downloads this
file from the luma server with a run code and calls `open_lab(...)`, then
`train()` and `chat()` on the result. Everything about a run (base model,
datasets, settings) is set in the admin dashboard's AI Lab tab; this script
reads it, trains, and reports back.

Two kinds of run:
  finetune  an open model of up to 8B, trained further on the datasets. Big
            models use QLoRA (4-bit weights plus a small trained adapter),
            small ones are trained whole.
  scratch   a new tokenizer and a new model with random weights.

A finished model can be trained again on other datasets. One made from
scratch can also grow first, to at most 3B parameters (`grow`): it starts out
answering exactly as it did, with room to learn more.

Any of them can also learn to take in pictures and audio (`config.senses`).
Two open encoders that are never trained turn those into features, and a
small projector per sense, trained along with the model, turns the features
into something the model reads in between its words.

Checkpoints and the finished model go to a private Hugging Face repo. The
Hugging Face token is only used here; it is never sent to the luma server.
"""

import base64
import io
import itertools
import json
import math
import os
import random
import re
import shutil
import threading
import time
import traceback
import uuid

import requests

MAX_PARAMS = 8_500_000_000
FULL_TUNE_MAX_PARAMS = 400_000_000
SPECIAL_TOKENS = ["<|endoftext|>", "<|system|>", "<|user|>", "<|assistant|>"]
SCRATCH_CHAT_TEMPLATE = (
    "{% for m in messages %}"
    "{{ '<|' + m['role'] + '|>' + m['content'] + '<|endoftext|>' }}"
    "{% endfor %}"
    "{% if add_generation_prompt %}{{ '<|assistant|>' }}{% endif %}"
)

SENSES = ("image", "audio")
IMAGE_ENCODER = "google/siglip2-base-patch16-256"
AUDIO_ENCODER = "openai/whisper-small"
IMAGE_SIZE = 256
AUDIO_RATE = 16_000
AUDIO_SECONDS = 30
# One place in the text stands for 4 patches of a picture or 0.16 seconds of
# audio. Both encoders are 768 wide, so each place carries 4 times that.
FEATURES = 4 * 768
AUDIO_PLACE = AUDIO_RATE * 16 // 100
MAX_MEDIA = 4
# Where a picture or recording goes, in a text and in a list of token ids.
MEDIA_MARK = "\ufdd0"
MEDIA_ID = -1


class LabError(Exception):
    """A problem the user can act on; shown as is, without a traceback."""


class UnusableDataset(LabError):
    """Nothing in a dataset can be trained on. The others may still do."""


class LabStopped(Exception):
    """The dashboard's Stop button, or a newer notebook on the same run."""


# ---------------------------------------------------------------- examples


PROMPT_COLUMNS = (
    "prompt",
    "instruction",
    "question",
    "query",
    "inputs",
    "problem",
    "user",
)
ANSWER_COLUMNS = (
    "response",
    "completion",
    "output",
    "answer",
    "targets",
    "solution",
    "generated_solution",
    "assistant",
)


def chat_messages(chat, clean=None):
    """The turns of a chat, or None when they can't be used. With `clean`,
    every text goes through it and may come out empty."""
    messages = []
    for turn in chat:
        if not isinstance(turn, dict):
            return None
        role = turn.get("role") or turn.get("from")
        role = {
            "human": "user",
            "gpt": "assistant",
            "bot": "assistant",
            "developer": "system",
        }.get(role, role)
        content = turn.get("content")
        if content is None:
            content = turn.get("value")
        if isinstance(content, list):
            content = "\n".join(
                part["text"]
                for part in content
                if isinstance(part, dict) and isinstance(part.get("text"), str)
            )
        if role not in ("system", "user", "assistant"):
            return None
        if clean:
            content = clean(content)
        elif not isinstance(content, str) or not content.strip():
            return None
        messages.append({"role": role, "content": content.strip()})
    if not any(m["role"] == "assistant" for m in messages):
        return None
    return messages


def media_kind(item):
    """"image" or "audio" for a file as `datasets` hands it over, else None."""
    if not isinstance(item, dict) or not ("bytes" in item or "path" in item):
        return None
    head = item.get("bytes")
    head = head[:12] if isinstance(head, bytes) else b""
    if head.startswith((b"\x89PNG", b"\xff\xd8\xff", b"GIF8", b"BM", b"II*\0", b"MM\0*")):
        return "image"
    if head[8:] == b"WEBP":
        return "image"
    if head.startswith((b"fLaC", b"OggS", b"ID3")) or head[8:] == b"WAVE":
        return "audio"
    if len(head) > 1 and head[0] == 0xFF and head[1] & 0xE0 == 0xE0:
        return "audio"
    ending = str(item.get("path") or "").lower().rsplit(".", 1)[-1]
    if ending in ("png", "jpg", "jpeg", "webp", "gif", "bmp", "tif", "tiff"):
        return "image"
    if ending in ("wav", "mp3", "flac", "ogg", "opus"):
        return "audio"
    return None


def row_media(row, senses):
    """The pictures and recordings of a row as [(kind, file)], and whether the
    recording is the question itself."""
    media, spoken = [], False
    for kind in SENSES:
        if kind not in senses:
            continue
        columns = {}
        for name, value in row.items():
            files = value if isinstance(value, list) else [value]
            if files and all(media_kind(f) == kind for f in files):
                columns[name] = files
        if not columns:
            continue
        name = next((n for n in (kind, f"{kind}s") if n in columns), next(iter(columns)))
        media += [(kind, f) for f in columns[name]]
        if kind == "audio":
            spoken = bool(re.search("question|prompt|instruction|query", name.lower()))
    return media, spoken


def media_example(row, media, spoken):
    """A chat about the pictures and recordings in a row. They go with the
    first question."""
    if len(media) > MAX_MEDIA:
        return None

    def clean(text):
        text = text if isinstance(text, str) else ""
        return re.sub(r"<\|?(image|audio)([ _]?\d+)?\|?>", "", text).strip()

    def first(*names):
        for name in names:
            value = row.get(name)
            if isinstance(value, list) and value:
                value = value[0]
            if clean(value):
                return clean(value)
        return None

    sound = any(kind == "audio" for kind, _ in media)
    chat = row.get("messages") or row.get("conversations")
    pairs = row.get("texts")
    if not chat and isinstance(pairs, list) and all(isinstance(p, dict) for p in pairs):
        chat = [
            {"role": role, "content": pair.get(role)}
            for pair in pairs
            for role in ("user", "assistant")
        ]
    if isinstance(chat, list) and chat:
        messages = chat_messages(chat, clean)
    else:
        prompt, answer = first(*PROMPT_COLUMNS), first(*ANSWER_COLUMNS, "answers")
        caption = first("caption", "captions", "caption_0", "description")
        words = first(
            "transcript",
            "transcription",
            "sentence",
            "normalized_text",
            "raw_transcription",
            "text",
        )
        if answer and (prompt or spoken):
            prompt = "" if spoken else prompt
        elif caption:
            prompt = "Describe this sound." if sound else "Describe this image."
            answer = caption
        elif words:
            prompt = "Write down what is said." if sound else "Describe this image."
            # Older speech datasets are written in capitals only.
            answer = words.capitalize() if words.isupper() else words
        else:
            return None
        messages = [
            {"role": "user", "content": prompt},
            {"role": "assistant", "content": answer},
        ]
    question = next((m for m in messages or () if m["role"] == "user"), None)
    if question is None:
        return None
    if any(not m["content"] and m is not question for m in messages):
        return None
    if not question["content"] and not sound:
        question["content"] = "Describe this image."
    question["media"] = media
    return {"messages": messages}


def to_example(row, senses=()):
    """Turns a dataset row into {"messages": [...]} or {"text": "..."}.

    Returns None for a row that holds neither. With `senses`, a message can
    also hold "media": the pictures and recordings that go with it. The luma
    server applies the same rules (ai_lab_dataset.dart).
    """
    if not isinstance(row, dict):
        return None
    media, spoken = row_media(row, senses)
    if media:
        return media_example(row, media, spoken)
    chat = row.get("messages") or row.get("conversations")
    if isinstance(chat, list):
        messages = chat_messages(chat)
        return {"messages": messages} if messages else None

    def first(*names):
        for name in names:
            value = row.get(name)
            if isinstance(value, str) and value.strip():
                return value.strip()
        return None

    prompt, answer = first(*PROMPT_COLUMNS), first(*ANSWER_COLUMNS)
    extra = first("input", "context")
    if not prompt:
        prompt, extra = first("input"), None
    if prompt and answer:
        messages = [
            {"role": "user", "content": f"{prompt}\n\n{extra}" if extra else prompt},
            {"role": "assistant", "content": answer},
        ]
        system = first("system")
        if system:
            messages.insert(0, {"role": "system", "content": system})
        return {"messages": messages}
    text = first("text", "content", "story")
    return {"text": text} if text else None


def row_problem(row):
    """Why `to_example` refused a row, for the dashboard."""
    chat = row.get("messages") or row.get("conversations")
    if isinstance(chat, list):
        roles = {t.get("role") or t.get("from") for t in chat if isinstance(t, dict)}
        if roles & {"tool", "function", "observation", "ipython"}:
            return (
                "these are agent logs with tool calls, which can't be used as "
                "chats. Pick a dataset of plain conversations"
            )
        return "the chats are empty or use roles other than system, user and assistant"
    return (
        "no question and answer, chat or text columns found. "
        f"It has: {', '.join(map(str, row))[:200]}"
    )


# The columns Hugging Face gives the saved sessions of coding agents.
SESSION_LOG_COLUMNS = {"harness", "session_id", "num_tool_calls", "trace"}
# So many files in a row that can't be read, and the rest is not tried.
MAX_BAD_FILES = 5


def plain_json(value, feature):
    """A value of a Hugging Face dataset with its Json columns unpacked.
    `decode(False)` leaves those as strings, just like pictures."""
    if value is None or feature is None:
        return value
    if type(feature).__name__ == "Json":
        return json.loads(value) if isinstance(value, str) else value
    if isinstance(feature, dict):
        if not isinstance(value, dict):
            return value
        return {k: plain_json(v, feature.get(k)) for k, v in value.items()}
    if isinstance(feature, list):
        inner = feature[0] if feature else None
    else:
        inner = getattr(feature, "feature", None)
    if inner is not None and isinstance(value, list):
        return [plain_json(v, inner) for v in value]
    return value


# ---------------------------------------------------------------- teachers

# How teachers write "the answer ends here", and other markers that are not text.
END_MARKERS = {
    b"<|im_end|>",
    b"<|endoftext|>",
    b"<|eot_id|>",
    b"<|eot|>",
    b"<|end_of_text|>",
    b"</s>",
    b"<end_of_turn>",
    b"[EOS]",
    "<\uff5cend\u2581of\u2581sentence\uff5c>".encode(),
}
MARKER = re.compile(
    "<\\|[^|]*\\|>|<\uff5c[^\uff5c]*\uff5c>|</?(think|tool_call|tool_response)>".encode()
)


def token_bytes(tokenizer):
    """Every vocabulary entry as the bytes it writes, by id.

    Special tokens map to None: they never stand for text.
    """
    # The GPT-2 alphabet: each byte has a printable stand-in character.
    printable = [*range(33, 127), *range(161, 173), *range(174, 256)]
    alphabet = {chr(b): b for b in printable}
    others = (b for b in range(256) if b not in printable)
    alphabet.update({chr(256 + i): b for i, b in enumerate(others)})
    names = tokenizer.convert_ids_to_tokens(list(range(len(tokenizer))))
    special = set(tokenizer.all_special_ids)
    sentencepiece = sum("\u2581" in (n or "") for n in names) > len(names) // 10
    table = []
    for i, name in enumerate(names):
        if name is None or i in special:
            table.append(None)
        elif sentencepiece:
            raw = re.fullmatch(r"<0x([0-9A-F]{2})>", name)
            table.append(
                bytes([int(raw[1], 16)])
                if raw
                else name.replace("\u2581", " ").encode()
            )
        elif all(c in alphabet for c in name):
            table.append(bytes(alphabet[c] for c in name))
        else:
            # Added tokens, such as <think>, are stored as plain text.
            table.append(name.encode())
    return table


class Vocabulary:
    """Finds this model's own token for a piece of the teacher's text."""

    def __init__(self, tokenizer):
        self.bytes = token_bytes(tokenizer)
        self.ids = {}
        for i, piece in enumerate(self.bytes):
            if piece:
                self.ids.setdefault(piece, i)
        self.longest = max(map(len, self.ids), default=1)

    def first(self, piece):
        """The token that writes `piece`, or else the longest one that starts it."""
        for end in range(min(len(piece), self.longest), 0, -1):
            found = self.ids.get(piece[:end])
            if found is not None:
                return found
        return None


def as_bytes(piece):
    return piece.encode("utf-8", "surrogatepass") if isinstance(piece, str) else bytes(piece)


def soft_targets(vocabulary, ids, answer, teacher, end_id):
    """Puts a teacher's probabilities on this model's own tokens.

    `ids` are the tokens of the answer, `teacher` what the luma server kept
    (`aiLabTeacherSteps`). Returns {position in ids: {token id: probability}}.

    The two models may cut text up differently. A position counts when both
    start a token at the same byte and the teacher's is at least as long: an
    alternative then stands for the token this model would begin it with.
    Ending the answer there is an alternative too, and becomes `end_id`.
    Where the teacher's token is shorter, its probability says too little
    about ours, and only the answer itself is learned from.
    """
    answer = answer.encode("utf-8", "surrogatepass")
    pieces = [vocabulary.bytes[i] or b"" for i in ids]
    start = b"".join(pieces).find(answer)
    if start < 0:
        return {}
    steps, at = {}, teacher["from"]
    for step in teacher["steps"]:
        token = as_bytes(step[0])
        steps[at] = (token, step[1:])
        at += len(token)
    targets, at = {}, -start
    for position, piece in enumerate(pieces):
        token, options = steps.get(at, (b"", None))
        at += len(piece)
        if not piece or not options or len(token) < len(piece):
            continue
        chances = {}
        for option, chance in zip(options[::2], options[1::2]):
            option = as_bytes(option)
            if option == token:
                # What was really written, so our token for it is known.
                own = ids[position]
            elif option in END_MARKERS:
                own = end_id
            elif MARKER.fullmatch(option):
                own = None
            else:
                own = vocabulary.first(option)
            if own is not None:
                chances[own] = chances.get(own, 0.0) + chance
        if chances:
            whole = max(1.0, sum(chances.values()))
            targets[position] = {i: c / whole for i, c in chances.items()}
    return targets


# ------------------------------------------------------ pictures and audio


def read_file(item, token=None):
    """The bytes of a file in a dataset, which may still be on the Hub."""
    if item.get("bytes"):
        return item["bytes"]
    from datasets import DownloadConfig
    from datasets.utils.file_utils import xopen

    with xopen(item["path"], "rb", download_config=DownloadConfig(token=token)) as f:
        return f.read()


def decode_image(raw):
    """A PNG, or any other common picture, the way its encoder wants it."""
    import numpy as np
    from PIL import Image, ImageOps

    image = ImageOps.exif_transpose(Image.open(io.BytesIO(raw)))
    if "A" in image.getbands() or "transparency" in image.info:
        # Otherwise black text on a see-through background disappears.
        image = image.convert("RGBA")
        image = Image.alpha_composite(Image.new("RGBA", image.size, "white"), image)
    image = image.convert("RGB").resize((IMAGE_SIZE, IMAGE_SIZE), Image.Resampling.BILINEAR)
    return np.array(image, dtype=np.uint8)


def decode_audio(raw, cut=False):
    """A recording as 16 kHz mono. One over 30 seconds is refused, as its text
    would no longer match, unless it may be `cut`."""
    import numpy as np
    import soundfile
    from scipy.signal import resample_poly

    with soundfile.SoundFile(io.BytesIO(raw)) as f:
        rate = f.samplerate
        sound = f.read(rate * AUDIO_SECONDS + 1, dtype="float32", always_2d=True)
    if len(sound) > rate * AUDIO_SECONDS and not cut:
        raise ValueError("the recording is too long")
    sound = sound[: rate * AUDIO_SECONDS].mean(axis=1)
    if len(sound) < rate // 10:
        raise ValueError("the recording is empty")
    if rate != AUDIO_RATE:
        shared = math.gcd(rate, AUDIO_RATE)
        sound = resample_poly(sound, AUDIO_RATE // shared, rate // shared)
    return np.array(sound, dtype=np.float32)


def new_projector(hidden, width):
    from torch import nn

    return nn.Sequential(
        nn.LayerNorm(FEATURES),
        nn.Linear(FEATURES, hidden),
        nn.GELU(),
        nn.Linear(hidden, width),
    )


# ---------------------------------------------------------------- growing


def grow(model, shape, dtype, device):
    """A bigger copy of `model` that still gives the same answers.

    Every old weight keeps its place in the corner of a larger matrix. What is
    new reads at random and writes nothing yet: the embeddings, and the last
    matrix of each attention and feed-forward block, start at zero outside
    that corner. New layers therefore pass their input on unchanged until
    training gives them something to add.
    """
    import torch
    from transformers import LlamaConfig, LlamaForCausalLM

    old = model.config
    config = LlamaConfig(
        **{
            **{
                k: getattr(old, k)
                for k in (
                    "vocab_size",
                    "max_position_embeddings",
                    "tie_word_embeddings",
                    "bos_token_id",
                    "eos_token_id",
                    "pad_token_id",
                )
            },
            "hidden_size": shape["width"],
            "intermediate_size": shape["inner"],
            "num_hidden_layers": shape["layers"],
            "num_attention_heads": shape["heads"],
            "num_key_value_heads": shape["heads"],
            # Part of the average a norm takes, so it shrinks along with it.
            "rms_norm_eps": old.rms_norm_eps * old.hidden_size / shape["width"],
        }
    )
    if (
        old.hidden_size * shape["heads"] != shape["width"] * old.num_attention_heads
        or old.hidden_size > shape["width"]
        or old.intermediate_size > shape["inner"]
        or old.num_hidden_layers > shape["layers"]
    ):
        raise LabError("This model can't grow to that size.")
    # Made right on the GPU: a free Colab has less memory than a 3B model needs.
    before = torch.get_default_dtype()
    torch.set_default_dtype(dtype)
    try:
        with torch.device(device):
            bigger = LlamaForCausalLM(config)
    finally:
        torch.set_default_dtype(before)

    layers = old.num_hidden_layers
    place = {i * shape["layers"] // layers: i for i in range(layers)}
    sources = dict(model.named_parameters())
    # A norm divides by the average over the width, which the empty part lowers.
    scale = math.sqrt(old.hidden_size / shape["width"])
    with torch.no_grad():
        for name, target in bigger.named_parameters():
            layer = re.search(r"\.layers\.(\d+)\.", name)
            source = name
            if layer:
                i = place.get(int(layer[1]))
                source = None if i is None else name.replace(layer[0], f".layers.{i}.")
            if re.search(r"(embed_tokens|o_proj|down_proj)\.weight$", name):
                target.zero_()
            if source is None:
                continue
            weights = sources[source].detach().to(device, dtype)
            if target.ndim == 1:
                weights = weights * scale
                target.fill_(weights.mean())
            target[tuple(slice(0, n) for n in weights.shape)] = weights
    return bigger


# ------------------------------------------------------------ luma server


class Server:
    def __init__(self, url, code):
        self.url = url.rstrip("/") + "/api/v1/ai-lab"
        self.session_id = uuid.uuid4().hex
        self.http = requests.Session()
        self.http.headers.update(
            {"Authorization": f"Bearer {code}", "User-Agent": "luma-ai-lab/1"}
        )

    def _check(self, response):
        if response.ok:
            return response
        try:
            message = response.json()["message"]
        except Exception:
            message = (
                f"The luma server answered {response.status_code}. If this keeps "
                "happening, check that Cloudflare does not block Colab."
            )
        raise LabError(message)

    def job(self):
        return self._check(
            self.http.get(
                f"{self.url}/job", params={"session": self.session_id}, timeout=30
            )
        ).json()

    def dataset(self, dataset_id):
        response = self._check(
            self.http.get(f"{self.url}/datasets/{dataset_id}", timeout=300)
        )
        # Not splitlines(): that also cuts at characters JSON leaves as they are.
        return [json.loads(line) for line in response.content.decode().split("\n") if line]

    def post(self, path, body, timeout=30):
        body = {"session": self.session_id, **body}
        return self._check(
            self.http.post(f"{self.url}/{path}", json=body, timeout=timeout)
        ).json()


class Reporter:
    """Sends progress every few seconds from its own thread.

    The thread doubles as the heartbeat that tells the dashboard this
    session is alive, and it picks up the dashboard's Stop button. A server
    that is briefly away never interrupts training: lines wait and go out
    with the next report.
    """

    INTERVAL = 8

    def __init__(self, server, secrets=()):
        self.server = server
        self.secrets = [s for s in secrets if s]
        self.stop_requested = False
        self.stop_reason = None
        self.taken_over = False
        self._state = {}
        self._info = {}
        self._metrics = []
        self._logs = []
        self._samples = []
        self._lock = threading.Lock()
        self._sending = threading.Lock()
        self._closed = threading.Event()
        self._thread = threading.Thread(target=self._loop, daemon=True)
        self._thread.start()

    def scrub(self, text):
        text = str(text)
        for secret in self.secrets:
            text = text.replace(secret, "[hidden]")
        return re.sub(r"hf_[A-Za-z0-9]{10,}", "[hidden]", text)

    def log(self, text):
        text = self.scrub(text)
        print(text, flush=True)
        with self._lock:
            self._logs.append({"at": int(time.time() * 1000), "text": text[:500]})

    def info(self, **values):
        with self._lock:
            self._info.update(values)

    def metric(self, **values):
        with self._lock:
            self._metrics.append(values)

    def sample(self, label, prompt, text, step):
        with self._lock:
            self._samples.append(
                {
                    "label": label,
                    "prompt": prompt[:2000],
                    "text": self.scrub(text)[:6000],
                    "step": step,
                }
            )

    def state(self, status=None, step=None, total=None, error=None, flush=False):
        with self._lock:
            if status:
                self._state["status"] = status
            if step is not None:
                self._state["step"] = step
            if total is not None:
                self._state["totalSteps"] = total
            if error:
                self._state["error"] = self.scrub(error)[:1000]
        if flush:
            for attempt in range(4):
                if self.send():
                    return
                time.sleep(2 * (attempt + 1))

    def send(self):
        with self._sending:
            with self._lock:
                metrics, self._metrics = self._metrics, []
                logs, self._logs = self._logs, []
                samples, self._samples = self._samples, []
                body = {
                    **self._state,
                    "info": dict(self._info),
                    "metrics": metrics[:400],
                    "logs": logs[:200],
                    "samples": samples[:12],
                }
                late = (metrics[400:], logs[200:], samples[12:])
            try:
                answer = self.server.post("report", body)
            except (LabError, requests.RequestException, ValueError):
                with self._lock:
                    self._metrics = metrics + self._metrics
                    self._logs = (logs + self._logs)[-500:]
                    self._samples = samples + self._samples
                return False
            with self._lock:
                self._metrics = late[0] + self._metrics
                self._logs = late[1] + self._logs
                self._samples = late[2] + self._samples
            if answer.get("stop"):
                self.taken_over = bool(answer.get("takenOver"))
                self.stop_reason = answer.get("reason")
                self.stop_requested = True
            return True

    def _loop(self):
        while not self._closed.wait(self.INTERVAL):
            self.send()

    def close(self):
        self._closed.set()


# ---------------------------------------------------------------- storage


class HubStorage:
    """The run's private Hugging Face repo.

    The finished model sits at the top of the repo and the resumable state
    in checkpoint/. luma_run.json marks the repo as belonging to this run,
    so a run never writes into a repo it did not create.
    """

    MARKER = "luma_run.json"

    def __init__(self, token, repo_name, run_id):
        from huggingface_hub import HfApi

        self.token = token
        self.run_id = run_id
        self.api = HfApi(token=token)
        try:
            owner = self.api.whoami()["name"]
        except Exception:
            raise LabError(
                "Hugging Face refused the token. Make one with write access at "
                "huggingface.co/settings/tokens and save it as HF_TOKEN in "
                "Colab's Secrets (the key icon on the left)."
            )
        self.repo = f"{owner}/{repo_name}"
        self.where = f"https://huggingface.co/{self.repo}"

    def prepare(self):
        """Makes sure the repo is ours. Returns the state of the checkpoint in
        it, or None."""
        from huggingface_hub.utils import RepositoryNotFoundError

        try:
            files = self.api.list_repo_files(self.repo)
        except RepositoryNotFoundError:
            try:
                self.api.create_repo(self.repo, private=True)
            except Exception as e:
                raise LabError(
                    f"Could not create {self.repo} on Hugging Face. The token "
                    f"needs write access. ({type(e).__name__})"
                )
            self._write_marker()
            return None
        if self.MARKER in files and self._json(self.MARKER).get("run") == self.run_id:
            state = "checkpoint/state.json"
            return self._json(state) if state in files else None
        raise LabError(
            f"{self.repo} already exists on Hugging Face and belongs to something "
            "else. Rename or delete it there, or make a new run."
        )

    def _json(self, name):
        path = self.api.hf_hub_download(self.repo, name, force_download=True)
        with open(path, encoding="utf-8") as f:
            return json.load(f)

    def _write_marker(self):
        self.api.upload_file(
            path_or_fileobj=json.dumps({"run": self.run_id}).encode(),
            path_in_repo=self.MARKER,
            repo_id=self.repo,
        )

    def save(self, folder, checkpoint):
        if checkpoint:
            self.api.upload_folder(
                repo_id=self.repo,
                folder_path=folder,
                path_in_repo="checkpoint",
                delete_patterns="*",
                commit_message="checkpoint",
            )
        else:
            # A model that grew is cut into other files. The old ones must go,
            # or they would be loaded instead.
            self.api.upload_folder(
                repo_id=self.repo,
                folder_path=folder,
                delete_patterns=["*.safetensors", "*.safetensors.index.json"],
                commit_message="finished model",
            )
        self._squash()

    def _squash(self):
        """Drops old versions: each is hundreds of MB of the account's quota."""
        try:
            self.api.super_squash_history(self.repo)
        except Exception:
            pass

    def drop_checkpoint(self):
        try:
            self.api.delete_folder("checkpoint", self.repo)
            self._squash()
        except Exception:
            pass

    def load(self, target, checkpoint):
        from huggingface_hub import snapshot_download

        patterns = {"allow_patterns": "checkpoint/*"} if checkpoint else {
            "ignore_patterns": "checkpoint/*"
        }
        shutil.rmtree(target, ignore_errors=True)
        snapshot_download(self.repo, local_dir=target, token=self.token, **patterns)
        return os.path.join(target, "checkpoint") if checkpoint else target


class FolderStorage:
    """The same thing in a local folder, for trying the trainer offline."""

    def __init__(self, root, repo_name, run_id):
        self.token = None
        self.repo = repo_name
        self.where = os.path.join(root, repo_name)

    def prepare(self):
        os.makedirs(self.where, exist_ok=True)
        path = os.path.join(self.where, "checkpoint", "state.json")
        if not os.path.exists(path):
            return None
        with open(path, encoding="utf-8") as f:
            return json.load(f)

    def save(self, folder, checkpoint):
        target = os.path.join(self.where, "checkpoint") if checkpoint else self.where
        if checkpoint and os.path.isdir(target):
            shutil.rmtree(target)
        for name in os.listdir(target) if os.path.isdir(target) else ():
            if name.endswith((".safetensors", ".safetensors.index.json")):
                os.remove(os.path.join(target, name))
        shutil.copytree(folder, target, dirs_exist_ok=True)

    def drop_checkpoint(self):
        shutil.rmtree(os.path.join(self.where, "checkpoint"), ignore_errors=True)

    def load(self, target, checkpoint):
        return os.path.join(self.where, "checkpoint") if checkpoint else self.where


# -------------------------------------------------------------------- lab


class Lab:
    def __init__(self, server, storage=None, token=None, work_dir="/content/luma_lab"):
        self.server = server
        self.job = server.job()
        self.config = self.job["config"]
        self.kind = self.config["kind"]
        # Set from the second training of the same model on; new every time.
        self.training = self.config.get("training")
        self.reporter = Reporter(server, [token])
        self.work = work_dir
        os.makedirs(work_dir, exist_ok=True)
        self.storage = storage
        self.token = token
        self.model = None
        self.tokenizer = None
        self.base_model = None
        self.uses_adapter = False
        self.chat_mode = "chat"
        self.finished = False
        self.senses = None
        self._encoders = {}
        self._media_places = 0
        self._media_seen = dict.fromkeys(SENSES, 0)
        self._media_tests = []
        self._left_out = set()
        print(f"Run: {self.config['name']} ({self.kind})")

    # ---- entry points

    def train(self):
        """Trains, or carries on from the last checkpoint. Never raises."""
        import torch

        reporter = self.reporter
        if self.job.get("status") == "done":
            print("This run is already trained.")
            return
        try:
            reporter.state("preparing", flush=True)
            if self.storage is None:
                if not self.token:
                    raise LabError(
                        "No Hugging Face token. Add one as HF_TOKEN in Colab's "
                        "Secrets (the key icon on the left) and switch on "
                        "notebook access."
                    )
                self.storage = HubStorage(
                    self.token, self.config["repoName"], self.job["id"]
                )
            self.device = "cuda" if torch.cuda.is_available() else "cpu"
            if self.device == "cpu" and not os.environ.get("LUMA_LAB_ALLOW_CPU"):
                raise LabError(
                    "This Colab session has no GPU. Choose Runtime > Change "
                    "runtime type > T4 GPU, then run the notebook again."
                )
            # Turing (the free T4) only emulates bfloat16, slowly.
            modern = (
                self.device == "cuda" and torch.cuda.get_device_capability()[0] >= 8
            )
            self.half = torch.bfloat16 if modern else torch.float16
            gpu = torch.cuda.get_device_name(0) if self.device == "cuda" else "CPU"
            state = self.storage.prepare()
            # A checkpoint of a training that was cancelled is not ours.
            resume = state is not None and state.get("training") == self.training
            reporter.info(gpu=gpu, repo=self.storage.repo)
            reporter.log(f"Hardware: {gpu}. Saving to {self.storage.where}")
            random.seed(self.config["seed"])
            torch.manual_seed(self.config["seed"])
            if self.kind == "scratch":
                self._setup_scratch(resume)
            else:
                self._setup_finetune(resume)
            if resume:
                folder = self._checkpoint_folder()
            else:
                folder = self._finished_folder() if self.training else None
            self._setup_senses(folder)
            self._loop(resume)
        except KeyboardInterrupt:
            reporter.state("paused", flush=True)
            reporter.log("Interrupted. Run the notebook again to carry on.")
        except LabStopped as e:
            reporter.log(str(e))
            reporter.state("stopped", flush=True)
        except LabError as e:
            self._fail(str(e))
        except Exception as e:
            traceback.print_exc()
            hint = ""
            if "out of memory" in str(e).lower():
                hint = " The GPU ran out of memory: pick a smaller model or a shorter context."
            self._fail(f"{type(e).__name__}: {str(e)[:600]}{hint}")

    def _fail(self, message):
        self.reporter.log(f"Stopped: {message}")
        self.reporter.state("failed", error=message, flush=True)

    # ---- data

    def _rows(self, dataset):
        if dataset["kind"] == "upload":
            yield from self.server.dataset(dataset["id"])
            return
        from datasets import load_dataset

        try:
            stream = load_dataset(
                dataset["hubId"],
                dataset.get("hubConfig") or None,
                split=dataset["hubSplit"],
                streaming=True,
                token=self.token,
            )
            if hasattr(stream, "decode"):
                # Pictures and audio as they were saved, not yet unpacked.
                stream = stream.decode(False)
        except Exception as e:
            raise LabError(f"Could not open {dataset['hubId']}: {str(e)[:300]}")
        features = stream.features
        # Opening these files as rows can crash the whole notebook.
        if SESSION_LOG_COLUMNS <= set(features or ()):
            raise UnusableDataset(
                f"{dataset['name']}: these are saved sessions of a coding agent, "
                "which can't be used as chats. Pick a dataset of plain conversations."
            )
        rows = self._readable(dataset, stream, "Json(" in str(features))
        yield from itertools.islice(rows, dataset.get("maxExamples") or None)

    def _readable(self, dataset, stream, packed):
        """The rows of every file that can be read. One file with other
        columns than the rest would otherwise end the whole dataset."""
        files = stream.num_shards
        bad = found = 0
        for index in range(files):
            part = stream.shard(num_shards=files, index=index) if files > 1 else stream
            try:
                for row in part:
                    yield plain_json(row, stream.features) if packed else row
                    found += 1
            # What pyarrow and datasets raise for data they can't read. A lost
            # connection is none of these and still stops the run.
            except (ValueError, TypeError, NotImplementedError) as e:
                bad += 1
                reason = (str(e).strip().splitlines() or [""])[0][:200]
                print(f"{dataset['name']}: file {index + 1} can't be read: {reason}")
                if not found and (bad == files or bad >= MAX_BAD_FILES):
                    raise UnusableDataset(
                        f"{dataset['name']}: its files can't be read as one table "
                        f"({type(e).__name__}: {reason})."
                    )
        if bad:
            self.reporter.log(
                f"{dataset['name']}: left out {bad:,} of {files:,} files that "
                "don't have the same columns as the rest or are damaged"
            )

    def _examples(self, dataset):
        """The usable examples of a dataset. One without any is left out when
        there are others, unless it was to teach a sense."""
        try:
            yield from self._usable(dataset)
        except UnusableDataset as e:
            new = dataset["id"] not in self._left_out
            self._left_out.add(dataset["id"])
            if dataset.get("senses") or len(self._left_out) == len(self.job["datasets"]):
                raise
            if new:
                self.reporter.log(f"Left out {e}")

    def _usable(self, dataset):
        seen = kept = 0
        for row in self._rows(dataset):
            seen += 1
            example = to_example(row, dataset.get("senses") or ())
            if example:
                kept += 1
                if dataset.get("teacher"):
                    example.update({k: row[k] for k in ("teacher", "cut") if k in row})
                    example["taught"] = True
                yield example
            elif seen == 50 and kept == 0:
                raise UnusableDataset(f"{dataset['name']}: {row_problem(row)}.")

    # ---- pictures and audio

    def _with_media(self, examples):
        """The same examples, with every picture and recording replaced by a
        reference to its features. Those wait on disk: all together they don't
        fit in memory, and this way each is only encoded once."""
        done = lost = 0
        told = time.time()
        while group := list(itertools.islice(examples, 64)):
            good, media = [], []
            for example in group:
                asked = [m for m in example.get("messages", ()) if m.get("media")]
                try:
                    unpacked = [
                        (m, [(k, self._decode(k, read_file(f, self.token))) for k, f in m["media"]])
                        for m in asked
                    ]
                except Exception:
                    lost += 1
                    continue
                good.append(example)
                media += unpacked
            refs = iter(self._encode_media([item for _, items in media for item in items]))
            for message, items in media:
                message["media"] = list(itertools.islice(refs, len(items)))
            yield from good
            done += len(media)
            if done and time.time() - told > 20:
                told = time.time()
                self.reporter.log(f"{done:,} pictures or recordings ready so far")
                self._stop_if_asked()
            if done and shutil.disk_usage(self.work).free < 6_000_000_000:
                self.reporter.log("The disk is almost full, so the rest of this dataset is left out")
                break
        if lost:
            self.reporter.log(
                f"Left out {lost:,} files that can't be opened or are longer than "
                f"{AUDIO_SECONDS} seconds"
            )

    def _decode(self, kind, raw, cut=False):
        return decode_image(raw) if kind == "image" else decode_audio(raw, cut)

    def _encode_media(self, items):
        """Stores the features of [(kind, decoded file)]. Returns a reference
        (kind, first place, number of places) for each, in the same order."""
        refs = [None] * len(items)
        for kind in SENSES:
            chosen = [i for i, item in enumerate(items) if item[0] == kind]
            for at in range(0, len(chosen), 16):
                batch = chosen[at : at + 16]
                features = self._features(kind, [items[i][1] for i in batch])
                mode = "ab" if self._media_places else "wb"
                with open(os.path.join(self.work, "media.bin"), mode) as f:
                    for i, values in zip(batch, features):
                        refs[i] = (kind, self._media_places, len(values))
                        self._media_places += len(values)
                        f.write(values.tobytes())
        return refs

    def _encoder(self, kind, dtype):
        from transformers import SiglipVisionModel, WhisperModel

        if kind not in self._encoders:
            name = IMAGE_ENCODER if kind == "image" else AUDIO_ENCODER
            self.reporter.log(f"Loading {name}…")
            if kind == "image":
                encoder = SiglipVisionModel.from_pretrained(name, dtype=dtype)
            else:
                encoder = WhisperModel.from_pretrained(name, dtype=dtype).get_encoder()
            self._encoders[kind] = encoder.to(self.device).eval()
        return self._encoders[kind]

    def _features(self, kind, batch):
        """What the encoder of one sense makes of a few files: for each, one
        row of FEATURES numbers per place it takes up."""
        import numpy as np
        import torch

        dtype = self.half if self.device == "cuda" else torch.float32
        encoder = self._encoder(kind, dtype)
        with torch.no_grad():
            if kind == "image":
                pixels = torch.from_numpy(np.stack(batch)).to(self.device, dtype)
                patches = encoder(
                    pixel_values=(pixels / 127.5 - 1).permute(0, 3, 1, 2)
                ).last_hidden_state
                count, total, width = patches.shape
                half = math.isqrt(total) // 2
                # Every square of 2 by 2 patches becomes one place.
                seen = (
                    patches.view(count, half, 2, half, 2, width)
                    .permute(0, 1, 3, 2, 4, 5)
                    .reshape(count, half * half, FEATURES)
                )
            else:
                from transformers import WhisperFeatureExtractor

                sound = WhisperFeatureExtractor()(
                    batch, sampling_rate=AUDIO_RATE, return_tensors="pt"
                ).input_features
                heard = encoder(sound.to(self.device, dtype)).last_hidden_state
                # The encoder always hears 30 seconds; the silence after the
                # end is dropped.
                seen = []
                for frames, clip in zip(heard, batch):
                    n = max(1, min(len(frames) // 8, math.ceil(len(clip) / AUDIO_PLACE)))
                    seen.append(
                        frames[: n * 8].reshape(n * 4, 2, -1).mean(1).reshape(n, FEATURES)
                    )
            return [s.float().cpu().numpy().astype(np.float16) for s in seen]

    def _setup_senses(self, folder, finished=False):
        """The projectors: the ones saved in `folder`, and new ones for senses
        the model did not have yet."""
        import torch
        from torch import nn

        self._encoders.clear()
        if self.device == "cuda":
            torch.cuda.empty_cache()
        wanted = [] if finished else list(self.config.get("senses") or [])
        if wanted and folder is None and self.kind == "finetune":
            folder = self._base_senses()
        saved, weights = {}, {}
        if folder and os.path.exists(os.path.join(folder, "senses.json")):
            from safetensors.torch import load_file

            with open(os.path.join(folder, "senses.json"), encoding="utf-8") as f:
                saved = json.load(f)
            weights = load_file(os.path.join(folder, "senses.safetensors"))
        known = saved.get("senses", [])
        names = [s for s in SENSES if s in wanted or s in known]
        if not names:
            return
        words = self.model.get_input_embeddings()
        with torch.no_grad():
            some = torch.arange(min(4096, words.weight.shape[0]), device=words.weight.device)
            some = words(some).detach().float()
        width = some.shape[1]
        hidden = saved.get("hidden") or min(width, 2048)
        # As loud as the words around them, so neither drowns the other out.
        self._sense_scale = saved.get("scale") or float(some.pow(2).mean().sqrt())
        self.senses = nn.ModuleDict({s: new_projector(hidden, width) for s in names})
        state = self.senses.state_dict()
        for name, value in weights.items():
            # In a model that grew, what is new starts at zero here too.
            state[name].zero_()[tuple(slice(0, n) for n in value.shape)] = value
        self.senses.load_state_dict(state)
        self.senses.to(self.device, torch.float32)
        fresh = [s for s in names if s not in known]
        # A new projector has everything to learn, an existing model much less.
        self._sense_boost = 5 if fresh and (self.kind == "finetune" or self.training) else 1
        if fresh:
            self.reporter.log(
                "The model gets a way to take in "
                + " and ".join({"image": "pictures", "audio": "audio"}[s] for s in fresh)
            )

    def _base_senses(self):
        """The projectors of the model this one starts from, when that is one
        of the operator's own that has them."""
        from huggingface_hub import hf_hub_download

        try:
            paths = [
                hf_hub_download(self.config["baseModel"], name, token=self.token)
                for name in ("senses.json", "senses.safetensors")
            ]
            with open(paths[0], encoding="utf-8") as f:
                width = json.load(f)["width"]
        except Exception:
            return None
        same = width == self.model.get_input_embeddings().weight.shape[1]
        return os.path.dirname(paths[0]) if same else None

    def _embed(self, ids, media):
        """The model's input for `ids`, with the features of `media` where the
        ids say MEDIA_ID, in reading order."""
        import numpy as np
        import torch

        words = self.model.get_input_embeddings()(ids.clamp_min(0))
        seen = []
        for kind, start, count in media:
            values = np.fromfile(
                os.path.join(self.work, "media.bin"),
                dtype=np.float16,
                count=count * FEATURES,
                offset=start * FEATURES * 2,
            ).reshape(count, FEATURES)
            values = torch.from_numpy(values).to(self.device, torch.float32)
            seen.append(self.senses[kind](values) * self._sense_scale)
        return words.masked_scatter(
            (ids == MEDIA_ID).unsqueeze(-1), torch.cat(seen).to(words.dtype)
        )

    def _keep_for_test(self, example):
        """Sets a few pictures and recordings apart, to show what the model
        makes of ones it never learned from."""
        media = [r for m in example.get("messages", ()) for r in m.get("media", ())]
        if not media:
            return False
        kind = media[0][0]
        self._media_seen[kind] += 1
        if self._media_seen[kind] not in (21, 22):
            return False
        self._media_tests.append(example["messages"])
        return True

    # ---- chats

    def _with_persona(self, messages):
        persona = self.config.get("systemPrompt")
        if persona and messages[0]["role"] != "system":
            return [{"role": "system", "content": persona}, *messages]
        return messages

    def _render(self, messages, generate):
        kwargs = {
            "tokenize": False,
            "add_generation_prompt": generate,
            # Qwen3 and SmolLM3 otherwise open with a thinking block that the
            # training answers don't have. Other templates ignore it.
            "enable_thinking": False,
        }
        messages = [
            {
                "role": m["role"],
                "content": "\n".join(
                    filter(None, [MEDIA_MARK * len(m.get("media", ())), m["content"]])
                ),
            }
            for m in messages
        ]
        try:
            return self.tokenizer.apply_chat_template(messages, **kwargs)
        except Exception:
            if messages[0]["role"] != "system" or len(messages) < 2:
                raise
            # Some templates have no system role; it goes in the first turn.
            merged = {
                "role": messages[1]["role"],
                "content": f"{messages[0]['content']}\n\n{messages[1]['content']}",
            }
            return self.tokenizer.apply_chat_template([merged, *messages[2:]], **kwargs)

    def _encode(self, text):
        return self.tokenizer(text, add_special_tokens=False)["input_ids"]

    def _encode_chat(self, text, messages):
        """The ids of a rendered chat, and the pictures and recordings in it."""
        media = [r for m in messages for r in m.get("media", ())]
        if not media:
            return self._encode(text), media
        pieces = text.split(MEDIA_MARK)
        if len(pieces) != len(media) + 1:
            raise ValueError("the chat template left out a picture or recording")
        ids = self._encode(pieces[0])
        for piece, (_, _, count) in zip(pieces[1:], media):
            ids += [MEDIA_ID] * count + (self._encode(piece) if piece else [])
        return ids, media

    def _chat_samples(self, example, max_len):
        """One (ids, labels, soft, media) per answer, with the loss on the answer
        only. `soft` holds a teacher's probabilities by position, if any."""
        messages = self._with_persona(example["messages"])
        for i, message in enumerate(messages):
            if message["role"] != "assistant" or i == 0:
                continue
            if messages[i - 1]["role"] != "user":
                continue
            # A teacher only wrote the last answer of a longer chat.
            if example.get("taught") and i != len(messages) - 1:
                continue
            prefix = self._render(messages[:i], True)
            full = self._render(messages[: i + 1], False)
            if full.startswith(prefix):
                answer = full[len(prefix):]
            else:
                answer = message["content"] + self.tokenizer.eos_token
            if example.get("cut"):
                # Unfinished, so nothing may teach the model to end here.
                end = answer.rfind(message["content"])
                if end >= 0:
                    answer = answer[: end + len(message["content"])]
            prefix_ids, media = self._encode_chat(prefix, messages[:i])
            answer_ids = self._encode(answer)
            soft = {}
            if example.get("teacher") and self._teacher_share:
                if self._vocabulary is None:
                    self._vocabulary = Vocabulary(self.tokenizer)
                special = self.tokenizer.all_special_ids
                soft = soft_targets(
                    self._vocabulary,
                    answer_ids,
                    message["content"],
                    example["teacher"],
                    # The chat format's own end of turn, where it has one.
                    next(
                        (i for i in answer_ids if i in special),
                        self.tokenizer.eos_token_id,
                    ),
                )
            answer_ids = answer_ids[: max_len - 16]
            if media and len(prefix_ids) + len(answer_ids) > max_len:
                continue
            prefix_ids = prefix_ids[-(max_len - len(answer_ids)):]
            if example.get("teacher"):
                self._taught[0] += sum(p < len(answer_ids) for p in soft)
                # Without the chat format's own tokens, which no teacher wrote.
                written = len(self._encode(message["content"]))
                self._taught[1] += min(len(answer_ids), written)
            yield (
                prefix_ids + answer_ids,
                [-100] * len(prefix_ids) + answer_ids,
                {
                    len(prefix_ids) + p: chances
                    for p, chances in soft.items()
                    if p < len(answer_ids)
                },
                media,
            )

    # ---- fine-tuning

    def _setup_finetune(self, resume):
        import torch
        from accelerate import init_empty_weights
        from transformers import AutoConfig, AutoModelForCausalLM, AutoTokenizer

        reporter, config = self.reporter, self.config
        base = config["baseModel"]
        reporter.log(f"Checking {base}…")
        source = base
        if isinstance(self.storage, FolderStorage):
            local = os.path.join(os.path.dirname(self.storage.where), base.split("/")[-1])
            source = local if os.path.isdir(local) else base
        try:
            model_config = AutoConfig.from_pretrained(source, token=self.token)
            with init_empty_weights():
                empty = AutoModelForCausalLM.from_config(model_config)
            empty.tie_weights()
            size = sum(p.numel() for p in empty.parameters())
            del empty
        except Exception as e:
            raise LabError(
                f"Could not open {base}. Check the name, and accept its licence on "
                f"Hugging Face if it asks for that. ({str(e)[:300]})"
            )
        if size > MAX_PARAMS:
            raise LabError(f"{base} has {size / 1e9:.1f}B parameters; the limit is 8B.")
        reporter.info(params=size)

        self.tokenizer = AutoTokenizer.from_pretrained(source, token=self.token)
        if self.tokenizer.pad_token_id is None:
            self.tokenizer.pad_token = self.tokenizer.eos_token
        if not self.tokenizer.chat_template:
            self.tokenizer.chat_template = (
                "{% for m in messages %}{{ m['role'] + ': ' + m['content'] + '"
                + (self.tokenizer.eos_token or "")
                + "\n' }}{% endfor %}{% if add_generation_prompt %}{{ 'assistant: ' }}{% endif %}"
            )

        self.uses_adapter = size > FULL_TUNE_MAX_PARAMS
        self._source = source
        self._load_dtype = self.half if self.device == "cuda" else torch.float32
        reporter.log(
            f"Loading {base} ({size / 1e9:.2f}B parameters), "
            + ("in 4-bit with a trainable adapter" if self.uses_adapter else "trained whole")
        )
        if self.uses_adapter:
            self.model = self._load_4bit(source)
        else:
            again = self.training and not resume
            self.model = AutoModelForCausalLM.from_pretrained(
                self._finished_folder() if again else source,
                dtype=torch.float32,
                token=self.token,
            ).to(self.device)

        max_len = min(
            config["contextLength"],
            getattr(model_config, "max_position_embeddings", None) or 1 << 30,
        )
        samples, skipped = [], 0
        self._teacher_share = config.get("teacherPercent", 100) / 100
        self._vocabulary = None
        self._taught = [0, 0]
        for dataset in self.job["datasets"]:
            before = len(samples)
            for example in self._with_media(self._examples(dataset)):
                if self._keep_for_test(example):
                    continue
                try:
                    if "text" in example:
                        ids = self._encode(example["text"]) + [self.tokenizer.eos_token_id]
                        for start in range(0, len(ids), max_len):
                            piece = ids[start : start + max_len]
                            if len(piece) > 8:
                                samples.append((piece, piece, {}, []))
                    else:
                        samples.extend(self._chat_samples(example, max_len))
                except LabError:
                    raise
                except Exception:
                    skipped += 1
                if len(samples) >= 400_000:
                    break
            reporter.log(f"{dataset['name']}: {len(samples) - before:,} training samples")
            self._stop_if_asked()
        if self._taught[1] and self._teacher_share:
            share = 100 * self._taught[0] // self._taught[1]
            reporter.info(taughtPercent=share)
            reporter.log(
                f"The teacher's probabilities fit {share}% of its answers' tokens"
                + (
                    ". This model cuts words up differently, so the rest is learned "
                    "from the answers alone."
                    if share < 70
                    else "."
                )
            )
        if skipped:
            reporter.log(f"Skipped {skipped:,} examples the chat template refused.")
        if len(samples) < 4:
            raise LabError("There are fewer than 4 usable examples. Add more data first.")
        random.Random(config["seed"]).shuffle(samples)
        held_out = min(100, max(1, len(samples) * config["evalPercent"] // 100))
        if config["evalPercent"] == 0:
            held_out = 0
        self._val, self._train = samples[:held_out], samples[held_out:]
        self._batch = 8 if len(self._train) >= 64 else max(1, len(self._train) // 8)
        per_epoch = math.ceil(len(self._train) / self._batch)
        self._total = max(1, math.ceil(per_epoch * config["epochs"]))
        if config.get("maxSteps"):
            self._total = min(self._total, config["maxSteps"])
        self._rate = config.get("learningRate") or (2e-4 if self.uses_adapter else 1e-4)
        vram = torch.cuda.get_device_properties(0).total_memory / 1e9 if self.device == "cuda" else 4
        self._micro = max(1, min(self._batch, int((vram - size * 0.85 / 1e9) / 4)))
        reporter.info(trainSamples=len(self._train), contextLength=max_len)

        if self.uses_adapter and self.training and not resume:
            self._add_adapter(self._finished_folder())
            self._write_samples("before", 0)
            return
        if not resume:
            self._write_samples("before", 0)

        if self.uses_adapter:
            self._add_adapter(self._checkpoint_folder() if resume else None)
        elif resume:
            folder = self._checkpoint_folder()
            del self.model
            self.model = AutoModelForCausalLM.from_pretrained(
                folder, dtype=torch.float32
            ).to(self.device)

    def _load_4bit(self, source):
        import torch
        from transformers import AutoModelForCausalLM, BitsAndBytesConfig

        return AutoModelForCausalLM.from_pretrained(
            source,
            quantization_config=BitsAndBytesConfig(
                load_in_4bit=True,
                bnb_4bit_quant_type="nf4",
                bnb_4bit_use_double_quant=True,
                bnb_4bit_compute_dtype=self.half,
            ),
            dtype=self.half,
            device_map={"": 0},
            token=self.token,
        )

    def _add_adapter(self, folder):
        """A new adapter, or the one in `folder` to train further."""
        import torch
        from peft import LoraConfig, PeftModel, get_peft_model

        # peft's own k-bit preparation also moves the embeddings to 32-bit,
        # which costs an 8B model several GB a free T4 does not have.
        for param in self.model.parameters():
            param.requires_grad = False
            if param.ndim == 1 and param.is_floating_point():
                param.data = param.data.to(torch.float32)
        self.model.gradient_checkpointing_enable(
            gradient_checkpointing_kwargs={"use_reentrant": False}
        )
        self.model.enable_input_require_grads()
        if folder:
            self.model = PeftModel.from_pretrained(self.model, folder, is_trainable=True)
        else:
            rank = self.config["loraRank"]
            self.model = get_peft_model(
                self.model,
                LoraConfig(
                    r=rank,
                    lora_alpha=rank * 2,
                    lora_dropout=0.05,
                    target_modules="all-linear",
                    task_type="CAUSAL_LM",
                ),
            )

    # ---- from scratch

    def _setup_scratch(self, resume):
        import numpy as np
        import torch
        from transformers import AutoTokenizer, LlamaConfig, LlamaForCausalLM

        self._setup_memory()
        reporter, config = self.reporter, self.config
        shape = config["shape"]
        datasets = self.job["datasets"]

        folder = None
        if resume or self.training:
            folder = self._checkpoint_folder() if resume else self._finished_folder()
            self.tokenizer = AutoTokenizer.from_pretrained(folder)
        else:
            reporter.log(f"Building a tokenizer with {shape['vocab']:,} entries…")
            self.tokenizer = self._build_tokenizer(datasets, shape["vocab"])

        self._batch = 64
        self._total = config["maxSteps"]
        # Gentler the next time, so it keeps more of what it knows.
        self._rate = config.get("learningRate") or (3e-4 if self.training else 8e-4)
        context = config["contextLength"]
        self._context = context
        # Every step reads fresh text, up to what fits on Colab's disk easily.
        wanted = min(300_000_000, self._total * self._batch * context)
        seeing = sum(bool(d.get("senses")) for d in datasets)
        # A quarter of every step, when there are pictures or audio.
        self._media_share = self._batch // 4
        most = min(60_000, self._total * self._media_share) // max(1, seeing) + 1
        samples = []
        path = os.path.join(self.work, "tokens.bin")
        count, chats, texts = 0, 0, 0
        reporter.log("Reading and tokenizing the data…")
        with open(path, "wb") as out:
            share = wanted // max(1, len(datasets) - seeing) + 1
            for dataset in datasets:
                before = len(samples)
                taken, buffer, told = 0, [], time.time()

                def flush():
                    nonlocal taken, buffer
                    if not buffer:
                        return
                    encoded = self.tokenizer(buffer, add_special_tokens=False)["input_ids"]
                    for ids in encoded:
                        np.asarray(
                            ids + [self.tokenizer.eos_token_id], dtype=np.uint16
                        ).tofile(out)
                        taken += len(ids) + 1
                    buffer = []

                for example in self._with_media(self._examples(dataset)):
                    if self._keep_for_test(example):
                        continue
                    if any(m.get("media") for m in example.get("messages", ())):
                        samples.extend(self._chat_samples(example, context))
                        if len(samples) - before >= most:
                            break
                        continue
                    if "messages" in example:
                        chats += 1
                        text = self._render(self._with_persona(example["messages"]), False)
                        text = text.removesuffix(self.tokenizer.eos_token)
                    else:
                        texts += 1
                        text = example["text"]
                    buffer.append(text)
                    if len(buffer) >= 1000:
                        flush()
                        if time.time() - told > 20:
                            told = time.time()
                            reporter.log(f"{dataset['name']}: {taken:,} tokens so far")
                            self._stop_if_asked()
                        if taken >= share:
                            break
                flush()
                count += taken
                found = len(samples) - before
                reporter.log(
                    f"{dataset['name']}: "
                    + (f"{found:,} questions about files" if found else f"{taken:,} tokens")
                )
        if count < context * 4:
            raise LabError(
                f"That is only {count:,} tokens, too little to train on. Add a "
                "bigger dataset of text, such as TinyStories."
            )
        self.chat_mode = "chat" if chats > texts else "text"
        reporter.info(chatMode=self.chat_mode, trainTokens=count, contextLength=context)
        tokens = np.memmap(path, dtype=np.uint16, mode="r")
        held_out = max(context + 1, min(len(tokens) // 20, 200_000))
        self._train, self._val = tokens[:-held_out], tokens[-held_out:]
        if len(self._train) <= context + 1:
            self._train = tokens
        random.Random(config["seed"]).shuffle(samples)
        held_out = min(64, len(samples) // 20)
        self._media_val, self._media_train = samples[:held_out], samples[held_out:]
        if samples:
            reporter.info(trainSamples=len(self._media_train))

        if folder:
            # A finished model has no more than its shape says, so this also
            # covers a small one that is about to be a big one.
            self.model = self._load_whole(
                folder, torch.float16 if shape["params"] > FULL_TUNE_MAX_PARAMS else torch.float32
            )
            grown = [
                self.model.config.hidden_size,
                self.model.config.intermediate_size,
                self.model.config.num_hidden_layers,
            ]
            if grown != [shape["width"], shape["inner"], shape["layers"]]:
                was = self._size()
                self._write_samples("before", 0)
                self.model = grow(
                    self.model, shape, next(self.model.parameters()).dtype, self.device
                )
                reporter.log(
                    f"Grew from {was / 1e6:.1f}M to {self._size() / 1e6:.1f}M parameters"
                )
            elif not resume:
                self._write_samples("before", 0)
        else:
            self.model = LlamaForCausalLM(
                LlamaConfig(
                    vocab_size=len(self.tokenizer),
                    hidden_size=shape["width"],
                    intermediate_size=shape["inner"],
                    num_hidden_layers=shape["layers"],
                    num_attention_heads=shape["heads"],
                    num_key_value_heads=shape["heads"],
                    max_position_embeddings=context,
                    tie_word_embeddings=True,
                    bos_token_id=self.tokenizer.eos_token_id,
                    eos_token_id=self.tokenizer.eos_token_id,
                    pad_token_id=self.tokenizer.pad_token_id,
                )
            ).to(self.device)
            reporter.log(f"New model with {self._size() / 1e6:.1f}M parameters")
        reporter.info(params=self._size())
        self._plan_parts()

    def _size(self):
        return sum(p.numel() for p in self.model.parameters())

    def _setup_memory(self):
        import torch

        self._vram = (
            torch.cuda.get_device_properties(0).total_memory
            if self.device == "cuda"
            else 64_000_000_000
        )

    def _load_whole(self, folder, dtype):
        """Straight onto the GPU: a big model does not fit in Colab's memory."""
        from transformers import AutoModelForCausalLM

        where = {"device_map": {"": 0}} if self.device == "cuda" else {}
        return AutoModelForCausalLM.from_pretrained(folder, dtype=dtype, **where)

    def _finished_folder(self):
        """The model as the previous training left it."""
        if getattr(self, "_finished", None):
            return self._finished
        self.reporter.log("Fetching the trained model…")
        folder = self.storage.load(os.path.join(self.work, "finished"), checkpoint=False)
        if not any(
            os.path.exists(os.path.join(folder, name))
            for name in ("config.json", "adapter_config.json")
        ):
            raise LabError(
                f"The trained model is not in {self.storage.where} any more, so it "
                "can't be trained further. Use the token of the Hugging Face "
                "account that has it."
            )
        self._finished = folder
        return folder

    # ---- models too big to train in one go

    def _plan_parts(self):
        """Decides how many layers can be trained at once on this GPU.

        A weight being trained takes 16 bytes (itself, its gradient and two
        Adam averages, in 32-bit), one that only takes part 2. A model that
        doesn't fit is trained a group of layers at a time; its embeddings
        and norms always are.
        """
        shape, size = self.config["shape"], self._size()
        layers = len(self.model.model.layers)
        per_layer = sum(p.numel() for p in self.model.model.layers[0].parameters())
        room = self._vram - 3_500_000_000
        self._parts, free = 1, self._vram - size * 16
        if size * 16 > room:
            most = (room - 2 * size) / 14 - (size - layers * per_layer)
            at_once = int(most // per_layer)
            if at_once < 1:
                raise LabError(
                    f"A model of {size / 1e9:.1f}B parameters does not fit on this GPU. "
                    "Choose a bigger one under Runtime > Change runtime type, or a "
                    "smaller size in the AI Lab tab."
                )
            self._parts = min(self._total, math.ceil(layers / at_once))
            free = 3_500_000_000
            self.reporter.log(
                f"This GPU can train {at_once} of the {layers} layers at once, so they "
                f"take turns: {self._parts} groups, one after the other"
            )
        if size > FULL_TUNE_MAX_PARAMS:
            self.model.gradient_checkpointing_enable(
                gradient_checkpointing_kwargs={"use_reentrant": False}
            )
        fits = int(
            free * 2.2 / (shape["width"] * shape["layers"] * self._context * 60)
        )
        self._micro = max(1, min(self._batch, 1 << max(0, int(math.log2(max(1, fits))))))

    def _part_at(self, step):
        """(number, first step, step after the last) of the part `step` is in."""
        parts = getattr(self, "_parts", 1)
        bounds = [self._total * i // parts for i in range(parts + 1)]
        part = next((i for i in range(parts) if step < bounds[i + 1]), parts - 1)
        return part, bounds[part], bounds[part + 1]

    def _choose_part(self, part):
        """Makes the layers of one part trainable and freezes the others."""
        import torch

        layers = self.model.model.layers
        first, last = (len(layers) * i // self._parts for i in (part, part + 1))
        chosen = range(first, last)
        # Freezing first makes the room the next ones need.
        for wanted in (False, True):
            for name, param in self.model.named_parameters():
                layer = re.search(r"\.layers\.(\d+)\.", name)
                trained = param.ndim < 2 or not layer or int(layer[1]) in chosen
                if trained == wanted:
                    param.requires_grad = trained
                    param.grad = None
                    param.data = param.data.to(torch.float32 if trained else torch.float16)

    def _build_tokenizer(self, datasets, vocab):
        from tokenizers import Tokenizer, decoders, models, pre_tokenizers, trainers
        from transformers import PreTrainedTokenizerFast

        def texts():
            for dataset in datasets:
                # Every picture or recording comes along with its text here.
                most = 2_000 if dataset.get("senses") else 60_000 // len(datasets)
                for i, example in enumerate(self._examples(dataset)):
                    if i >= most:
                        break
                    if "text" in example:
                        yield example["text"]
                    else:
                        for message in example["messages"]:
                            yield message["content"]

        raw = Tokenizer(models.BPE())
        raw.pre_tokenizer = pre_tokenizers.ByteLevel(add_prefix_space=False)
        raw.decoder = decoders.ByteLevel()
        raw.train_from_iterator(
            texts(),
            trainers.BpeTrainer(
                vocab_size=vocab,
                special_tokens=SPECIAL_TOKENS,
                initial_alphabet=pre_tokenizers.ByteLevel.alphabet(),
                show_progress=False,
            ),
        )
        tokenizer = PreTrainedTokenizerFast(
            tokenizer_object=raw,
            bos_token="<|endoftext|>",
            eos_token="<|endoftext|>",
            pad_token="<|endoftext|>",
            clean_up_tokenization_spaces=False,
        )
        tokenizer.chat_template = SCRATCH_CHAT_TEMPLATE
        return tokenizer

    # ---- batches

    def _batch_at(self, step):
        """The samples of one step. Only depends on the seed and the step, so
        a resumed run carries on exactly where it stopped."""
        rng = random.Random(f"{self.config['seed']}:{step}")
        if self.kind == "scratch":
            last = len(self._train) - self._context - 1
            media = self._media_share if self._media_train else 0
            return [rng.randrange(0, last + 1) for _ in range(self._batch - media)] + [
                rng.choice(self._media_train) for _ in range(media)
            ]
        per_epoch = math.ceil(len(self._train) / self._batch)
        epoch, index = divmod(step, per_epoch)
        if getattr(self, "_order_epoch", None) != epoch:
            self._order = list(range(len(self._train)))
            random.Random(f"{self.config['seed']}:epoch{epoch}").shuffle(self._order)
            self._order_epoch = epoch
        return [
            self._train[i]
            for i in self._order[index * self._batch : (index + 1) * self._batch]
        ]

    def _tensors(self, items, source=None):
        import numpy as np
        import torch

        if isinstance(items[0], int):
            source = self._train if source is None else source
            ids = torch.stack(
                [
                    torch.from_numpy(source[i : i + self._context + 1].astype(np.int64))
                    for i in items
                ]
            )
            return ids.to(self.device), None, ids.to(self.device), None, []
        longest = max(len(ids) for ids, *_ in items)
        pad = self.tokenizer.pad_token_id
        ids = torch.tensor([i + [pad] * (longest - len(i)) for i, *_ in items])
        labels = torch.tensor([l + [-100] * (longest - len(l)) for _, l, *_ in items])
        mask = torch.tensor([[1] * len(i) + [0] * (longest - len(i)) for i, *_ in items])
        return (
            ids.to(self.device),
            mask.to(self.device),
            labels.to(self.device),
            self._soft_tensors([soft for _, _, soft, _ in items]),
            [ref for *_, media in items for ref in media],
        )

    def _soft_tensors(self, softs):
        """(rows, columns, token ids, probabilities) of every position with a
        teacher, padded with probability 0. None when there are none."""
        import torch

        taught = [(b, p, c) for b, soft in enumerate(softs) for p, c in soft.items()]
        if not taught:
            return None
        width = max(len(c) for _, _, c in taught)
        fill = [0] * width
        return tuple(
            torch.tensor(values, device=self.device)
            for values in (
                [b for b, _, _ in taught],
                # The loss looks at what comes after each token.
                [p - 1 for _, p, _ in taught],
                [([*c] + fill)[:width] for _, _, c in taught],
                [([*c.values()] + [0.0] * width)[:width] for _, _, c in taught],
            )
        )

    def _soft_loss(self, logits, targets, wanted, soft):
        """The loss where a teacher is followed for some of the tokens.

        The teacher only names its likeliest tokens, so everything else is one
        leftover lump on both sides. That compares the two distributions
        without making up what the teacher did not say.
        """
        import torch.nn.functional as F

        rows, columns, ids, chances = soft
        order = (wanted.flatten().cumsum(0) - 1).view_as(wanted)[rows, columns]
        logp = F.log_softmax(logits, dim=-1)
        plain = -logp.gather(1, targets.unsqueeze(1)).squeeze(1)
        named = logp[order.unsqueeze(1), ids]
        leftover = (1 - chances.sum(1)).clamp_min(0)
        others = (1 - (named.exp() * (chances > 0)).sum(1)).clamp_min(1e-6).log()
        follow = -(chances * named).sum(1) - leftover * others
        return plain.sum() + self._teacher_share * (follow - plain[order]).sum()

    def _loss(self, ids, mask, labels, soft, media):
        """Summed loss and the number of tokens it covers."""
        import torch
        import torch.nn.functional as F

        read = ids[:, :-1]
        with torch.autocast(
            self.device, dtype=self.half, enabled=self.device == "cuda"
        ):
            logits = self.model(
                **({"inputs_embeds": self._embed(read, media)} if media else {"input_ids": read}),
                attention_mask=None if mask is None else mask[:, :-1],
                use_cache=False,
            ).logits
        targets = labels[:, 1:]
        wanted = targets != -100
        chosen, answers = logits[wanted].float(), targets[wanted]
        if soft is None:
            total = F.cross_entropy(chosen, answers, reduction="sum")
        else:
            total = self._soft_loss(chosen, answers, wanted, soft)
        return total, int(wanted.sum())

    def _validate(self):
        import torch

        if self.kind == "scratch":
            last = len(self._val) - self._context - 1
            count = min(64, max(1, last // self._context + 1))
            items = [min(last, i * self._context) for i in range(count)]
            groups = [(items, self._val), (self._media_val, None)]
        else:
            groups = [(self._val, None)]
        if not any(items for items, _ in groups):
            return None
        self.model.eval()
        loss = tokens = 0
        with torch.no_grad():
            for items, source in groups:
                for i in range(0, len(items), self._micro):
                    part, n = self._loss(*self._tensors(items[i : i + self._micro], source))
                    loss += float(part)
                    tokens += n
        self.model.train()
        return loss / max(1, tokens)

    # ---- the loop

    def _stop_if_asked(self):
        if self.reporter.stop_requested:
            raise LabStopped(self.reporter.stop_reason or "Stopped from the dashboard.")

    def _rate_at(self, step):
        _, start, end = self._part_at(step)
        step, total = step - start, end - start
        warmup = max(1, min(200, total // 20))
        if step < warmup:
            return self._rate * (step + 1) / warmup
        progress = (step - warmup) / max(1, total - warmup)
        return self._rate * (0.1 + 0.45 * (1 + math.cos(math.pi * min(1, progress))))

    def _optimizer(self, part):
        import torch

        if self.kind == "scratch":
            self._choose_part(part)
        params = [p for p in self.model.parameters() if p.requires_grad]
        groups = [
            {"params": [p for p in params if p.ndim >= 2], "weight_decay": 0.01},
            {"params": [p for p in params if p.ndim < 2], "weight_decay": 0.0},
        ]
        if self.senses:
            projectors = list(self.senses.parameters())
            params += projectors
            groups.append(
                {"params": projectors, "weight_decay": 0.01, "boost": self._sense_boost}
            )
        optimizer = torch.optim.AdamW(
            groups,
            lr=self._rate,
            betas=(0.9, 0.95) if self.kind == "scratch" else (0.9, 0.999),
        )
        return params, optimizer

    def _loop(self, resume):
        import torch

        reporter = self.reporter
        scaler = torch.amp.GradScaler(
            self.device,
            enabled=self.device == "cuda" and self.half == torch.float16,
        )
        step, state = 0, {}
        if resume:
            folder = self._checkpoint_folder()
            with open(os.path.join(folder, "state.json"), encoding="utf-8") as f:
                state = json.load(f)
            step = state["step"]
        parts = getattr(self, "_parts", 1)
        part = self._part_at(step)[0]
        params, optimizer = self._optimizer(part)
        # What it saved fits only the layers that were being trained. Another
        # GPU may divide them differently.
        if resume and [state.get("part", 0), state.get("parts", 1)] == [part, parts]:
            saved = torch.load(
                os.path.join(folder, "optimizer.pt"),
                map_location=self.device,
                weights_only=True,
            )
            optimizer.load_state_dict(saved["optimizer"])
            scaler.load_state_dict(saved["scaler"])
            del saved
        if resume:
            reporter.log(f"Carrying on from step {step:,} of {self._total:,}")
        reporter.state("training", step=step, total=self._total, flush=True)
        reporter.log(
            f"Training for {self._total:,} steps, {self._batch} samples a step "
            f"({self._micro} at a time)"
        )
        started = time.time()
        limit = self.config["maxMinutes"] * 60
        # Runs made before this setting existed have no value for it.
        save_every = self.config.get("checkpointSteps") or 250
        check_every = max(10, self._total // 20)
        report_every = max(1, min(10, self._total // 100))
        window_loss = window_tokens = 0
        window_start = time.time()
        self.model.train()
        while step < self._total:
            if self._part_at(step)[0] != part:
                part = self._part_at(step)[0]
                del params, optimizer
                if self.device == "cuda":
                    torch.cuda.empty_cache()
                params, optimizer = self._optimizer(part)
                reporter.log(f"Now training layer group {part + 1} of {parts}")
            for group in optimizer.param_groups:
                group["lr"] = self._rate_at(step) * group.get("boost", 1)
            items = self._batch_at(step)
            try:
                loss, tokens = self._one_step(items, params, optimizer, scaler)
            except torch.cuda.OutOfMemoryError:
                if self._micro == 1:
                    raise
                self._micro = max(1, self._micro // 2)
                optimizer.zero_grad(set_to_none=True)
                torch.cuda.empty_cache()
                reporter.log(f"Short on GPU memory: now {self._micro} samples at a time")
                continue
            if not math.isfinite(loss):
                raise LabError(
                    "Training became unstable (the loss is no longer a number). "
                    "Start a new run with a lower learning rate."
                )
            step += 1
            window_loss += loss
            window_tokens += tokens
            reporter.state(step=step)
            if step % report_every == 0 or step == self._total:
                spent = max(1e-6, time.time() - window_start)
                point = {
                    "step": step,
                    "loss": round(window_loss / max(1, window_tokens), 4),
                    "lr": optimizer.param_groups[0]["lr"],
                    "tokensPerSecond": round(window_tokens / spent),
                }
                if self.device == "cuda":
                    point["gpuGb"] = round(torch.cuda.max_memory_allocated() / 1e9, 1)
                reporter.metric(**point)
                window_loss = window_tokens = 0
                window_start = time.time()
            if step % check_every == 0 or step == self._total:
                value = self._validate()
                if value is not None:
                    reporter.metric(step=step, valLoss=round(value, 4))
                if self.kind == "scratch" and step < self._total:
                    self._write_samples("during", step, 2)
                window_start = time.time()

            stopped = reporter.stop_requested
            timed_out = time.time() - started > limit
            due = step % save_every == 0
            if reporter.taken_over:
                # The newer notebook owns the repo's checkpoint now.
                self._stop_if_asked()
            if step < self._total and (stopped or timed_out or due):
                self._save_checkpoint(step, part, optimizer, scaler)
                window_start = time.time()
                if stopped:
                    self._stop_if_asked()
                if timed_out:
                    reporter.log(
                        "The time limit for one session was reached. Run the "
                        "notebook again to carry on."
                    )
                    reporter.state("paused", flush=True)
                    return
        self._finish(step)

    def _one_step(self, items, params, optimizer, scaler):
        import torch

        # Pieces of text are all one length, questions are not.
        groups = [[i for i in items if isinstance(i, int) == piece] for piece in (True, False)]
        batches = [
            self._tensors(group[i : i + self._micro])
            for group in groups
            for i in range(0, len(group), self._micro)
        ]
        covered = sum(int((labels[:, 1:] != -100).sum()) for _, _, labels, *_ in batches)
        total = 0.0
        for batch in batches:
            loss, _ = self._loss(*batch)
            scaler.scale(loss / max(1, covered)).backward()
            total += float(loss.detach())
        scaler.unscale_(optimizer)
        torch.nn.utils.clip_grad_norm_(params, 1.0)
        scaler.step(optimizer)
        scaler.update()
        optimizer.zero_grad(set_to_none=True)
        return total, covered

    # ---- saving

    def _checkpoint_folder(self):
        if not getattr(self, "_checkpoint", None):
            self.reporter.log("Fetching the last checkpoint…")
            self._checkpoint = self.storage.load(
                os.path.join(self.work, "resume"), checkpoint=True
            )
        return self._checkpoint

    def _write_folder(self, name):
        folder = os.path.join(self.work, name)
        shutil.rmtree(folder, ignore_errors=True)
        # Small files, as each one passes through Colab's memory whole.
        self.model.save_pretrained(folder, max_shard_size="2GB")
        self.tokenizer.save_pretrained(folder)
        if self.senses:
            self._save_senses(folder)
        return folder

    def _save_senses(self, folder):
        from safetensors.torch import save_file

        save_file(
            {k: v.detach().cpu().contiguous() for k, v in self.senses.state_dict().items()},
            os.path.join(folder, "senses.safetensors"),
        )
        first = next(iter(self.senses.values()))
        about = {
            "senses": list(self.senses),
            "hidden": first[1].out_features,
            "width": first[3].out_features,
            "scale": self._sense_scale,
            "encoders": {"image": IMAGE_ENCODER, "audio": AUDIO_ENCODER},
        }
        with open(os.path.join(folder, "senses.json"), "w", encoding="utf-8") as f:
            json.dump(about, f, indent=1)

    def _save_checkpoint(self, step, part, optimizer, scaler):
        import torch

        self.reporter.log(f"Saving a checkpoint at step {step:,}…")
        folder = self._write_folder("checkpoint")
        torch.save(
            {"optimizer": optimizer.state_dict(), "scaler": scaler.state_dict()},
            os.path.join(folder, "optimizer.pt"),
        )
        with open(os.path.join(folder, "state.json"), "w", encoding="utf-8") as f:
            json.dump(
                {
                    "step": step,
                    "run": self.job["id"],
                    "training": self.training,
                    "part": part,
                    "parts": getattr(self, "_parts", 1),
                },
                f,
            )
        try:
            self.storage.save(folder, checkpoint=True)
            self.reporter.info(checkpointStep=step)
        except Exception as e:
            self.reporter.log(f"That checkpoint could not be uploaded: {str(e)[:300]}")

    def _finish(self, step):
        reporter = self.reporter
        reporter.state("saving", step=step, flush=True)
        self._ready_to_generate()
        if self.kind == "scratch" and self._size() > FULL_TUNE_MAX_PARAMS:
            self.model.half()
        folder = self._write_folder("final")
        with open(os.path.join(folder, "README.md"), "w", encoding="utf-8") as f:
            f.write(self._model_card())
        with open(os.path.join(folder, "luma_run.json"), "w", encoding="utf-8") as f:
            json.dump({"run": self.job["id"], "config": self.config}, f, indent=1)
        reporter.log(f"Uploading the finished model to {self.storage.where}…")
        for attempt in range(4):
            try:
                self.storage.save(folder, checkpoint=False)
                break
            except Exception as e:
                reporter.log(f"Upload failed, trying again: {str(e)[:200]}")
                time.sleep(15 * (attempt + 1))
        else:
            raise LabError(
                f"The model is trained but could not be uploaded. It is still in "
                f"{folder} in this Colab session: download it before closing."
            )
        self.storage.drop_checkpoint()
        self._write_samples("after", step)
        self.finished = True
        reporter.state("done", step=step, flush=True)
        reporter.log("Done.")

    def _model_card(self):
        config = self.config
        head = ["---", "library_name: " + ("peft" if self.uses_adapter else "transformers")]
        if self.kind == "finetune":
            head.append(f"base_model: {config['baseModel']}")
        head += ["tags: [luma-ai-lab]", "---", "", f"# {config['name']}", ""]
        if self.kind == "finetune":
            head.append(
                f"Fine-tuned from [{config['baseModel']}]"
                f"(https://huggingface.co/{config['baseModel']}); that model's "
                "licence applies."
            )
        else:
            head.append("Trained from scratch, with its own tokenizer.")
        names = [name for r in config.get("history") or [] for name in r["data"]]
        names += [d.get("hubId") or d["name"] for d in self.job["datasets"]]
        names = ", ".join(dict.fromkeys(names))
        head += ["", f"Data: {names}", ""]
        teachers = sorted(
            {d["teacher"]["model"] for d in self.job["datasets"] if d.get("teacher")}
        )
        if teachers:
            head += [f"Distilled from: {', '.join(teachers)}", ""]
        if self.senses:
            kinds = " and ".join({"image": "pictures", "audio": "audio"}[s] for s in self.senses)
            head += [
                f"Takes in text, {kinds}. Loaded the usual way it reads text only: "
                f"`senses.safetensors` turns what {IMAGE_ENCODER} and {AUDIO_ENCODER} make of "
                "a file into its input, which the luma AI Lab notebook does.",
                "",
            ]
        return "\n".join(head)

    # ---- generating

    def _ready_to_generate(self):
        self.model.eval()
        if hasattr(self.model, "gradient_checkpointing_disable"):
            self.model.gradient_checkpointing_disable()
        self.model.config.use_cache = True

    def _prompt_ids(self, messages):
        import torch

        room = getattr(self.model.config, "max_position_embeddings", None) or 8192
        longest = max(8, min(room, 8192) // 2)
        media = []
        if self.chat_mode == "text" and not any(m.get("media") for m in messages):
            ids = self._encode(messages[-1]["content"])
        else:
            while True:
                chat = self._with_persona(messages)
                ids, media = self._encode_chat(self._render(chat, True), chat)
                if not media or len(ids) <= longest or len(messages) < 3:
                    break
                # A picture can't be cut in half, so the oldest question goes.
                messages = messages[2:]
        if not media:
            ids = ids[-longest:] or [self.tokenizer.eos_token_id]
        elif len(ids) > room - 16:
            raise LabError("That is more than this model can take in at once.")
        return torch.tensor([ids], device=self.model.device), room - len(ids), media

    def _generate(self, model, messages, max_tokens, temperature, streamer=None, stop=None):
        import torch

        ids, room, media = self._prompt_ids(messages)
        options = (
            {"do_sample": True, "temperature": temperature, "top_p": 0.9}
            if temperature > 0
            else {"do_sample": False}
        )
        ends = {self.tokenizer.eos_token_id}
        configured = getattr(model.generation_config, "eos_token_id", None)
        if configured is not None:
            ends.update(configured if isinstance(configured, list) else [configured])
        with torch.no_grad(), torch.autocast(
            self.device, dtype=self.half, enabled=self.device == "cuda"
        ):
            out = model.generate(
                **({"inputs_embeds": self._embed(ids, media)} if media else {"input_ids": ids}),
                attention_mask=torch.ones_like(ids),
                max_new_tokens=max(1, min(max_tokens, room)),
                repetition_penalty=1.1,
                pad_token_id=self.tokenizer.pad_token_id,
                eos_token_id=sorted(ends),
                streamer=streamer,
                stopping_criteria=stop,
                **options,
            )
        # Without input ids, what comes back is the answer alone.
        answer = out[0] if media else out[0][ids.shape[1]:]
        return self.tokenizer.decode(answer, skip_special_tokens=True).strip()

    def _write_samples(self, label, step, limit=6):
        tests = [
            (prompt, [{"role": "user", "content": prompt}])
            for prompt in (self.config.get("testPrompts") or [])[:limit]
        ]
        # Before training there is nothing yet that could look or listen.
        for chat in self._media_tests if self.senses and label != "before" else ():
            end = next(i for i, m in enumerate(chat) if m["role"] == "assistant")
            kinds = [k for m in chat[:end] for k, _, _ in m.get("media", ())]
            name = " and ".join({"image": "picture", "audio": "recording"}[k] for k in kinds)
            number = self._media_tests.index(chat) + 1
            prompt = f"[{name}, test {number}] {chat[end - 1]['content']}"
            answer = chat[end]["content"][:600]
            tests.append((f"{prompt}\nThe dataset says: {answer}", chat[:end]))
        if not tests:
            return
        training = self.model.training
        self.model.eval()
        for prompt, chat in tests:
            if self.reporter.stop_requested:
                break
            try:
                text = self._generate(self.model, chat, 160, 0)
                self.reporter.sample(label, prompt, text, step)
            except Exception as e:
                self.reporter.log(f"Could not answer a test prompt: {str(e)[:200]}")
                break
        self.model.train(training)

    # ---- test chat

    def _load_finished(self):
        """Loads the finished model in a session that did not train it."""
        import torch
        from transformers import AutoTokenizer

        if self.storage is None:
            self.storage = HubStorage(self.token, self.config["repoName"], self.job["id"])
        self.device = "cuda" if torch.cuda.is_available() else "cpu"
        modern = self.device == "cuda" and torch.cuda.get_device_capability()[0] >= 8
        self.half = torch.bfloat16 if modern else torch.float16
        self._load_dtype = self.half if self.device == "cuda" else torch.float32
        self.chat_mode = (self.job.get("info") or {}).get("chatMode", "chat")
        folder = self.storage.load(os.path.join(self.work, "finished"), checkpoint=False)
        self.tokenizer = AutoTokenizer.from_pretrained(folder)
        self._source = self.config.get("baseModel")
        self.uses_adapter = os.path.exists(os.path.join(folder, "adapter_config.json"))
        if self.uses_adapter:
            from peft import PeftModel

            self.model = PeftModel.from_pretrained(self._load_4bit(self._source), folder)
        else:
            self.model = self._load_whole(folder, self._load_dtype).to(self.device)
        self._setup_senses(folder, finished=True)
        self._ready_to_generate()
        self.finished = True

    def _take_in(self, messages, base):
        """The chat's messages, with the pictures and audio the page sent along
        made ready for the model. The original model only gets the text."""
        taken = []
        for message in messages:
            clean = {"role": message["role"], "content": message["content"]}
            files = [] if base else message.get("media") or []
            if any(not self.senses or f["kind"] not in self.senses for f in files):
                raise LabError("This model did not learn to take in that kind of file.")
            if files:
                clean["media"] = self._encode_media(
                    [
                        (f["kind"], self._decode(f["kind"], base64.b64decode(f["data"]), cut=True))
                        for f in files
                    ]
                )
            taken.append(clean)
        return taken

    def _answer(self, request):
        from transformers import StoppingCriteria, StoppingCriteriaList, TextIteratorStreamer

        lab, cancelled = self, threading.Event()

        class Cancelled(StoppingCriteria):
            def __call__(self, input_ids, scores, **kwargs):
                return cancelled.is_set()

        model, context = self.model, None
        if request.get("base") and self.kind == "finetune":
            if self.uses_adapter:
                context = self.model.disable_adapter()
            else:
                if self.base_model is None:
                    from transformers import AutoModelForCausalLM

                    self.base_model = AutoModelForCausalLM.from_pretrained(
                        self._source, dtype=self._load_dtype, token=self.token
                    ).to(self.device).eval()
                model = self.base_model
        streamer = TextIteratorStreamer(
            self.tokenizer, skip_prompt=True, skip_special_tokens=True, timeout=300
        )
        problem = []

        def work():
            try:
                lab._generate(
                    model,
                    lab._take_in(request["messages"], request.get("base")),
                    request["maxTokens"],
                    request["temperature"],
                    streamer,
                    StoppingCriteriaList([Cancelled()]),
                )
            except Exception as e:
                problem.append(lab.reporter.scrub(e)[:300])
                streamer.end()

        if context:
            context.__enter__()
        started, sent, text, pieces = time.time(), 0.0, "", 0
        try:
            thread = threading.Thread(target=work, daemon=True)
            thread.start()
            for piece in streamer:
                text += piece
                pieces += 1
                if time.time() - sent > 0.8:
                    sent = time.time()
                    try:
                        answer = self.server.post(
                            "chat/reply", {"id": request["id"], "text": text, "done": False}
                        )
                        if answer.get("cancel"):
                            cancelled.set()
                    except (LabError, requests.RequestException, ValueError):
                        pass
            thread.join()
        finally:
            if context:
                context.__exit__(None, None, None)
        body = {
            "id": request["id"],
            "text": text.strip(),
            "done": True,
            "seconds": round(time.time() - started, 1),
            "tokens": pieces,
        }
        if problem:
            body["error"] = problem[0]
        for attempt in range(3):
            try:
                self.server.post("chat/reply", body)
                return
            except (LabError, requests.RequestException, ValueError):
                time.sleep(attempt + 1)

    def chat(self):
        """Answers the dashboard's test chat until it has been quiet a while."""
        minutes = self.config["chatMinutes"]
        if not minutes:
            return
        try:
            if not self.finished:
                if self.job.get("status") != "done":
                    print("There is no finished model to chat with yet.")
                    return
                self._load_finished()
            self._ready_to_generate()
        except LabError as e:
            self.reporter.log(str(e))
            return
        except Exception as e:
            traceback.print_exc()
            self.reporter.log(f"Could not load the model to chat: {str(e)[:300]}")
            return
        self.reporter.log(f"Test chat is open. It closes after {minutes} quiet minutes.")
        quiet_since = time.time()
        try:
            while time.time() - quiet_since < minutes * 60:
                try:
                    answer = self.server.post("chat/next", {}, timeout=45)
                except (LabError, requests.RequestException, ValueError):
                    time.sleep(5)
                    continue
                if answer.get("stop"):
                    break
                if answer.get("request"):
                    self._answer(answer["request"])
                    quiet_since = time.time()
        except KeyboardInterrupt:
            pass
        try:
            self.server.post("chat/close", {})
        except (LabError, requests.RequestException, ValueError):
            pass
        self.reporter.log("Test chat closed.")
        self.reporter.send()


def open_lab(server_url, run_code, token=None, storage_dir=None, work_dir="/content/luma_lab"):
    server = Server(server_url, run_code)
    lab = Lab(server, token=token, work_dir=work_dir)
    if storage_dir:
        lab.storage = FolderStorage(storage_dir, lab.config["repoName"], lab.job["id"])
    return lab
