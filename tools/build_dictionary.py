#!/usr/bin/env python3
"""Build offline Shuangpin indexes from a CC-CEDICT export."""

import argparse
import gzip
from itertools import product
from functools import lru_cache
from pathlib import Path
import re
import sqlite3
import tempfile


MICROSOFT = {
    'a': 'a', 'o': 'o', 'e': 'e', 'i': 'i', 'u': 'u', 'v': 'y', 'ai': 'l',
    'ei': 'z', 'ao': 'k', 'ou': 'b', 'an': 'j', 'en': 'f', 'ang': 'h', 'eng': 'g',
    'ong': 's', 'ia': 'w', 'ie': 'x', 'iao': 'c', 'iu': 'q', 'ian': 'm', 'in': 'n',
    'iang': 'd', 'ing': ';', 'iong': 's', 'ua': 'w', 'uo': 'o', 'uai': 'y', 'ui': 'v',
    'uan': 'r', 'un': 'p', 'uang': 'd', 'ue': 't', 've': 't', 'van': 'r', 'vn': 'p',
    'er': 'r',
}
MICROSOFT_ZERO = {
    'a': ('aa', 'oa'), 'ai': ('al', 'ol'), 'an': ('aj', 'oj'), 'ang': ('ah', 'oh'),
    'ao': ('ak', 'ok'), 'e': ('ee', 'oe'), 'ei': ('ez', 'oz'), 'en': ('ef', 'of'),
    'eng': ('eg', 'og'), 'er': ('er', 'or'), 'o': ('oo',), 'ou': ('ob',),
}
NATURAL = dict(MICROSOFT, v='v', ing='y')
FLYPY = dict(NATURAL, ei='w', ao='c', ou='z', ui='v', ai='d', ia='x', ua='x',
             ie='p', iao='n', in_='b', iang='l', uang='l', ing='k', uai='k', un='y', vn='y')
FLYPY['in'] = FLYPY.pop('in_')
LAYOUTS = {'microsoft': MICROSOFT, 'sogou': MICROSOFT, 'ziranma': NATURAL, 'flypy': FLYPY}
INITIALS = {'zh': 'v', 'ch': 'i', 'sh': 'u'}
ENTRY = re.compile(r'^([^\s]+) ([^\s]+) \[([a-zA-ZüÜvV:1-5 ]+)\] /')
COMMON = '的 一 是 在 不 了 有 和 人 这 中 为 上 个 国 我 你 他 她 好 要 可 以 大 来 到 说 时 会 都 就 请 问 名 明 京 清 情 平 行 形 听 安 爱 吃 学 用 新 旧 简 繁'.split()
COMMON += '你好 你们 我们 谢谢 请问 再见 中国 中国人 中文 汉字 汉语 拼音 双拼 输入法 北京 上海 香港 台湾 电脑 电话 手机 测试 使用 现在 今天 明天 早上好 对不起 没关系 沒關係 请听 清明 进行 平安'.split()
RANK = {word: rank for rank, word in enumerate(COMMON)}


@lru_cache(maxsize=4096)
def spell(syllable, layout='microsoft'):
    """Return the accepted two-key spellings for one CC-CEDICT syllable."""
    syllable = syllable.lower().rstrip('12345').replace('u:', 'v').replace('ü', 'v')
    finals = LAYOUTS[layout]
    if syllable in MICROSOFT_ZERO:
        if layout == 'microsoft':
            return MICROSOFT_ZERO[syllable]
        if layout == 'sogou':
            return ('o' + finals[syllable],)
        primary = syllable if len(syllable) == 2 else syllable[0] + finals[syllable]
        alternate = syllable[0] + finals[syllable]
        return tuple(dict.fromkeys((primary, alternate)))
    match = re.fullmatch(r'(zh|ch|sh|[bpmfdtnlgkhjqxrzcsyw])([a-z]+)', syllable)
    if not match or match[2] not in finals:
        return ()
    initial, final = match.groups()
    first = INITIALS.get(initial, initial)
    if final == 'u' and initial in 'jqxy':
        return (first + 'u', first + finals['v'])
    if layout == 'microsoft' and final in ('ue', 've'):
        return (first + 't', first + 'v')
    return (first + finals[final],)


def han(word):
    return all('\u3400' <= char <= '\u9fff' or '\U00020000' <= char <= '\U000323af' for char in word)


def build(source, destination, layout):
    with tempfile.TemporaryDirectory(dir=destination.parent) as staging:
        pending = Path(staging) / 'dictionary.sqlite'
        with sqlite3.connect(pending) as db, gzip.open(source, 'rt', encoding='utf-8') as entries:
            db.execute('PRAGMA legacy_file_format = ON')
            db.execute('CREATE TABLE entries (code TEXT, simplified TEXT, traditional TEXT, rank INTEGER, '
                       'PRIMARY KEY (code, simplified, traditional))')
            for line in entries:
                match = ENTRY.match(line)
                if not match:
                    continue
                traditional, simplified, reading = match.groups()
                syllables = reading.split()
                if len(syllables) != len(simplified) or not 1 <= len(syllables) <= 8:
                    continue
                if not han(simplified) or not han(traditional):
                    continue
                spellings = [spell(syllable, layout) for syllable in syllables]
                rank = RANK.get(simplified, 1000)
                db.executemany('INSERT OR IGNORE INTO entries VALUES (?, ?, ?, ?)',
                               ((''.join(keys), simplified, traditional, rank) for keys in product(*spellings)))
        pending.replace(destination)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='CC-CEDICT UTF-8 .gz export')
    parser.add_argument('destination', type=Path, help='Directory for the four SQLite indexes')
    options = parser.parse_args()
    options.destination.mkdir(parents=True, exist_ok=True)
    for layout in LAYOUTS:
        build(options.source, options.destination / (layout + '.sqlite'), layout)
