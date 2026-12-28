"""Normalize only the outer ownership of a local, unsigned pkgbuild archive."""
import hashlib
from pathlib import Path
import struct
import sys
from xml.etree import ElementTree as ET
import zlib

HEADER = struct.Struct(">4sHHQQI")


def require(ok):
    if not ok:
        raise ValueError("Unexpected, signed or corrupt XAR. Refusing to repackage.")


def clean(data):
    magic, size, version, packed, raw, algo = HEADER.unpack_from(data)
    require((magic, size, version) == (b"xar!", HEADER.size, 1))
    method = {1: "sha1", 3: "sha256", 4: "sha512"}.get(algo)
    require(method is not None)
    xml = data[size:size+packed]
    heap = data[size+packed:]
    plain = zlib.decompress(xml)
    require(len(plain) == raw)
    doc = ET.fromstring(plain)
    toc = doc.find("toc")
    require(toc is not None and not any("signature" in e.tag.lower() for e in doc.iter()))
    require({f.findtext("name") for f in toc.findall("file")} == {"Bom", "PackageInfo", "Payload"})
    checksum = toc.find("checksum")
    digest = hashlib.new(method, xml).digest()
    require(checksum is not None and checksum.get("style") == method)
    require(checksum.findtext("offset") == "0" and int(checksum.findtext("size")) == len(digest))
    require(heap.startswith(digest))
    for file in toc.findall("file"):
        for key, val in dict(uid="0", gid="0", user="root", group="wheel").items():
            node = file.find(key)
            if node is not None:
                node.text = val
    new = ET.tostring(doc, encoding="utf-8", xml_declaration=True)
    compressed = zlib.compress(new, 9)
    header = HEADER.pack(magic, size, version, len(compressed), len(new), algo)
    return header + compressed + hashlib.new(method, compressed).digest() + heap[len(digest):]


if __name__ == "__main__":
    result = clean(Path(sys.argv[1]).read_bytes())
    require(clean(result) == result)
    with Path(sys.argv[2]).open("xb") as out:
        out.write(result)
