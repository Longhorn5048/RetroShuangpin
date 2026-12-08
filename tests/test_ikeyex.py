import io
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tarfile
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from package_ikeyex import LAYOUT_ID, LAYOUTS, make_package


class IKeyExPackageTests(unittest.TestCase):
    def test_package_registers_eight_modes_with_reachable_codes(self):
        with tempfile.TemporaryDirectory() as directory:
            package = Path(directory) / 'ikeyex.deb'
            make_package(ROOT / 'data/generated', package)
            control = subprocess.check_output(['ar', 'p', package, 'control.tar.gz'])
            payload = subprocess.check_output(['ar', 'p', package, 'data.tar.gz'])
        with tarfile.open(fileobj=io.BytesIO(control), mode='r:gz') as archive:
            install = archive.extractfile('./postinst').read()
            remove = archive.extractfile('./prerm').read()
            for script in (install, remove):
                subprocess.run(['sh', '-n'], input=script, check=True)
            self.assertIn(b'firmware (<< 3.2)', archive.extractfile('./control').read())
            self.assertNotIn(b'"$kbman" activate', install)
            self.assertEqual(install.count(b'"$kbman" register'), 8)
            self.assertEqual(remove.count(b'"$kbman" unregister'), 8)

        with tarfile.open(fileobj=io.BytesIO(payload), mode='r:gz') as archive:
            layout = plistlib.load(archive.extractfile(f'./Library/iKeyEx/Keyboards/{LAYOUT_ID}.keyboard/layout.plist'))['Alphabet']
            self.assertEqual([len(row) for row in layout['texts']] + [0], layout['arrangement'])
            self.assertIn(';', layout['texts'][1])
            accessible = set(''.join(''.join(row) for row in layout['texts']))
            for name, (_, _, ing) in LAYOUTS.items():
                for label, language, word in (('hans', 'zh-Hans', '双拼'), ('hant', 'zh-Hant', '雙拼')):
                    identifier = f'retroshuangpin.{name}.{label}'
                    self.assertIn(identifier.encode(), install)
                    bundle = f'./Library/iKeyEx/InputManagers/{identifier}.ime'
                    info = plistlib.load(archive.extractfile(bundle + '/Info.plist'))
                    self.assertEqual(info['IKXLanguage'], language)
                    cin = archive.extractfile(bundle + '/' + info['UIKeyboardInputManagerClass']).read().decode()
                    self.assertNotIn('\r', cin)
                    key_table = cin.split('%keyname begin\n', 1)[1].split('%keyname end\n', 1)[0]
                    declared = {line[0] for line in key_table.splitlines()}
                    self.assertTrue(declared <= accessible)
                    self.assertEqual(';' in declared, ing == ';')
                    self.assertRegex(cin, re.compile(r'^m' + re.escape(ing) + ' 明$', re.M))
                    self.assertIn(('ulpb' if name == 'flypy' else 'udpn') + ' ' + word, cin)
                    entries = cin.split('%chardef begin\n', 1)[1].split('%chardef end\n', 1)[0]
                    for line in entries.splitlines():
                        code, candidate = line.split(' ', 1)
                        self.assertTrue(2 <= len(code) <= 8 and len(code) % 2 == 0)
                        self.assertTrue(set(code) <= declared and candidate)


if __name__ == '__main__':
    unittest.main()
