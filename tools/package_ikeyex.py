#!/usr/bin/env python3
"""Build a data-only iKeyEx 3 keyboard package from the generated indexes."""

import argparse
from contextlib import closing
import gzip
from pathlib import Path
import plistlib
import shlex
import sqlite3
import tarfile
import tempfile

from package_rootful import add_bytes, normalize, write_deb


LAYOUT_ID = 'RetroShuangpinQWERTY'
LAYOUTS = {
    'microsoft': ('微软双拼', '微軟雙拼', ';'),
    'flypy': ('小鹤双拼', '小鶴雙拼', 'k'),
    'ziranma': ('自然码双拼', '自然碼雙拼', 'y'),
    'sogou': ('搜狗双拼', '搜狗雙拼', ';'),
}
ALPHABET_ROWS = ('qwertyuiop', 'asdfghjkl;', 'zxcvbnm')
MAX_CODE_LENGTH = 8  # Upstream stores at most nine bytes. A code ends on a two-key syllable.
MAX_CANDIDATES = 64
PACKAGE_CONTROL = '''Package: local.retroshuangpin.ikeyex
Name: RetroShuangpin for iKeyEx 3
Version: 0.3.0
Architecture: iphoneos-arm
Maintainer: RetroShuangpin contributors
Section: Keyboards
Depends: hk.kennytm.ikeyex (>= 0.2b), firmware (>= 3.0), firmware (<< 3.2)
Description: Eight offline Shuangpin input modes for iPhone OS 3.0–3.1.3
'''
DATA_NOTICE = '''The CIN tables derive from CC-CEDICT, maintained by its contributors and published by MDBG.
CC-CEDICT is based on CEDICT by Paul Andrew Denisowski (1997–1998).
The tables retain the original headwords and encode the readings with Shuangpin.
Data license: https://creativecommons.org/licenses/by-sa/4.0/
Source: https://www.mdbg.net/chinese/dictionary?page=cc-cedict
'''


def layout_plist():
    alphabet = {
        'arrangement': [10, 10, 7, 0],
        'rowIndentation': [0, 0, 48, 80],
        'shiftKeyEnabled': False,
        'registersKeyCentroids': False,
        'texts': [list(row) for row in ALPHABET_ROWS],
    }
    return {'Alphabet': alphabet}


def write_cin(destination, database, language, title, identifier, ing_key):
    column = {'zh-Hans': 'simplified', 'zh-Hant': 'traditional'}[language]
    query = (f'SELECT code, {column}, MIN(rank) FROM entries '
             f'WHERE length(code) <= ? GROUP BY code, {column} ORDER BY code, MIN(rank), {column}')
    keys = ''.join(ALPHABET_ROWS)
    if ing_key != ';':
        keys = keys.replace(';', '')
    with destination.open('w', encoding='utf-8', newline='\n') as table:
        table.write(f'%gen_inp\n%ename {identifier}\n%cname {title}\n%encoding UTF-8\n%selkey 1234567890\n')
        table.write('%keyname begin\n')
        for key in keys:
            table.write(f'{key} {key}\n')
        table.write('%keyname end\n%chardef begin\n')
        previous, count = None, 0
        for code, word, _ in database.execute(query, (MAX_CODE_LENGTH,)):
            if code != previous:
                previous, count = code, 0
            if count >= MAX_CANDIDATES or not all(key in keys for key in code):
                continue
            table.write(f'{code} {word}\n')
            count += 1
        table.write('%chardef end\n')


def registration_scripts(modes):
    prefix = '#!/bin/sh\nset -e\nkbman=/usr/bin/iKeyEx-KBMan\n'
    install = [prefix, 'case "$1" in\nconfigure|abort-remove)\n',
               f'    "$kbman" purge-layout {shlex.quote(LAYOUT_ID)}\n']
    remove = [prefix, 'if [ "$1" = remove ] && [ -x "$kbman" ]; then\n']
    for identifier, title in modes:
        quoted = shlex.quote(identifier)
        install.append(f'    "$kbman" purge-ime {quoted}\n')
        install.append(f'    "$kbman" register {quoted} {shlex.quote(title)} {LAYOUT_ID} {quoted}\n')
        remove.append(f'    "$kbman" unregister {quoted}\n')
        remove.append(f'    "$kbman" purge-ime {quoted}\n')
    install.append('    ;;\nesac\n')
    remove.append(f'    "$kbman" purge-layout {shlex.quote(LAYOUT_ID)}\nfi\n')
    return ''.join(install), ''.join(remove)


def make_package(dictionaries, destination):
    with tempfile.TemporaryDirectory(dir=destination.parent) as folder:
        stage = Path(folder)
        root = stage / 'iKeyEx'
        keyboard = root / 'Keyboards' / (LAYOUT_ID + '.keyboard')
        keyboard.mkdir(parents=True)
        (keyboard / 'Info.plist').write_bytes(plistlib.dumps({'UIKeyboardLayoutClass': 'layout.plist'}))
        (keyboard / 'layout.plist').write_bytes(plistlib.dumps(layout_plist()))

        modes = []
        for layout, (simplified, traditional, ing_key) in LAYOUTS.items():
            index = (dictionaries / (layout + '.sqlite')).resolve()
            with closing(sqlite3.connect(index.as_uri() + '?mode=ro', uri=True)) as database:
                for language, suffix, title in (('zh-Hans', 'hans', simplified + '（简体）'),
                                                ('zh-Hant', 'hant', traditional + '（繁體）')):
                    identifier = f'retroshuangpin.{layout}.{suffix}'
                    bundle = root / 'InputManagers' / (identifier + '.ime')
                    bundle.mkdir(parents=True)
                    info = {'UIKeyboardInputManagerClass': 'shuangpin.cin', 'IKXLanguage': language}
                    (bundle / 'Info.plist').write_bytes(plistlib.dumps(info))
                    write_cin(bundle / 'shuangpin.cin', database, language, title, identifier, ing_key)
                    modes.append((identifier, title))

        install, remove = registration_scripts(modes)
        with (stage / 'control.tar.gz').open('wb') as file, gzip.GzipFile(fileobj=file, mode='wb', mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode='w:', format=tarfile.GNU_FORMAT) as archive:
                add_bytes(archive, './control', PACKAGE_CONTROL.encode(), 0o644)
                add_bytes(archive, './postinst', install.encode(), 0o755)
                add_bytes(archive, './prerm', remove.encode(), 0o755)
        with (stage / 'data.tar.gz').open('wb') as file, gzip.GzipFile(fileobj=file, mode='wb', mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode='w:', format=tarfile.GNU_FORMAT) as archive:
                archive.add(root, arcname='./Library/iKeyEx', filter=normalize)
                add_bytes(archive, './usr/share/doc/local.retroshuangpin.ikeyex/copyright', DATA_NOTICE.encode(), 0o644)
        (stage / 'debian-binary').write_bytes(b'2.0\n')
        package = stage / 'package.deb'
        write_deb(package, [stage / name for name in ('debian-binary', 'control.tar.gz', 'data.tar.gz')])
        package.replace(destination)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dictionaries', type=Path)
    parser.add_argument('destination', type=Path)
    options = parser.parse_args()
    try:
        make_package(options.dictionaries, options.destination)
    except (ValueError, OSError, sqlite3.Error) as error:
        parser.exit(1, f'{error}\n')
