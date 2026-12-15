"""The document runner: turns a model's Python script into the Office file it
builds, and that file into page pictures. See README.md in this folder.

The script is untrusted code, so:
- the container has no network at all, none of luma-sync's data, env or keys,
  and a read-only image; the two talk through one folder (/control);
- scripts and LibreOffice run as an unprivileged user that cannot open
  /control. Files they leave are read back *as that user*, so a symlink to
  something of root's reads as nothing;
- every job gets an empty folder, and the folder, the user's other files and
  every process it left running are gone before the next job starts.
"""

import base64
import io
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import zipfile
from pathlib import Path

CONTROL = Path(os.environ.get('DOCUMENT_CONTROL_DIR', '/control'))
WORK = Path(os.environ.get('DOCUMENT_WORK_DIR', '/work'))
PROFILE = Path(os.environ.get('DOCUMENT_LO_PROFILE', '/app/lo-profile'))
UID = 10030

SCRIPT_SECONDS = 120
CONVERT_SECONDS = 180
MAX_JOB = 48 * 1024 * 1024
MAX_SCRIPT = 1024 * 1024
MAX_FILE = 24 * 1024 * 1024
MAX_UNPACKED = 250 * 1024 * 1024
MAX_PAGES = 40
MAX_PICTURES = 24 * 1024 * 1024

# Pictures are drawn at this many dots per inch; the viewer shows them at 96.
DPI = {'xlsx': 144, 'pptx': 130, 'docx': 130}
# The pictures after each tool call of a tool benchmark, which the replay
# shows for a moment each; the finished file is drawn at the size above.
PREVIEW_DPI = {'xlsx': 96, 'pptx': 84, 'docx': 84}
TOOLS = Path(__file__).with_name('luma_tools.py')

MAIN_PART = {
    'xlsx': 'xl/workbook.xml',
    'pptx': 'ppt/presentation.xml',
    'docx': 'word/document.xml',
}

JOB_NAME = re.compile(r'^([a-z0-9]{6,32})\.job\.json$')


class BadDocument(Exception):
    """The model's file or script is at fault; the message is shown as is.
    [trace] is the script's traceback, which goes back to the model when it
    is asked to fix the script."""

    def __init__(self, message, trace=''):
        super().__init__(message)
        self.trace = trace


def log(*parts):
    print(time.strftime('%Y-%m-%dT%H:%M:%S'), '[document-runner]', *parts, flush=True)


# ---- The file -------------------------------------------------------------


def check_file(ext, data):
    """Refuses anything that isn't a plain, self-contained Office file."""
    if not data:
        raise BadDocument('The file is empty.')
    if len(data) > MAX_FILE:
        raise BadDocument(f'The file is over {MAX_FILE // 1048576} MB.')
    try:
        archive = zipfile.ZipFile(io.BytesIO(data))
        infos = archive.infolist()
    except (zipfile.BadZipFile, ValueError, NotImplementedError, OSError):
        raise BadDocument(f'The result is not a valid .{ext} file.') from None
    names = {info.filename for info in infos}
    if len(infos) > 3000 or sum(info.file_size for info in infos) > MAX_UNPACKED:
        raise BadDocument('The file unpacks to far too much data.')
    if '[Content_Types].xml' not in names or MAIN_PART[ext] not in names:
        raise BadDocument(f'The result is not a valid .{ext} file.')
    if any(name.lower().endswith('vbaproject.bin') for name in names):
        raise BadDocument('The file carries macros, which this test does not allow.')
    for info in infos:
        if not info.filename.lower().endswith('.rels'):
            continue
        rels = read_part(archive, info)
        for tag in re.findall(r'<(?:\w+:)?Relationship\b[^>]*>', rels):
            external = re.search(r'TargetMode\s*=\s*["\']External["\']', tag, re.I)
            link = re.search(r'Type\s*=\s*["\'][^"\']*/hyperlink["\']', tag, re.I)
            if external and not link:
                raise BadDocument('The file loads content from outside itself.')
    return archive


def read_part(archive, name, limit=32 * 1024 * 1024):
    try:
        with archive.open(name) as part:
            data = part.read(limit + 1)
    except (zipfile.BadZipFile, KeyError, RuntimeError, OSError, EOFError,
            NotImplementedError, zipfile.zlib.error):
        raise BadDocument('The file has a damaged part.') from None
    return data[:limit].decode('utf-8', 'replace')


def count_facts(ext, archive):
    """What the file is made of, for the viewer's header."""
    names = archive.namelist()

    def count(pattern):
        return sum(1 for name in names if re.fullmatch(pattern, name))

    if ext == 'xlsx':
        sheets = [n for n in names if re.fullmatch(r'xl/worksheets/[^/]+\.xml', n)]
        return {
            'sheets': len(sheets),
            'charts': count(r'xl/charts/chart\d*\.xml'),
            'tables': count(r'xl/tables/[^/]+\.xml'),
            'formulas': sum(
                len(re.findall(r'<f[ >]', read_part(archive, n))) for n in sheets),
        }
    if ext == 'pptx':
        return {
            'slides': count(r'ppt/slides/slide\d+\.xml'),
            'charts': count(r'ppt/charts/chart[^/]*\.xml'),
            'notes': count(r'ppt/notesSlides/[^/]+\.xml'),
        }
    body = read_part(archive, MAIN_PART['docx'])
    return {
        'tables': len(re.findall(r'<w:tbl[ >]', body)),
        'images': len(re.findall(r'<(?:pic:pic|c:chart)[ >]', body)),
    }


def visible_sheets(archive):
    """The names of the workbook's visible sheets, in order."""
    names = []
    for tag in re.findall(r'<(?:\w+:)?sheet\b[^>]*>', read_part(archive, MAIN_PART['xlsx'])):
        if re.search(r'state\s*=\s*["\'](?:hidden|veryHidden)["\']', tag):
            continue
        name = re.search(r'\bname\s*=\s*"([^"]*)"', tag)
        names.append(unescape(name.group(1)) if name else '')
    return names


def unescape(text):
    for entity, char in (('&lt;', '<'), ('&gt;', '>'), ('&quot;', '"'), ('&apos;', "'"), ('&amp;', '&')):
        text = text.replace(entity, char)
    return text


def page_names(ext, archive, count):
    if ext == 'xlsx':
        sheets = visible_sheets(archive)
        # One page per sheet; a blank sheet gives no page, and then there is
        # no telling which name goes with which.
        if len(sheets) == count:
            return sheets
        return [f'Sheet {i + 1}' for i in range(count)]
    word = 'Slide' if ext == 'pptx' else 'Page'
    return [f'{word} {i + 1}' for i in range(count)]


def script_error(output):
    """The end of a failed script's output: its exception, with the line of
    the script it came from when the traceback names one."""
    lines = [line.rstrip() for line in output.strip().splitlines() if line.strip()]
    if not lines:
        return 'The script failed without saying why.'
    where = [m.group(1) for line in lines
             if (m := re.search(r'File ".*build\.py", line (\d+)', line))]
    last = lines[-1].strip()[:400]
    return f'The script failed at line {where[-1]}: {last}' if where else f'The script failed: {last}'


def script_trace(output, limit=3000):
    """The failed script's last traceback, with paths shortened, so the model
    that fixes it sees which call failed and how it got there."""
    text = output.strip()
    start = text.rfind('Traceback (most recent call last):')
    if start < 0:
        return ''
    text = re.sub(r'File "[^"]*/build\.py"', 'File "build.py"', text[start:])
    text = re.sub(r'File "[^"]*/site-packages/', 'File "', text)
    text = re.sub(r'File "/usr/(?:local/)?lib/python3[^/"]*/', 'File "', text)
    if len(text) > limit:
        head, tail = text[:limit // 3], text[-(limit - limit // 3):]
        text = f'{head}\n  ...\n{tail}'
    return text


# ---- Running things -------------------------------------------------------


def as_user(folder):
    return {
        'user': UID,
        'group': UID,
        'extra_groups': [],
        'cwd': folder,
        'env': {
            'PATH': '/usr/local/bin:/usr/bin:/bin',
            'HOME': str(folder),
            'TMPDIR': str(folder),
            'MPLCONFIGDIR': str(folder / '.matplotlib'),
            'MPLBACKEND': 'Agg',
            'LANG': 'C.UTF-8',
            'OPENBLAS_NUM_THREADS': '1',
            'OMP_NUM_THREADS': '1',
        },
    }


def run(folder, command, seconds, limits=()):
    """Runs [command] as the unprivileged user; returns (exit code, output)."""
    with open(folder.parent / f'{folder.name}.log', 'w+b') as output:
        code = subprocess.run(
            ['timeout', '-k', '5', str(seconds), 'prlimit', *limits, '--core=0', '--', *command],
            stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.STDOUT,
            start_new_session=True, **as_user(folder)).returncode
        size = output.seek(0, os.SEEK_END)
        output.seek(max(0, size - 8000))
        return code, output.read().decode('utf-8', 'replace')


def read_back(folder, name, limit):
    """A file the user left, read as that user. Empty when there is none."""
    result = subprocess.run(
        ['head', '-c', str(limit + 1), '--', name],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        timeout=60, **as_user(folder))
    return result.stdout if result.returncode == 0 else b''


def sweep(folder):
    """Ends everything the user left behind, processes first."""
    for command in (
        ['sh', '-c', 'kill -KILL -1'],
        ['find', str(folder), '/tmp', '/dev/shm', '-mindepth', '1', '-user', str(UID), '-delete'],
        ['find', str(folder), '-mindepth', '1', '-delete'],
    ):
        try:
            subprocess.run(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=60,
                           **{**as_user(folder), 'cwd': '/'})
        except subprocess.SubprocessError:
            pass
    folder.with_name(f'{folder.name}.log').unlink(missing_ok=True)
    # The emptied folder is the user's; /work around it is root's.
    os.chown(folder, 0, 0)
    shutil.rmtree(folder, ignore_errors=True)


# ---- One job --------------------------------------------------------------


def build_with_tools(job, folder, name):
    """Builds [name] from a model's tool calls (see luma_tools.py). The calls
    are data, but hostile data, so this runs as the unprivileged user too."""
    (folder / 'job.json').write_text(json.dumps(job['tools']), encoding='utf-8')
    os.chown(folder, UID, UID)
    code, output = run(
        folder, ['python', '-I', '-B', str(TOOLS), 'job.json', name, 'report.json'], SCRIPT_SECONDS,
        ('--as=3221225472', f'--cpu={SCRIPT_SECONDS}', '--fsize=67108864'))
    try:
        report = json.loads(read_back(folder, 'report.json', 4 * 1024 * 1024))
    except ValueError:
        report = None
    if code in (124, 137, 152):
        raise BadDocument('This call makes the file too heavy to build. Use fewer or simpler elements.')
    if code != 0 or not isinstance(report, dict):
        log('luma_tools failed', code, output[-600:])
        raise BadDocument('The file could not be built with this call.')
    if report.get('error'):
        raise BadDocument(str(report['error'])[:600])
    return report


def formula_errors(folder, name):
    """Cells that work out to an error, from LibreOffice's recalculated copy;
    empty when it can't say."""
    run(folder, [
        'soffice', f'-env:UserInstallation=file://{folder}/lo-profile',
        '--headless', '--norestore', '--nolockcheck', '--nodefault',
        '--convert-to', 'xlsx', '--outdir', str(folder / 'counted'), name,
    ], CONVERT_SECONDS, ('--fsize=268435456',))
    _, output = run(folder, ['python', '-I', '-B', str(TOOLS), '--errors', f'counted/{name}'], 60)
    try:
        found = json.loads(output)
    except ValueError:
        return []
    return [str(cell)[:120] for cell in found][:20] if isinstance(found, list) else []


def build(job, folder):
    ext = job.get('ext')
    if ext not in MAIN_PART:
        raise BadDocument('Unknown document type.')
    name = f'output.{ext}'
    script = job.get('script')
    report = None
    if isinstance(job.get('tools'), dict):
        report = build_with_tools(job, folder, name)
        script = None
    elif isinstance(script, str):
        if len(script) > MAX_SCRIPT:
            raise BadDocument('The script is too long.')
        (folder / 'build.py').write_text(script, encoding='utf-8')
    else:
        (folder / name).write_bytes(base64.b64decode(job.get('file') or '', validate=True))
    os.chown(folder, UID, UID)

    if isinstance(script, str):
        code, output = run(
            folder, ['python', '-I', '-B', 'build.py'], SCRIPT_SECONDS,
            ('--as=3221225472', f'--cpu={SCRIPT_SECONDS}', '--fsize=67108864'))
        if code in (124, 137, 152):
            raise BadDocument(f'The script was still running after {SCRIPT_SECONDS} seconds.')
        if code != 0:
            raise BadDocument(script_error(output), script_trace(output))
    data = read_back(folder, name, MAX_FILE)
    if not data:
        raise BadDocument(f'The script finished without saving {name}.')
    archive = check_file(ext, data)

    if report is not None and (not report.get('parts') or ext == 'xlsx' and not report.get('drawn')):
        # Nothing in it yet, and LibreOffice draws no page for a blank sheet.
        return {'state': 'done', 'ext': ext, 'dpi': DPI[ext], 'report': report, 'facts': {},
                'file': base64.b64encode(data).decode(), 'pages': []}
    dpi = (PREVIEW_DPI if job.get('preview') else DPI)[ext]

    run(folder, ['cp', '-r', str(PROFILE), 'lo-profile'], 30)
    if report is not None and ext == 'xlsx':
        report['errors'] = formula_errors(folder, name)
    target = 'pdf'
    if ext == 'xlsx':
        # Each sheet on one page of its own size, as on screen.
        target = 'pdf:calc_pdf_Export:{"SinglePageSheets":{"type":"boolean","value":"true"}}'
    code, output = run(folder, [
        'soffice', f'-env:UserInstallation=file://{folder}/lo-profile',
        '--headless', '--norestore', '--nolockcheck', '--nodefault',
        '--convert-to', target, '--outdir', str(folder), name,
    ], CONVERT_SECONDS, ('--fsize=268435456',))
    if not read_back(folder, 'output.pdf', 4):
        log('conversion failed', code, output[-600:])
        raise BadDocument(f'LibreOffice could not open the .{ext} file.')
    code, output = run(folder, [
        'pdftoppm', '-jpeg', '-jpegopt', 'quality=72' if job.get('preview') else 'quality=88', '-r', str(dpi),
        '-l', str(MAX_PAGES), '-x', '0', '-y', '0', '-W', '6000', '-H', '12000',
        'output.pdf', 'page',
    ], CONVERT_SECONDS, ('--fsize=268435456',))
    listing = subprocess.run(
        ['sh', '-c', 'ls -1 page-*.jpg'], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL, timeout=30, **as_user(folder)).stdout.decode()
    pictures, total = [], 0
    for picture in sorted(re.findall(r'^page-\d+\.jpg$', listing, re.M))[:MAX_PAGES]:
        jpeg = read_back(folder, picture, MAX_PICTURES)
        total += len(jpeg)
        if total > MAX_PICTURES:
            break
        if jpeg.startswith(b'\xff\xd8'):
            pictures.append(jpeg)
    if not pictures:
        raise BadDocument(f'The .{ext} file has no pages to show.')
    names = page_names(ext, archive, len(pictures))
    if report is not None and ext == 'xlsx' and len(report['drawn']) == len(pictures):
        names = [str(name)[:60] for name in report['drawn']]
    return {
        'state': 'done',
        'ext': ext,
        'dpi': dpi,
        **({'report': report} if report is not None else {}),
        'file': base64.b64encode(data).decode(),
        'facts': count_facts(ext, archive),
        'pages': [
            {'name': label, 'jpeg': base64.b64encode(jpeg).decode()}
            for label, jpeg in zip(names, pictures)
        ],
    }


def write_json(name, value):
    tmp = CONTROL / f'.{name}.tmp'
    tmp.write_text(json.dumps(value), encoding='utf-8')
    tmp.chmod(0o644)
    os.replace(tmp, CONTROL / name)


def take(path, job_id):
    started = time.time()
    try:
        too_big = path.stat().st_size > MAX_JOB
        job = None if too_big else json.loads(path.read_text(encoding='utf-8'))
    except (OSError, ValueError):
        job = None
    path.unlink(missing_ok=True)
    folder = WORK / job_id
    try:
        if not isinstance(job, dict):
            raise BadDocument('The job could not be read.')
        folder.mkdir(mode=0o711)
        folder.chmod(0o711)
        result = build(job, folder)
    except BadDocument as e:
        result = {'state': 'failed', 'error': str(e)}
        if e.trace:
            result['trace'] = e.trace
    except Exception as e:  # The runner outlives any one job.
        log('job failed', job_id, repr(e))
        result = {'state': 'error', 'error': f'The document runner failed: {type(e).__name__}'}
    finally:
        if folder.exists():
            sweep(folder)
    write_json(f'{job_id}.result.json', result)
    log(job_id, result['state'], result.get('error', ''), f'{time.time() - started:.1f}s')


def heartbeat():
    while True:
        try:
            write_json('status.json', {'updatedAtMs': int(time.time() * 1000)})
        except OSError as e:
            log('heartbeat failed', e)
        time.sleep(15)


def main():
    threading.Thread(target=heartbeat, daemon=True).start()
    log('ready')
    while True:
        try:
            waiting = sorted(
                (p for p in CONTROL.iterdir() if JOB_NAME.match(p.name)),
                key=lambda p: p.stat().st_mtime)
        except OSError as e:
            log('cannot read the job folder', e)
            waiting = []
            time.sleep(10)
        for path in waiting:
            take(path, JOB_NAME.match(path.name).group(1))
        time.sleep(0.5)


if __name__ == '__main__':
    sys.exit(main())
