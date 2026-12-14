# -*- coding: utf-8 -*-
"""把 Windows release 产物打成 ZIP（内部文件夹 PiliPlus_max/，exe 已改名）。

用法（在仓库根执行，先 flutter build windows --release）：
    python tools/pack-win.py
产出：
    out/PiliPlus_max_<版本>_Windows_x64.zip
前置注意：构建前先关掉正在运行的 PiliPlus max，否则 WebView2Loader.dll 被锁，
          CMake 会报 MSB3021（文件被占用）。
"""
import json
import os
import sys
import zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO, 'out')
SRC = os.path.join(REPO, 'build', 'windows', 'x64', 'runner', 'Release')
REL = os.path.join(REPO, 'pili_release.json')

if not os.path.isdir(SRC):
    sys.exit(f'找不到 Windows 产物：{SRC}\n请先执行 flutter build windows --release')
if not os.path.isfile(REL):
    sys.exit('缺少 pili_release.json，请先执行 bash tools/bump-version.sh')

os.makedirs(OUT_DIR, exist_ok=True)
with open(REL, encoding='utf-8') as f:
    ver = json.load(f)['pili.name']

out = os.path.join(OUT_DIR, f'PiliPlus_max_{ver}_Windows_x64.zip')
if os.path.exists(out):
    os.remove(out)

root_in_zip = 'PiliPlus_max'
# CMake 的产物固定叫 piliplus.exe（target 名），打包时改成品牌名
RENAME = {'piliplus.exe': 'PiliPlus max.exe'}

count = 0
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for root, dirs, files in os.walk(SRC):
        for name in files:
            full = os.path.join(root, name)
            rel = os.path.relpath(full, SRC).replace(os.sep, '/')
            if rel in RENAME:
                rel = RENAME[rel]
            z.write(full, root_in_zip + '/' + rel)
            count += 1

print('version:', ver)
print('zip    :', out)
print('files  :', count)
print('size MB:', round(os.path.getsize(out) / 1048576, 1))
