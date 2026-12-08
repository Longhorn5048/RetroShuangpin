import io
from pathlib import Path
import plistlib
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from build_dictionary import spell
from package_rootful import check_bundle, pack


class LayoutTests(unittest.TestCase):
    def test_ing_and_common_layout_differences(self):
        expected = {
            'microsoft': ('m;', 'ud', 'hk', 'ol'),
            'sogou': ('m;', 'ud', 'hk', 'ol'),
            'flypy': ('mk', 'ul', 'hc', 'ai'),
            'ziranma': ('my', 'ud', 'hk', 'ai'),
        }
        for name, codes in expected.items():
            for reading, code in zip(('ming2', 'shuang1', 'hao3', 'ai4'), codes):
                with self.subTest(layout=name, reading=reading):
                    self.assertIn(code, spell(reading, name))

    def test_zero_initial_and_umlaut(self):
        self.assertEqual(spell('ai4', 'sogou'), ('ol',))
        self.assertIn('ny', spell('nü3', 'microsoft'))
        self.assertEqual(spell('nu:3', 'ziranma'), ('nv',))
        self.assertEqual(spell('lve4', 'flypy'), ('lt',))

    def test_dictionary_and_two_registrations_per_layout(self):
        samples = {'microsoft': 'udpn', 'sogou': 'udpn', 'flypy': 'ulpb', 'ziranma': 'udpn'}
        for name, code in samples.items():
            with self.subTest(layout=name):
                path = ROOT / 'data' / 'generated' / (name + '.sqlite')
                with sqlite3.connect(path.resolve().as_uri() + '?mode=ro', uri=True) as db:
                    self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
                    row = db.execute('SELECT 1 FROM entries WHERE code=? AND simplified=? AND traditional=?',
                                     (code, '双拼', '雙拼')).fetchone()
                    self.assertIsNotNone(row)
        identifiers, modes = set(), set()
        for path in (ROOT / 'Generated').glob('*.plist'):
            with path.open('rb') as file:
                info = plistlib.load(file)
            if 'NSExtension' not in info:
                continue
            extension = info['NSExtension']
            attributes = extension['NSExtensionAttributes']
            self.assertEqual(extension['NSExtensionPointIdentifier'], 'com.apple.keyboard-service')
            self.assertIs(attributes['RequestsOpenAccess'], False)
            self.assertNotIn(path.stem, identifiers)
            identifiers.add(path.stem)
            modes.add((info['RSLayout'], attributes['PrimaryLanguage']))
        self.assertEqual(len(identifiers), 8)
        self.assertEqual(modes, {(name, lang) for name in samples for lang in ('zh-Hans', 'zh-Hant')})


class PackageTests(unittest.TestCase):
    def test_rejects_a_modern_build(self):
        with self.assertRaisesRegex(ValueError, 'requires 15.0'):
            check_bundle(Path('RetroShuangpin.app'), {'MinimumOSVersion': '15.0'})

    def test_archive_format_and_install_path(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            app = root / 'Test.app'
            app.mkdir()
            (app / 'Info.plist').write_bytes(plistlib.dumps({'test': True}))
            package = root / 'package.deb'
            pack(app, package, '0.2.0')
            self.assertEqual(subprocess.check_output(['ar', 't', package]).splitlines(),
                             [b'debian-binary', b'control.tar.gz', b'data.tar.gz'])
            for name in ('control', 'data'):
                compressed = subprocess.check_output(['ar', 'p', package, name + '.tar.gz'])
                with tarfile.open(fileobj=io.BytesIO(compressed), mode='r:gz') as archive:
                    if name == 'control':
                        self.assertIn(b'firmware (>= 8.0), firmware (<< 11.0)', archive.extractfile('./control').read())
                        for script in ('./postinst', './postrm'):
                            self.assertEqual(archive.getmember(script).mode, 0o755)
                    else:
                        self.assertIsNotNone(archive.extractfile('./Applications/RetroShuangpin.app/Info.plist'))


if __name__ == '__main__':
    unittest.main()
