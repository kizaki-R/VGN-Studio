# Synthetic Master test page

Run `python3 Scripts/generate-fixture.py` from the package root to rebuild the 256-byte page from constants. Run with `--check` to verify it without modifying files. There are no device inputs.

The generator fills unassigned bytes with 0xFF and encodes DPI slots, colors, buttons, lighting and sensor settings. Each record sums to 0x55 modulo 256, including the pairs starting at offsets 181, 183 and 185. All 26 read blocks contain nonzero data, including the six-byte tail. Tests inject missing or corrupt data separately. This fixture is for virtual devices only. Never restore it to hardware.
