#!/usr/bin/env python3
"""Проверка: все geo-теги из JSON/профиля существуют в geosite.dat и geoip.dat.

Использование:
    python3 check_dat_tags.py <dat_dir> <tags_json>

<dat_dir>    — каталог с geosite.dat и geoip.dat (например, клон ru-routing-dat)
<tags_json>  — JSON-файл вида {"geosite": [...], "geoip": [...]} (имена без префикса)

Парсит protobuf-контейнер v2ray geo-файлов без внешних зависимостей.
Код возврата 0 — все теги найдены, 1 — есть отсутствующие, 2 — ошибка входа.
"""
import json
import sys


def read_varint(data, pos):
    result = 0
    shift = 0
    while True:
        b = data[pos]
        pos += 1
        result |= (b & 0x7F) << shift
        if not (b & 0x80):
            return result, pos
        shift += 7


def parse_fields(data):
    pos = 0
    n = len(data)
    while pos < n:
        key, pos = read_varint(data, pos)
        field, wt = key >> 3, key & 7
        if wt == 2:
            ln, pos = read_varint(data, pos)
            yield field, data[pos:pos + ln]
            pos += ln
        elif wt == 0:
            v, pos = read_varint(data, pos)
            yield field, v
        elif wt == 5:
            yield field, data[pos:pos + 4]
            pos += 4
        elif wt == 1:
            yield field, data[pos:pos + 8]
            pos += 8
        else:
            return


def dat_tags(path):
    """Теги (lowercase) из geosite.dat / geoip.dat (field 1 = имя в каждой записи)."""
    data = open(path, 'rb').read()
    tags = set()
    for field, val in parse_fields(data):
        if field == 1 and isinstance(val, bytes):
            for f2, v2 in parse_fields(val):
                if f2 == 1 and isinstance(v2, bytes):
                    tags.add(v2.decode('utf-8', 'replace').lower())
                    break
    return tags


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    dat_dir, tags_path = sys.argv[1], sys.argv[2]
    try:
        want = json.load(open(tags_path))
        gs = dat_tags(f"{dat_dir}/geosite.dat")
        gi = dat_tags(f"{dat_dir}/geoip.dat")
    except Exception as e:
        print(f"ERROR: {e}")
        return 2
    missing = []
    for t in want.get('geosite', []):
        if t.lower() not in gs:
            missing.append(f"geosite:{t}")
    for t in want.get('geoip', []):
        if t.lower() not in gi:
            missing.append(f"geoip:{t}")
    print(f"geosite.dat tags: {len(gs)}, geoip.dat tags: {len(gi)}")
    if missing:
        print("MISSING TAGS: " + ", ".join(sorted(set(missing))))
        return 1
    print("ALL TAGS PRESENT")
    return 0


if __name__ == '__main__':
    sys.exit(main())
