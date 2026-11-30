#!/usr/bin/env python3
"""Export the token usage of a cloud Claude Code session for luma's AI Usage plugin.

Claude Projects threads (and other Claude Code sessions on the web) run in a
throwaway cloud container. Their session logs live in that container's
~/.claude/projects and are deleted with it, so the plugin on your computer
never sees them. Run this inside the cloud session before it ends:

    python3 export_claude_cloud_usage.py --label "Luma general Project" --out DIR

It writes one <sessionId>.jsonl per session into DIR, keeping only usage
metadata (type, sessionId, timestamp, effort, message.id, message.model and
the four token counts). Prompt and response text is never copied. Copy the
files into ~/.luma/claude-projects-usage on the computer running luma and the
plugin's Claude Code scanner picks them up under the project
"Claude Projects/<label>".

Re-running is safe: files are named by session id and rewritten in the same
order, so the scanner only adds the lines that are new.
"""

import argparse
import glob
import json
import os
import sys

USAGE_KEYS = (
    "input_tokens",
    "output_tokens",
    "cache_read_input_tokens",
    "cache_creation_input_tokens",
)


def usage_record(record, label):
    if record.get("type") != "assistant":
        return None
    session_id = record.get("sessionId")
    message = record.get("message")
    if not isinstance(session_id, str) or not session_id:
        return None
    if not isinstance(message, dict) or not record.get("timestamp"):
        return None
    usage = message.get("usage") or {}
    counts = {k: int(usage.get(k) or 0) for k in USAGE_KEYS}
    if sum(counts.values()) == 0:
        return None
    out = {
        "type": "assistant",
        "sessionId": session_id,
        "timestamp": record["timestamp"],
        "cwd": "Claude Projects/" + label,
        "message": {
            "id": message.get("id"),
            "model": message.get("model") or "",
            "usage": counts,
        },
    }
    if record.get("effort"):
        out["effort"] = record["effort"]
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--label", required=True, help="project name to group under")
    parser.add_argument("--out", required=True, help="folder to write the files into")
    parser.add_argument(
        "--logs",
        default=os.path.expanduser("~/.claude/projects"),
        help="Claude Code log folder (default: ~/.claude/projects)",
    )
    args = parser.parse_args()
    label = args.label.replace("/", "-").strip() or "Unnamed"

    by_session = {}
    for path in sorted(glob.glob(os.path.join(args.logs, "**", "*.jsonl"), recursive=True)):
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                try:
                    rec = usage_record(json.loads(line), label)
                except (ValueError, TypeError, AttributeError):
                    continue
                if rec:
                    by_session.setdefault(rec["sessionId"], []).append(rec)

    os.makedirs(args.out, exist_ok=True)
    total = 0
    for session_id, records in by_session.items():
        with open(os.path.join(args.out, session_id + ".jsonl"), "w", encoding="utf-8") as fh:
            for rec in records:
                fh.write(json.dumps(rec, separators=(",", ":")) + "\n")
        total += len(records)
    print(f"{len(by_session)} session(s), {total} usage record(s) -> {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
