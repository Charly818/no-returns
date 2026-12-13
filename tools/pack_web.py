# Usage: python3 pack.py <godot_build_dir> <out_dir> <title>
# Splits the wasm into parts (<32MiB each) and writes a custom loader index.html.
import sys, os, json, shutil
src, out, title = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(out, exist_ok=True)
for f in os.listdir(out):
    os.remove(os.path.join(out, f))
wasm = open(os.path.join(src, 'index.wasm'), 'rb').read()
CH = 20_000_000
parts = []
for i in range(0, len(wasm), CH):
    name = f'engine.part{i//CH}.wasm'
    open(os.path.join(out, name), 'wb').write(wasm[i:i+CH])
    parts.append(name)
shutil.copy(os.path.join(src, 'index.js'), os.path.join(out, 'index.js'))
for w in ('index.audio.worklet.js', 'index.audio.position.worklet.js'):
    if os.path.exists(os.path.join(src, w)):
        shutil.copy(os.path.join(src, w), os.path.join(out, w))
pck_size = os.path.getsize(os.path.join(src, 'index.pck'))
# pck can exceed limits too: split as well
pck = open(os.path.join(src, 'index.pck'), 'rb').read()
pparts = []
for i in range(0, max(len(pck),1), CH):
    name = f'game.part{i//CH}.wasm'
    open(os.path.join(out, name), 'wb').write(pck[i:i+CH])
    pparts.append(name)
cfg = {"args":[],"canvasResizePolicy":2,"executable":"index","experimentalVK":False,
       "fileSizes":{"index.pck":pck_size,"index.wasm":len(wasm)},"focusCanvas":True,
       "gdextensionLibs":[],"emscriptenPoolSize":8,"godotPoolSize":4}
html = open(os.path.join(os.path.dirname(__file__), 'web_loader.html')).read()
html = html.replace('__TITLE__', title).replace('__CONFIG__', json.dumps(cfg)) \
           .replace('__WASM_PARTS__', json.dumps(parts)).replace('__PCK_PARTS__', json.dumps(pparts)) \
           .replace('__TOTAL__', str(len(wasm)+pck_size))
open(os.path.join(out, 'index.html'), 'w').write(html)
print('parts', parts, pparts, 'total', len(wasm)+pck_size)
