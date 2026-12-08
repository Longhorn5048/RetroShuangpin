#!/usr/bin/env python3
"""Package a signed iOS 8–10 device build for a rootful Cydia installation."""

import argparse
import gzip
from io import BytesIO
import plistlib
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile


LAYOUTS = {'microsoft', 'flypy', 'ziranma', 'sogou'}
LANGUAGES = {'zh-Hans', 'zh-Hant'}
REFRESH = '''#!/bin/sh
set -eu
if command -v uicache >/dev/null 2>&1; then
    if command -v su >/dev/null 2>&1; then
        su mobile -c uicache || uicache || true
    else
        uicache || true
    fi
fi
'''


def tool(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.STDOUT)


def read_bundle(bundle):
    with (bundle / 'Info.plist').open('rb') as file:
        return plistlib.load(file)


def check_bundle(bundle, info):
    minimum = info.get('MinimumOSVersion', '')
    if not re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,2}', minimum) or tuple(int(v) for v in minimum.split('.')) > (8, 0, 0):
        raise ValueError(f'{bundle.name} requires {minimum or "an unknown version"}; build for iOS 8.0')
    if info.get('CFBundleSupportedPlatforms') != ['iPhoneOS']:
        raise ValueError(f'{bundle.name} is not an iOS device build')

    name = info.get('CFBundleExecutable', '')
    if not re.fullmatch(r'[A-Za-z0-9._-]+', name) or name in ('.', '..'):
        raise ValueError(f'Invalid executable name in {bundle.name}')
    executable = bundle / name
    architectures = set(tool('xcrun', 'lipo', '-archs', str(executable)).split())
    if not {'armv7', 'arm64'}.issubset(architectures):
        raise ValueError(f'{bundle.name} needs both armv7 and arm64 slices')
    load_commands = tool('xcrun', 'otool', '-arch', 'all', '-l', str(executable))
    legacy_commands = re.findall(r'cmd LC_VERSION_MIN_IPHONEOS\s+cmdsize \d+\s+version ([\d.]+)', load_commands)
    if len(legacy_commands) < len(architectures) or any(tuple(map(int, value.split('.'))) > (8, 0, 0) for value in legacy_commands):
        raise ValueError(f'{bundle.name} does not declare an iOS 8 deployment target in each Mach-O slice')
    tool('codesign', '--verify', str(bundle))


def validate(app):
    if not app.is_dir() or app.suffix != '.app' or app.is_symlink():
        raise ValueError('Choose the signed RetroShuangpin.app directory')
    if any(path.is_symlink() for path in app.rglob('*')):
        raise ValueError('Use an application bundle without symlinks')
    info = read_bundle(app)
    app_id = info.get('CFBundleIdentifier', '')
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9.-]+', app_id):
        raise ValueError('Invalid application bundle identifier')
    check_bundle(app, info)

    pairs, identifiers = set(), set()
    for extension in sorted((app / 'PlugIns').glob('*.appex')):
        details = read_bundle(extension)
        registration = details.get('NSExtension', {})
        attributes = registration.get('NSExtensionAttributes', {})
        layout, language = details.get('RSLayout'), attributes.get('PrimaryLanguage')
        identifier = details.get('CFBundleIdentifier', '')
        if (registration.get('NSExtensionPointIdentifier') != 'com.apple.keyboard-service' or
                attributes.get('RequestsOpenAccess') is not False or
                layout not in LAYOUTS or language not in LANGUAGES or (layout, language) in pairs or
                not identifier.startswith(app_id + '.') or identifier in identifiers):
            raise ValueError(f'Unexpected keyboard registration in {extension.name}')
        if not (extension / (layout + '.sqlite')).is_file():
            raise ValueError(f'Missing dictionary in {extension.name}')
        pairs.add((layout, language))
        identifiers.add(identifier)
        check_bundle(extension, details)
    if pairs != {(layout, language) for layout in LAYOUTS for language in LANGUAGES}:
        raise ValueError('The app must contain all eight independent keyboard extensions')

    version = info['CFBundleShortVersionString']
    if not re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,2}', version):
        raise ValueError('Invalid package version')
    return version


def add_bytes(archive, name, content, mode):
    item = tarfile.TarInfo(name)
    item.size = len(content)
    item.mode = mode
    archive.addfile(item, BytesIO(content))


def normalize(item):
    item.uid = item.gid = item.mtime = 0
    item.uname = item.gname = 'root'
    item.mode = 0o755 if item.isdir() or item.mode & 0o111 else 0o644
    return item


def write_deb(destination, members):
    with destination.open('wb') as archive:
        archive.write(b'!<arch>\n')
        for path in members:
            size = path.stat().st_size
            header = f'{path.name:16}{0:<12}{0:<6}{0:<6}{"100644":8}{size:<10}`\n'
            archive.write(header.encode('ascii'))
            with path.open('rb') as member:
                shutil.copyfileobj(member, archive)
            if size % 2:
                archive.write(b'\n')


def pack(app, destination, version):
    control = f'''Package: local.retroshuangpin
Name: 旧版双拼
Version: {version}
Architecture: iphoneos-arm
Maintainer: RetroShuangpin contributors
Section: Keyboards
Depends: firmware (>= 8.0), firmware (<< 11.0)
Description: Offline Shuangpin keyboards for legacy iOS
'''
    with tempfile.TemporaryDirectory(dir=destination.parent) as sandbox:
        root = Path(sandbox)
        (root / 'debian-binary').write_bytes(b'2.0\n')
        with (root / 'control.tar.gz').open('wb') as file, gzip.GzipFile(fileobj=file, mode='wb', mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode='w:', format=tarfile.GNU_FORMAT) as archive:
                add_bytes(archive, './control', control.encode(), 0o644)
                add_bytes(archive, './postinst', REFRESH.encode(), 0o755)
                add_bytes(archive, './postrm', REFRESH.encode(), 0o755)
        with (root / 'data.tar.gz').open('wb') as file, gzip.GzipFile(fileobj=file, mode='wb', mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode='w:', format=tarfile.GNU_FORMAT) as archive:
                archive.add(app, arcname='./Applications/RetroShuangpin.app', filter=normalize)
        write_deb(root / 'package.deb', [root / name for name in ('debian-binary', 'control.tar.gz', 'data.tar.gz')])
        (root / 'package.deb').replace(destination)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('app', type=Path)
    parser.add_argument('destination', type=Path)
    options = parser.parse_args()
    try:
        version = validate(options.app)
        pack(options.app, options.destination, version)
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f'{error}\n')
