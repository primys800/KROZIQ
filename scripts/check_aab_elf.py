"""Fail closed on candidate manifest or native 16 KiB alignment errors."""
import struct
import sys
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

bundle, manifest, config = sys.argv[1:]
android = "{http://schemas.android.com/apk/res/android}"
root = ET.parse(manifest).getroot()
assert root.get("package") == "com.kroziq.game", "Unexpected app package"
sdk = root.find("uses-sdk")
assert sdk is not None and int(sdk.get(android+"targetSdkVersion", "0")) >= 36, "Target API below 36"
assert int(sdk.get(android+"minSdkVersion", "0")) == 24, "Unexpected min SDK (expected 24)"
app = root.find("application")
assert app is not None and app.get(android+"debuggable", "false") == "false", "Debuggable release candidate"
assert app.get(android+"allowBackup", "true") == "false", "Backup unexpectedly enabled"
for name in ("KroziqOAuthCallback","KroziqMessagingService","KroziqNotificationClick"):
    assert any(x.get(android+"name","").endswith(name) for x in app), "Missing native component "+name
assert "PAGE_ALIGNMENT_16K" in Path(config).read_text(), "Bundle does not request 16 KiB ZIP alignment"
count = 0
with zipfile.ZipFile(bundle) as z:
    names = [n for n in z.namelist() if "/lib/" in n and n.endswith(".so")]
    assert any("/arm64-v8a/" in n for n in names), "ARM64 libraries missing"
    for name in names:
        data = z.read(name)
        assert data[:4] == b"\x7fELF" and data[5] == 1, "Unsupported ELF: "+name
        cls = data[4]
        if cls == 2:
            phoff = struct.unpack_from("<Q", data, 32)[0]
            entsize, number = struct.unpack_from("<HH", data, 54)
            layout = "<IIQQQQQQ"
        elif cls == 1:
            phoff = struct.unpack_from("<I", data, 28)[0]
            entsize, number = struct.unpack_from("<HH", data, 42)
            layout = "<IIIIIIII"
        else:
            raise AssertionError("Invalid ELF class: "+name)
        loads = 0
        for i in range(number):
            h = struct.unpack_from(layout, data, phoff + i*entsize)
            if h[0] != 1:
                continue
            offset, vaddr = (h[2],h[3]) if cls==2 else (h[1],h[2])
            alignment = h[-1]
            assert alignment >= 16384 and (vaddr-offset)%16384 == 0, "Unaligned PT_LOAD: "+name
            loads += 1
        assert loads, "No load segments: "+name
        count += 1
        print("16 KiB ELF OK:",name)
print(f"PASS: target API {sdk.get(android+'targetSdkVersion')}, {count} native libraries, bundle alignment")
