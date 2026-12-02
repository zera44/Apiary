#!/usr/bin/env python3
"""Перевіряє нативні бібліотеки 64-бітних архітектур в APK чи AAB на вимогу
Google Play про сторінки пам'яті 16 КБ: розділи LOAD кожного .so мають бути
вирівняні щонайменше на 0x4000 (16 КБ). Бібліотека з 0x1000 (4 КБ) не
завантажиться на телефонах із 16 КБ, а Play не прийме такий застосунок.

    python3 tool/check_native_align.py app-release.apk [ще.aab ...]

32-бітні (armeabi-v7a, x86) не перевіряються: вимога стосується лише 64-бітних.
Виходить з кодом 1, якщо знайдено невирівняну бібліотеку.
"""
import struct
import sys
import zipfile

NEED = 0x4000
ARCHES_64 = ('arm64-v8a', 'x86_64')
PT_LOAD = 1


def load_aligns(data: bytes):
    """p_align усіх розділів LOAD 64-бітного little-endian ELF."""
    if data[:4] != b'\x7fELF' or data[4] != 2 or data[5] != 1:
        return None
    phoff, = struct.unpack_from('<Q', data, 0x20)
    phentsize, phnum = struct.unpack_from('<HH', data, 0x36)
    out = []
    for i in range(phnum):
        off = phoff + i * phentsize
        p_type, = struct.unpack_from('<I', data, off)
        if p_type == PT_LOAD:
            align, = struct.unpack_from('<Q', data, off + 0x30)
            out.append(align)
    return out


def check(path: str):
    bad, total = [], 0
    with zipfile.ZipFile(path) as z:
        for info in z.infolist():
            n = info.filename
            if not n.endswith('.so'):
                continue
            parts = n.split('/')
            # APK: lib/<abi>/x.so, AAB: base/lib/<abi>/x.so
            if len(parts) < 3 or parts[-2] not in ARCHES_64:
                continue
            aligns = load_aligns(z.read(info))
            if aligns is None:
                continue
            total += 1
            if any(a < NEED for a in aligns):
                bad.append((n, max(aligns) if aligns else 0, min(aligns)))
    return total, bad


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    failed = False
    for path in argv[1:]:
        total, bad = check(path)
        print(f'{path}: 64-бітних бібліотек {total}, невирівняних на 16 КБ {len(bad)}')
        for name, _, lo in bad:
            print(f'  ✗ {name}: вирівнювання {lo:#x}, потрібно {NEED:#x}')
        if total == 0:
            print('  ✗ жодної 64-бітної бібліотеки - файл не той?')
            failed = True
        failed = failed or bool(bad)
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
