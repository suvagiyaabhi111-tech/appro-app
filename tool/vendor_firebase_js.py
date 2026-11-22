#!/usr/bin/env python3
"""Copies the Firebase JS SDK browser files the web version needs into web/firebasejs/.

Usage: python3 tool/vendor_firebase_js.py 13.3.0
The version must match supportedFirebaseJsSdkVersion in the firebase_core_web package.
"""
import os
import subprocess
import sys
import tarfile
import tempfile

FILES = ['firebase-app.js', 'firebase-auth.js', 'firebase-firestore-pipelines.js']


def main() -> None:
    version = sys.argv[1]
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, 'web', 'firebasejs')
    cdn = f'https://www.gstatic.com/firebasejs/{version}/firebase-app.js'
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(['npm', 'pack', f'firebase@{version}', '--silent'], cwd=tmp, check=True, stdout=subprocess.DEVNULL)
        with tarfile.open(os.path.join(tmp, f'firebase-{version}.tgz')) as tar:
            for name in FILES:
                text = tar.extractfile(f'package/{name}').read().decode('utf-8')
                if name != 'firebase-app.js':
                    if text.count(f'from"{cdn}"') != 1:
                        sys.exit(f'{name}: expected one import of {cdn}')
                    text = text.replace(f'from"{cdn}"', 'from"./firebase-app.js"')
                with open(os.path.join(out, name), 'w', encoding='utf-8') as f:
                    f.write(text)
                print(f'wrote web/firebasejs/{name}')


if __name__ == '__main__':
    main()
