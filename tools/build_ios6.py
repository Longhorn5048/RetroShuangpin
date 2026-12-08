#!/usr/bin/env python3
"""Build and package the experimental iOS 6 Substrate adapter on macOS."""

import argparse
import gzip
import hashlib
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tarfile
import tempfile

from package_rootful import add_bytes, normalize, write_deb


ROOT = Path(__file__).resolve().parents[1]
ADAPTER = ROOT / 'legacy/ios6'
TWEAK_DIR = 'Library/MobileSubstrate/DynamicLibraries'
DATA_DIR = 'Library/Application Support/RetroShuangpin6'
LIBRARY = 'RetroShuangpin6.dylib'
LAYOUTS = ('microsoft', 'flypy', 'ziranma', 'sogou')
DATA_NOTICE = b'''The dictionaries derive from CC-CEDICT (MDBG and its contributors).
CC-CEDICT is based on CEDICT by Paul Andrew Denisowski (1997-1998).
Data license: https://creativecommons.org/licenses/by-sa/4.0/
Source: https://www.mdbg.net/chinese/dictionary?page=cc-cedict
'''


def verify_code_directory(image, offset, size):
    signature = image[offset:offset + size]
    magic, length, count = struct.unpack_from('>III', signature)
    if magic != 0xFADE0CC0 or length > len(signature) or 12 + count * 8 > length:
        raise ValueError('Invalid embedded code signature')
    blobs = [struct.unpack_from('>II', signature, 12 + index * 8) for index in range(count)]
    if any(slot == 0x10000 for slot, _ in blobs):
        raise ValueError('Unexpected CMS signature in the jailbreak test build')
    for slot, position in blobs:
        if slot != 0:
            continue
        (magic, directory_size, _, _, hash_offset, _, _, pages, code_limit,
         hash_size, hash_type, _, page_shift) = struct.unpack_from('>9I4B', signature, position)
        if (magic != 0xFADE0C02 or hash_size != 20 or hash_type != 1 or
                code_limit != offset or page_shift not in (12, 14) or position + directory_size > length):
            raise ValueError('Expected an ad-hoc SHA-1 CodeDirectory for the complete Mach-O')
        page_size = 1 << page_shift
        if pages != (code_limit + page_size - 1) // page_size or hash_offset + pages * hash_size > directory_size:
            raise ValueError('Invalid code page count or hash table')
        for page in range(pages):
            start = page * page_size
            stored = position + hash_offset + page * hash_size
            digest = hashlib.sha1(image[start:min(start + page_size, code_limit)]).digest()
            if digest != signature[stored:stored + hash_size]:
                raise ValueError(f'Incorrect SHA-1 signature on code page {page}')
        return
    raise ValueError('Missing primary CodeDirectory')


def inspect_dylib(path):
    architectures = subprocess.check_output(['xcrun', 'lipo', '-archs', path], text=True).split()
    commands = subprocess.check_output(['xcrun', 'otool', '-l', path], text=True)
    version = re.search(r'cmd LC_VERSION_MIN_IPHONEOS\s+cmdsize \d+\s+version ([\d.]+)\s+sdk ([\d.]+)', commands)
    if architectures != ['armv7'] or not version or version.groups() != ('6.0', '6.1'):
        raise ValueError('Expected ARMv7 with deployment target 6.0 and SDK 6.1')
    signature = re.search(r'cmd LC_CODE_SIGNATURE\s+cmdsize \d+\s+dataoff (\d+)\s+datasize (\d+)', commands)
    if not signature or 'LC_DYLD_CHAINED_FIXUPS' in commands or '__DATA_CONST' in commands:
        raise ValueError('Missing signature or unsupported linked binary format for iOS 6')
    verify_code_directory(path.read_bytes(), *map(int, signature.groups()))


def package(sdk, linker, ldid, destination):
    if not (sdk / 'usr/lib/libSystem.dylib').is_file() or not linker.is_file():
        raise ValueError('Supply the iPhoneOS 6.1 SDK and an ARMv7-capable classic ld64')
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as path:
        staging = Path(path)
        libraries = staging / TWEAK_DIR
        data = staging / DATA_DIR
        libraries.mkdir(parents=True)
        data.mkdir(parents=True)
        for scheme in LAYOUTS:
            name = scheme + '.sqlite'
            shutil.copyfile(ROOT / 'data/generated' / name, data / name)
        lib = libraries / LIBRARY
        subprocess.run([
            'xcrun', '--sdk', 'iphoneos', 'clang', '-target', 'armv7-apple-ios6.0', '-isysroot', sdk,
            '-fno-objc-arc', '-fno-modules', '-Wall', '-Wextra', '-Werror', '-Wno-unused-parameter',
            '-O2', '-dynamiclib', f'--ld-path={linker}', '-mlinker-version=450',
            '-Wl,-sdk_version,6.1', '-Wl,-no_data_const', '-Wl,-no_fixup_chains',
            f'-Wl,-install_name,/{TWEAK_DIR}/{LIBRARY}',
            '-framework', 'UIKit', '-framework', 'Foundation', '-framework', 'QuartzCore',
            '-framework', 'CoreGraphics', '-lsqlite3',
            ROOT / 'RetroShuangpin.m', ADAPTER / 'ModeRegistry.m', ADAPTER / 'Tweak.m', '-o', lib,
        ], check=True)
        subprocess.run([ldid, '-S', '-Hsha1', lib], check=True)
        inspect_dylib(lib)
        shutil.copyfile(ADAPTER / 'RetroShuangpin6.plist', libraries / 'RetroShuangpin6.plist')

        with (staging / 'control.tar.gz').open('wb') as file, gzip.GzipFile(fileobj=file, mode='wb', mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode='w:', format=tarfile.GNU_FORMAT) as archive:
                add_bytes(archive, './control', (ADAPTER / 'control').read_bytes(), 0o644)
        with (staging / 'data.tar.gz').open('wb') as file, gzip.GzipFile(fileobj=file, mode='wb', mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode='w:', format=tarfile.GNU_FORMAT) as archive:
                for folder in (libraries, data):
                    archive.add(folder, arcname='./' + str(folder.relative_to(staging)), filter=normalize)
                add_bytes(archive, './usr/share/doc/local.retroshuangpin.ios6/copyright', DATA_NOTICE, 0o644)
        (staging / 'debian-binary').write_bytes(b'2.0\n')
        output = staging / 'package.deb'
        write_deb(output, [staging / name for name in ('debian-binary', 'control.tar.gz', 'data.tar.gz')])
        output.replace(destination)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--linker', required=True, type=Path)
    parser.add_argument('--ldid', default='ldid')
    parser.add_argument('destination', type=Path)
    arguments = parser.parse_args()
    try:
        package(arguments.sdk.resolve(), arguments.linker.resolve(), arguments.ldid, arguments.destination.resolve())
    except (ValueError, OSError, struct.error, subprocess.CalledProcessError) as error:
        parser.exit(1, f'{error}\n')
