#!/usr/bin/env python3
"""Builds the app's ARB files from tool/strings.tsv.

strings.tsv has one text per line: key <TAB> English <TAB> Gujarati.
Lines starting with '#' are section comments. Words in {braces} are filled
in by the app (names, numbers); keep them the same in both languages.

Run from the repository root after changing strings.tsv:
    python3 tool/gen_l10n.py
then `flutter gen-l10n` (or any flutter build/run/test) regenerates the Dart code.
"""
import csv
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TSV = ROOT / 'tool' / 'strings.tsv'
OUT = ROOT / 'lib' / 'l10n'
PLACEHOLDER = re.compile(r'\{([a-zA-Z][a-zA-Z0-9]*)\}')
KEY = re.compile(r'^[a-z][a-zA-Z0-9]*$')


def main() -> int:
    rows = []
    section = ''
    with TSV.open(encoding='utf-8', newline='') as f:
        for lineno, raw in enumerate(csv.reader(f, delimiter='\t', quoting=csv.QUOTE_NONE), 1):
            if not raw or not ''.join(raw).strip():
                continue
            if raw[0].startswith('#'):
                section = raw[0].lstrip('# ').strip()
                continue
            if len(raw) != 3:
                print(f'strings.tsv:{lineno}: expected 3 columns, got {len(raw)}: {raw}')
                return 1
            key, en, gu = (c.strip() for c in raw)
            rows.append((lineno, section, key, en, gu))

    errors = []
    seen = {}
    for lineno, _, key, en, gu in rows:
        if not KEY.match(key):
            errors.append(f'strings.tsv:{lineno}: key "{key}" must be camelCase letters and digits')
        if key in seen:
            errors.append(f'strings.tsv:{lineno}: key "{key}" repeats line {seen[key]}')
        seen[key] = lineno
        if not en or not gu:
            errors.append(f'strings.tsv:{lineno}: "{key}" needs both English and Gujarati')
        if set(PLACEHOLDER.findall(en)) != set(PLACEHOLDER.findall(gu)):
            errors.append(f'strings.tsv:{lineno}: "{key}" uses different {{names}} in English and Gujarati')
    if errors:
        print('\n'.join(errors))
        return 1

    en_arb = {'@@locale': 'en'}
    gu_arb = {'@@locale': 'gu'}
    for _, section, key, en, gu in rows:
        en_arb[key] = en
        meta = {'description': section} if section else {}
        names = list(dict.fromkeys(PLACEHOLDER.findall(en)))
        if names:
            meta['placeholders'] = {n: {'type': 'String'} for n in names}
        if meta:
            en_arb['@' + key] = meta
        gu_arb[key] = gu

    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in (('app_en.arb', en_arb), ('app_gu.arb', gu_arb)):
        (OUT / name).write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Wrote {len(rows)} texts to lib/l10n/app_en.arb and lib/l10n/app_gu.arb')
    return 0


if __name__ == '__main__':
    sys.exit(main())
