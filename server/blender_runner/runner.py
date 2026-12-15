"""The Blender runner: builds the dashboard's "Add models" Blender models
and the Cathedral benchmark.

Takes `<id>.job.py` from the folder it shares with luma-sync, runs it in
headless Blender and leaves `<id>.glb` or `<id>.error.txt` there.

The scripts are AI-written, so each runs as its own unprivileged user that
can't open the shared folder, in a container with no network at all. This
process is root only to become that user. Nothing the script leaves behind
is trusted: its output is read without following links and only as a
regular file, so it can't point luma-sync at anything else.
"""

import json
import os
import re
import resource
import shutil
import signal
import stat
import subprocess
import threading
import time

CONTROL = "/control"
WORK = "/work"
BUILD = "/app/build_model.py"
BUILDER = 21001
TIMEOUT = 240
MAX_SCRIPT = 2 * 1024 * 1024
MAX_GLB = 50 * 1024 * 1024
JOB = re.compile(r"^([a-z0-9]{1,32})\.job\.py$")


def write(name, data):
    tmp = f"{CONTROL}/.{name}.tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.rename(tmp, f"{CONTROL}/{name}")


def heartbeat():
    while True:
        try:
            write("status.json", json.dumps({"updatedAtMs": int(time.time() * 1000)}).encode())
        except OSError as e:
            print(f"heartbeat failed: {e}", flush=True)
        time.sleep(10)


def as_builder(*command):
    subprocess.run(
        command, user=BUILDER, group=BUILDER, extra_groups=[], check=False,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60,
    )


def kill_builder():
    """Ends everything the script started, including what it detached."""
    for _ in range(20):
        found = False
        for pid in os.listdir("/proc"):
            if not pid.isdigit():
                continue
            try:
                if os.stat(f"/proc/{pid}").st_uid == BUILDER:
                    with open(f"/proc/{pid}/stat") as f:
                        if f.read().rsplit(")", 1)[1].split()[0] == "Z":
                            continue
                    found = True
                    os.kill(int(pid), signal.SIGKILL)
            except OSError:
                pass
        if not found:
            return
        time.sleep(0.1)


def limits():
    resource.setrlimit(resource.RLIMIT_FSIZE, (200 * 1024 * 1024,) * 2)
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))


def read_output(path, limit):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as f:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode):
            raise ValueError("The model is not a regular file.")
        if info.st_size > limit:
            raise ValueError(f"The model is {info.st_size // 1048576} MB; keep it under {limit // 1048576} MB.")
        return f.read(limit + 1)


def tail(log):
    log.seek(0, os.SEEK_END)
    log.seek(max(0, log.tell() - 6000))
    text = log.read().decode("utf-8", "replace")
    at = text.rfind("Traceback (most recent call last)")
    return (text[at:] if at >= 0 else text).strip()[-3000:]


def build(script):
    """The .glb [script] makes, or ValueError with what went wrong."""
    work = f"{WORK}/job"
    os.mkdir(work, 0o770)
    try:
        # The builder owns it; root reaches in as its group.
        os.chmod(work, 0o770)
        os.chown(work, BUILDER, 0)
        source = f"{WORK}/script.py"
        with open(source, "wb") as f:
            f.write(script)
        os.chmod(source, 0o644)
        with open("/run/blender.log", "w+b") as log:
            process = subprocess.Popen(
                ["/opt/blender/blender", "-b", "--factory-startup", "-t", "2",
                 "--python", BUILD, "--", source, f"{work}/out.glb"],
                user=BUILDER, group=BUILDER, extra_groups=[], preexec_fn=limits,
                start_new_session=True, cwd=work,
                env={"PATH": "/usr/bin:/bin", "HOME": work, "TMPDIR": work},
                stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
            )
            try:
                code = process.wait(timeout=TIMEOUT)
            except subprocess.TimeoutExpired:
                raise ValueError(f"The script was still running after {TIMEOUT} seconds.")
            finally:
                kill_builder()
                process.wait()
            if code != 0:
                raise ValueError(tail(log) or f"Blender exited with code {code}.")
            try:
                glb = read_output(f"{work}/out.glb", MAX_GLB)
            except FileNotFoundError:
                raise ValueError(tail(log) or "Blender wrote no model.")
            if glb[:4] != b"glTF":
                raise ValueError("Blender wrote something that is not a .glb.")
            return glb
    finally:
        as_builder("find", work, "/tmp", "-mindepth", "1", "-user", str(BUILDER), "-delete")
        shutil.rmtree(work, ignore_errors=True)


def take(job):
    path = f"{CONTROL}/{job}.job.py"
    with open(path, "rb") as f:
        script = f.read(MAX_SCRIPT + 1)
    os.unlink(path)
    if len(script) > MAX_SCRIPT:
        raise ValueError("The script is too long.")
    return script


def main():
    threading.Thread(target=heartbeat, daemon=True).start()
    print("blender-runner ready", flush=True)
    while True:
        try:
            jobs = sorted(m.group(1) for m in map(JOB.match, os.listdir(CONTROL)) if m)
        except OSError as e:
            print(f"cannot read {CONTROL}: {e}", flush=True)
            jobs = []
        for job in jobs:
            print(f"building {job}", flush=True)
            try:
                write(f"{job}.glb", build(take(job)))
            except FileNotFoundError:
                continue  # Withdrawn before it was taken.
            except ValueError as e:
                write(f"{job}.error.txt", str(e).encode())
            except Exception as e:
                print(f"{job} failed: {e!r}", flush=True)
                write(f"{job}.error.txt", f"The Blender runner failed: {e}".encode())
        time.sleep(1)


if __name__ == "__main__":
    main()
