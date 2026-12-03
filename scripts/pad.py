#!/usr/bin/env python3
"""Pad a single-track .mov to about an hour by repeating its edit-list entry (frames are not copied).
Usage: pad.py <in.mov> <out.mov>. Needs moov after mdat (ffmpeg's default) and version 0 headers.
"""
import math, struct, sys

def atom(kind, body):
    return struct.pack(">I4s", len(body) + 8, kind) + body

def children(buf):
    pos = 0
    while pos < len(buf):
        size, kind = struct.unpack_from(">I4s", buf, pos)
        assert 8 <= size <= len(buf) - pos, "unsupported atom size"
        yield kind, buf[pos + 8:pos + size]
        pos += size

data = open(sys.argv[1], "rb").read()
top, pos = [], 0
while pos < len(data):
    size, kind = struct.unpack_from(">I4s", data, pos)
    assert 8 <= size <= len(data) - pos, "unsupported atom size"
    top.append((kind, pos, size))
    pos += size
assert top[-1][0] != b"mdat" and [k for k, *_ in top].index(b"mdat") < [k for k, *_ in top].index(b"moov")
_, start, size = next(t for t in top if t[0] == b"moov")
moov = list(children(data[start + 8:start + size]))
assert sum(k == b"trak" for k, _ in moov) == 1, "expected one track"

trak = list(children(dict(moov)[b"trak"]))
elst = dict(children(dict(trak)[b"edts"]))[b"elst"]
version_flags, count, length, media_time, rate = struct.unpack(">IIIiI", elst)
assert version_flags >> 24 == 0 and count == 1
timescale = struct.unpack_from(">I", dict(moov)[b"mvhd"], 12)[0]
repeats = math.ceil(3600 * timescale / length)
total = length * repeats

def patched(body, offset):
    assert body[0] == 0, "expected version 0 header"
    return body[:offset] + struct.pack(">I", total) + body[offset + 4:]

new_elst = struct.pack(">II", 0, repeats) + struct.pack(">IiI", length, media_time, rate) * repeats
new_trak = b"".join(
    atom(k, atom(b"elst", new_elst)) if k == b"edts" else atom(k, patched(v, 20) if k == b"tkhd" else v)
    for k, v in trak)
new_moov = b"".join(
    atom(k, new_trak) if k == b"trak" else atom(k, patched(v, 16) if k == b"mvhd" else v)
    for k, v in moov)
with open(sys.argv[2], "wb") as out:
    out.write(data[:start] + atom(b"moov", new_moov) + data[start + size:])
print(f"{repeats} repeats = {total / timescale:.1f} s")
