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

Checkpoints and the finished model go to a private Hugging Face repo. The
Hugging Face token is only used here; it is never sent to the luma server.
"""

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


class LabError(Exception):
    """A problem the user can act on; shown as is, without a traceback."""


class LabStopped(Exception):
    """The dashboard's Stop button, or a newer notebook on the same run."""


# ---------------------------------------------------------------- examples


def to_example(row):
    """Turns a dataset row into {"messages": [...]} or {"text": "..."}.

    Returns None for a row that holds neither. The luma server applies the
    same rules to uploaded files (ai_lab_dataset.dart).
    """
    if not isinstance(row, dict):
        return None
    chat = row.get("messages") or row.get("conversations")
    if isinstance(chat, list):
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
            if not isinstance(content, str) or not content.strip():
                return None
            messages.append({"role": role, "content": content.strip()})
        if not any(m["role"] == "assistant" for m in messages):
            return None
        return {"messages": messages}

    def first(*names):
        for name in names:
            value = row.get(name)
            if isinstance(value, str) and value.strip():
                return value.strip()
        return None

    prompt = first(
        "prompt", "instruction", "question", "query", "inputs", "problem", "user"
    )
    answer = first(
        "response",
        "completion",
        "output",
        "answer",
        "targets",
        "solution",
        "generated_solution",
        "assistant",
    )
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
            return False
        if self.MARKER in files:
            path = self.api.hf_hub_download(self.repo, self.MARKER, force_download=True)
            with open(path, encoding="utf-8") as f:
                if json.load(f).get("run") == self.run_id:
                    return "checkpoint/state.json" in files
        raise LabError(
            f"{self.repo} already exists on Hugging Face and belongs to something "
            "else. Rename or delete it there, or make a new run."
        )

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
            self.api.upload_folder(
                repo_id=self.repo, folder_path=folder, commit_message="finished model"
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
        return os.path.exists(os.path.join(self.where, "checkpoint", "state.json"))

    def save(self, folder, checkpoint):
        target = os.path.join(self.where, "checkpoint") if checkpoint else self.where
        if checkpoint and os.path.isdir(target):
            shutil.rmtree(target)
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
            resume = self.storage.prepare()
            reporter.info(gpu=gpu, repo=self.storage.repo)
            reporter.log(f"Hardware: {gpu}. Saving to {self.storage.where}")
            random.seed(self.config["seed"])
            torch.manual_seed(self.config["seed"])
            if self.kind == "scratch":
                self._setup_scratch(resume)
            else:
                self._setup_finetune(resume)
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
        except Exception as e:
            raise LabError(f"Could not open {dataset['hubId']}: {str(e)[:300]}")
        limit = dataset.get("maxExamples") or None
        for i, row in enumerate(stream):
            if limit and i >= limit:
                break
            yield row

    def _examples(self, dataset):
        seen = kept = 0
        for row in self._rows(dataset):
            seen += 1
            example = to_example(row)
            if example:
                kept += 1
                if dataset.get("teacher"):
                    example.update({k: row[k] for k in ("teacher", "cut") if k in row})
                    example["taught"] = True
                yield example
            elif seen == 50 and kept == 0:
                raise LabError(f"{dataset['name']}: {row_problem(row)}.")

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

    def _chat_samples(self, example, max_len):
        """One (ids, labels, soft) triple per answer, with the loss on the answer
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
            prefix_ids = self._encode(prefix)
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
            self.model = AutoModelForCausalLM.from_pretrained(
                source, dtype=torch.float32, token=self.token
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
            for example in self._examples(dataset):
                try:
                    if "text" in example:
                        ids = self._encode(example["text"]) + [self.tokenizer.eos_token_id]
                        for start in range(0, len(ids), max_len):
                            piece = ids[start : start + max_len]
                            if len(piece) > 8:
                                samples.append((piece, piece, {}))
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

        if not resume:
            self._write_samples("before", 0)

        if self.uses_adapter:
            self._add_adapter(resume)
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

    def _add_adapter(self, resume):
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
        if resume:
            self.model = PeftModel.from_pretrained(
                self.model, self._checkpoint_folder(), is_trainable=True
            )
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

        reporter, config = self.reporter, self.config
        shape = config["shape"]
        datasets = self.job["datasets"]

        if resume:
            folder = self._checkpoint_folder()
            self.tokenizer = AutoTokenizer.from_pretrained(folder)
        else:
            reporter.log(f"Building a tokenizer with {shape['vocab']:,} entries…")
            self.tokenizer = self._build_tokenizer(datasets, shape["vocab"])

        self._batch = 64
        self._total = config["maxSteps"]
        self._rate = config.get("learningRate") or 8e-4
        context = config["contextLength"]
        self._context = context
        # Every step reads fresh text, up to what fits on Colab's disk easily.
        wanted = min(300_000_000, self._total * self._batch * context)
        path = os.path.join(self.work, "tokens.bin")
        count, chats, texts = 0, 0, 0
        reporter.log("Reading and tokenizing the data…")
        with open(path, "wb") as out:
            share = wanted // len(datasets) + 1
            for dataset in datasets:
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

                for example in self._examples(dataset):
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
                reporter.log(f"{dataset['name']}: {taken:,} tokens")
        if count < context * 4:
            raise LabError(
                f"That is only {count:,} tokens, too little to train on. Add a "
                "bigger dataset, such as TinyStories."
            )
        self.chat_mode = "chat" if chats > texts else "text"
        reporter.info(chatMode=self.chat_mode, trainTokens=count, contextLength=context)
        tokens = np.memmap(path, dtype=np.uint16, mode="r")
        held_out = max(context + 1, min(len(tokens) // 20, 200_000))
        self._train, self._val = tokens[:-held_out], tokens[-held_out:]
        if len(self._train) <= context + 1:
            self._train = tokens

        if resume:
            self.model = LlamaForCausalLM.from_pretrained(folder, dtype=torch.float32)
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
            )
        self.model.to(self.device)
        size = sum(p.numel() for p in self.model.parameters())
        reporter.info(params=size)
        reporter.log(f"New model with {size / 1e6:.1f}M parameters")
        vram = torch.cuda.get_device_properties(0).total_memory / 1e9 if self.device == "cuda" else 4
        fits = int(vram * 2.2e9 / (shape["width"] * shape["layers"] * context * 60))
        self._micro = max(1, min(self._batch, 1 << max(0, int(math.log2(max(1, fits))))))

    def _build_tokenizer(self, datasets, vocab):
        from tokenizers import Tokenizer, decoders, models, pre_tokenizers, trainers
        from transformers import PreTrainedTokenizerFast

        def texts():
            for dataset in datasets:
                for i, example in enumerate(self._examples(dataset)):
                    if i >= 60_000 // len(datasets):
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
            return [rng.randrange(0, last + 1) for _ in range(self._batch)]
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

        if self.kind == "scratch":
            source = self._train if source is None else source
            ids = torch.stack(
                [
                    torch.from_numpy(source[i : i + self._context + 1].astype(np.int64))
                    for i in items
                ]
            )
            return ids.to(self.device), None, ids.to(self.device), None
        longest = max(len(ids) for ids, _, _ in items)
        pad = self.tokenizer.pad_token_id
        ids = torch.tensor([i + [pad] * (longest - len(i)) for i, _, _ in items])
        labels = torch.tensor([l + [-100] * (longest - len(l)) for _, l, _ in items])
        mask = torch.tensor([[1] * len(i) + [0] * (longest - len(i)) for i, _, _ in items])
        return (
            ids.to(self.device),
            mask.to(self.device),
            labels.to(self.device),
            self._soft_tensors([soft for _, _, soft in items]),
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

    def _loss(self, ids, mask, labels, soft):
        """Summed loss and the number of tokens it covers."""
        import torch
        import torch.nn.functional as F

        with torch.autocast(
            self.device, dtype=self.half, enabled=self.device == "cuda"
        ):
            logits = self.model(
                input_ids=ids[:, :-1],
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
        else:
            items = self._val
        if not items:
            return None
        self.model.eval()
        loss = tokens = 0
        with torch.no_grad():
            for i in range(0, len(items), self._micro):
                batch = self._tensors(
                    items[i : i + self._micro],
                    self._val if self.kind == "scratch" else None,
                )
                part, n = self._loss(*batch)
                loss += float(part)
                tokens += n
        self.model.train()
        return loss / max(1, tokens)

    # ---- the loop

    def _stop_if_asked(self):
        if self.reporter.stop_requested:
            raise LabStopped(self.reporter.stop_reason or "Stopped from the dashboard.")

    def _rate_at(self, step):
        warmup = max(1, min(200, self._total // 20))
        if step < warmup:
            return self._rate * (step + 1) / warmup
        progress = (step - warmup) / max(1, self._total - warmup)
        return self._rate * (0.1 + 0.45 * (1 + math.cos(math.pi * min(1, progress))))

    def _loop(self, resume):
        import torch

        reporter = self.reporter
        params = [p for p in self.model.parameters() if p.requires_grad]
        optimizer = torch.optim.AdamW(
            [
                {"params": [p for p in params if p.ndim >= 2], "weight_decay": 0.01},
                {"params": [p for p in params if p.ndim < 2], "weight_decay": 0.0},
            ],
            lr=self._rate,
            betas=(0.9, 0.95) if self.kind == "scratch" else (0.9, 0.999),
        )
        scaler = torch.amp.GradScaler(
            self.device,
            enabled=self.device == "cuda" and self.half == torch.float16,
        )
        step = 0
        if resume:
            folder = self._checkpoint_folder()
            with open(os.path.join(folder, "state.json"), encoding="utf-8") as f:
                step = json.load(f)["step"]
            saved = torch.load(
                os.path.join(folder, "optimizer.pt"),
                map_location=self.device,
                weights_only=True,
            )
            optimizer.load_state_dict(saved["optimizer"])
            scaler.load_state_dict(saved["scaler"])
            del saved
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
            for group in optimizer.param_groups:
                group["lr"] = self._rate_at(step)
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
                self._save_checkpoint(step, optimizer, scaler)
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

        batches = [
            self._tensors(items[i : i + self._micro])
            for i in range(0, len(items), self._micro)
        ]
        covered = sum(int((labels[:, 1:] != -100).sum()) for _, _, labels, _ in batches)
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
        self.model.save_pretrained(folder)
        self.tokenizer.save_pretrained(folder)
        return folder

    def _save_checkpoint(self, step, optimizer, scaler):
        import torch

        self.reporter.log(f"Saving a checkpoint at step {step:,}…")
        folder = self._write_folder("checkpoint")
        torch.save(
            {"optimizer": optimizer.state_dict(), "scaler": scaler.state_dict()},
            os.path.join(folder, "optimizer.pt"),
        )
        with open(os.path.join(folder, "state.json"), "w", encoding="utf-8") as f:
            json.dump({"step": step, "run": self.job["id"]}, f)
        try:
            self.storage.save(folder, checkpoint=True)
            self.reporter.info(checkpointStep=step)
        except Exception as e:
            self.reporter.log(f"That checkpoint could not be uploaded: {str(e)[:300]}")

    def _finish(self, step):
        reporter = self.reporter
        reporter.state("saving", step=step, flush=True)
        self._ready_to_generate()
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
        names = ", ".join(d.get("hubId") or d["name"] for d in self.job["datasets"])
        head += ["", f"Data: {names}", ""]
        teachers = sorted(
            {d["teacher"]["model"] for d in self.job["datasets"] if d.get("teacher")}
        )
        if teachers:
            head += [f"Distilled from: {', '.join(teachers)}", ""]
        return "\n".join(head)

    # ---- generating

    def _ready_to_generate(self):
        self.model.eval()
        if hasattr(self.model, "gradient_checkpointing_disable"):
            self.model.gradient_checkpointing_disable()
        self.model.config.use_cache = True

    def _prompt_ids(self, messages):
        import torch

        if self.chat_mode == "text":
            ids = self._encode(messages[-1]["content"])
        else:
            ids = self._encode(self._render(self._with_persona(messages), True))
        room = getattr(self.model.config, "max_position_embeddings", None) or 8192
        ids = ids[-max(8, min(room, 8192) // 2):] or [self.tokenizer.eos_token_id]
        return torch.tensor([ids], device=self.model.device), room - len(ids)

    def _generate(self, model, messages, max_tokens, temperature, streamer=None, stop=None):
        import torch

        ids, room = self._prompt_ids(messages)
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
                input_ids=ids,
                attention_mask=torch.ones_like(ids),
                max_new_tokens=max(1, min(max_tokens, room)),
                repetition_penalty=1.1,
                pad_token_id=self.tokenizer.pad_token_id,
                eos_token_id=sorted(ends),
                streamer=streamer,
                stopping_criteria=stop,
                **options,
            )
        return self.tokenizer.decode(out[0][ids.shape[1]:], skip_special_tokens=True).strip()

    def _write_samples(self, label, step, limit=6):
        prompts = self.config.get("testPrompts") or []
        if not prompts:
            return
        training = self.model.training
        self.model.eval()
        for prompt in prompts[:limit]:
            if self.reporter.stop_requested:
                break
            try:
                text = self._generate(
                    self.model, [{"role": "user", "content": prompt}], 160, 0
                )
                self.reporter.sample(label, prompt, text, step)
            except Exception as e:
                self.reporter.log(f"Could not answer a test prompt: {str(e)[:200]}")
                break
        self.model.train(training)

    # ---- test chat

    def _load_finished(self):
        """Loads the finished model in a session that did not train it."""
        import torch
        from transformers import AutoModelForCausalLM, AutoTokenizer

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
            self.model = AutoModelForCausalLM.from_pretrained(
                folder, dtype=self._load_dtype
            ).to(self.device)
        self._ready_to_generate()
        self.finished = True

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
                    request["messages"],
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
