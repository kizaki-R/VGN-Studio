"""Rebuild the synthetic Master test page without reading a device or a dump."""
import argparse
from pathlib import Path

target = Path(__file__).resolve().parents[1] / "Tests/VGNKitTests/fixtures/dragonfly3-master-synthetic-0x100.hex"
page = bytearray([0xFF] * 256)  # erased, unassigned bytes
used = set()


def record(offset, *values):
    data = bytes((*values, (0x55 - sum(values)) & 0xFF))
    indices = range(offset, offset + len(data))
    assert indices.stop <= len(page) and used.isdisjoint(indices)
    used.update(indices)
    page[offset:indices.stop] = data


for address, value in {
    0: 1, 2: 6, 4: 4, 10: 1, 76: 2, 78: 128, 80: 3, 82: 0,
    167: 0, 169: 8, 171: 1, 173: 6, 175: 0, 177: 0, 179: 0,
    181: 0, 183: 6, 185: 0, 189: 0, 191: 1, 225: 0,
}.items():
    record(address, value)

for index, dpi in enumerate([1200, 2000, 3600, 4800, 6000, 8000, 36000, 36000]):
    doubled = dpi == 36000
    axis = dpi // (100 if doubled else 50) - 1
    nibble = ((axis >> 8) << 2) | int(doubled)
    record(12 + 4 * index, axis & 255, axis & 255, nibble * 0x11)

for index, rgb in enumerate([0xFF0000, 0x0000FF, 0x00FF00, 0xFFFF00, 0x00FFFF] + [0xFF00FF] * 3):
    record(44 + 4 * index, *rgb.to_bytes(3, "big"))

for index, (kind, button) in enumerate([(1, 1), (1, 2), (1, 4), (2, 1), (1, 16), (2, 1)]):
    record(96 + 4 * index, kind, button, 0)
record(160, 1, 255, 0, 255, 8, 8)

assert len(page) == 256 and all(any(page[i:i+10]) for i in range(0, 256, 10))
encoded = page.hex().upper() + "\n"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--check", action="store_true")
if parser.parse_args().check:
    if target.read_text(encoding="ascii") != encoded:
        raise SystemExit("Stale synthetic fixture")
else:
    target.write_text(encoded, encoding="ascii")
