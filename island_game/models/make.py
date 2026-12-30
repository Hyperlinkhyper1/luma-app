"""Makes the GLB models: ./models.sh [name or file ...]. Without names it makes everything."""
import os, sys, time, traceback
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
sys.dont_write_bytecode = True
import importlib, kit
want = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
folder = os.path.join(here, '..', 'Glb')
os.makedirs(folder, exist_ok=True)
files = ['nature', 'home', 'town', 'harbour', 'camp', 'people']
bad = 0
for f in files:
    if not os.path.exists(os.path.join(here, f + '.py')):
        continue
    before = set(kit.ALL)
    importlib.import_module(f)
    for n in [n for n in kit.ALL if n not in before]:
        if want and f not in want and not any(n == w or (w.endswith('*') and n.startswith(w[:-1])) for w in want):
            continue
        try:
            t = time.time()
            kit.ALL[n]().finish(folder)
        except Exception:
            bad += 1
            print('GLB FAILED', n)
            traceback.print_exc()
sys.stdout.flush()
os._exit(1 if bad else 0)
