# -*- coding: utf-8 -*-
"""把 Windows release 产物打成带签名清单的 ZIP（内部文件夹 PiliPlus_max/，exe 已改名）。

用法（在仓库根执行，先 flutter build windows --release）：
    set PILIPLUS_UPDATE_KEY=<RSA 私钥 PEM 路径，仅保存在发布机，不得入库>
    python tools/pack-win.py
产出：
    out/PiliPlus_max_<版本>_Windows_x64.zip
前置注意：构建前先关掉正在运行的 PiliPlus max，否则 WebView2Loader.dll 被锁，
          CMake 会报 MSB3021（文件被占用）。
签名说明：压缩包内包含 update_manifest.json（全部文件 SHA-256 + versionCode）与
          update_manifest.sig（RSA-SHA256 签名），App 内置公钥验签后才允许更新。
"""
import base64
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO, 'out')
SRC = os.path.join(REPO, 'build', 'windows', 'x64', 'runner', 'Release')
REL = os.path.join(REPO, 'pili_release.json')
ROOT_IN_ZIP = 'PiliPlus_max'
PRODUCT_NAME = 'PiliPlus max'
# CMake 的产物固定叫 piliplus.exe（target 名），打包时改成品牌名
RENAME = {'piliplus.exe': 'PiliPlus max.exe'}


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def find_openssl():
    candidates = [
        os.environ.get('PILIPLUS_OPENSSL'),
        shutil.which('openssl'),
        r'C:\Program Files\Git\usr\bin\openssl.exe',
        r'C:\Program Files\Git\mingw64\bin\openssl.exe',
    ]
    for path in candidates:
        if path and os.path.isfile(path):
            return path
    sys.exit('找不到 openssl：请设置环境变量 PILIPLUS_OPENSSL 或安装 Git for Windows')


if not os.path.isdir(SRC):
    sys.exit(f'找不到 Windows 产物：{SRC}\n请先执行 flutter build windows --release')
if not os.path.isfile(REL):
    sys.exit('缺少 pili_release.json，请先执行 bash tools/bump-version.sh')
with open(REL, encoding='utf-8') as f:
    release = json.load(f)
ver = release['pili.name']
version_code = int(release['pili.code'])

key_path = os.environ.get('PILIPLUS_UPDATE_KEY')
if not key_path or not os.path.isfile(key_path):
    sys.exit('缺少更新签名私钥：请设置 PILIPLUS_UPDATE_KEY（RSA PEM 路径），拒绝生成无法验签的发布包')
openssl = find_openssl()

payload = []
for root, dirs, files in os.walk(SRC):
    dirs.sort()
    for name in sorted(files):
        full = os.path.join(root, name)
        rel = os.path.relpath(full, SRC).replace(os.sep, '/')
        rel = RENAME.get(rel, rel)
        payload.append((rel, full))
payload.sort(key=lambda item: item[0])
if not payload:
    sys.exit(f'Windows 产物为空：{SRC}')

manifest = {
    'schema': 1,
    'productName': PRODUCT_NAME,
    'versionName': ver,
    'versionCode': version_code,
    'files': {rel: sha256_file(full) for rel, full in payload},
}
manifest_bytes = (
    json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True) + '\n'
).encode('utf-8')

os.makedirs(OUT_DIR, exist_ok=True)
out = os.path.join(OUT_DIR, f'PiliPlus_max_{ver}_Windows_x64.zip')
tmp_out = out + '.tmp'
try:
    with tempfile.TemporaryDirectory(prefix='pili_sign_') as td:
        manifest_path = os.path.join(td, 'update_manifest.json')
        sig_path = os.path.join(td, 'update_manifest.sig')
        with open(manifest_path, 'wb') as f:
            f.write(manifest_bytes)
        subprocess.run(
            [openssl, 'dgst', '-sha256', '-sign', key_path, '-out', sig_path, manifest_path],
            check=True,
        )
        with open(sig_path, 'rb') as f:
            sig_bytes = f.read()
        sig_b64 = base64.b64encode(sig_bytes).decode('ascii') + '\n'

        with zipfile.ZipFile(tmp_out, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
            for rel, full in payload:
                z.write(full, ROOT_IN_ZIP + '/' + rel)
            z.writestr(ROOT_IN_ZIP + '/update_manifest.json', manifest_bytes)
            z.writestr(ROOT_IN_ZIP + '/update_manifest.sig', sig_b64.encode('ascii'))
    os.replace(tmp_out, out)
except Exception:
    if os.path.exists(tmp_out):
        try:
            os.remove(tmp_out)
        except OSError:
            pass
    raise

print('version:', ver, f'({version_code})')
print('zip    :', out)
print('files  :', len(payload))
print('signed : update_manifest.json + update_manifest.sig (RSA-SHA256)')
print('size MB:', round(os.path.getsize(out) / 1048576, 1))