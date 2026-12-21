#!/usr/bin/env python3
"""Validate the bundled VG258QM EDID and force_edid argument handling."""
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
EDID_PATH = ROOT / "edid" / "vg258qm_edid.bin"
FORCE_EDID = ROOT / "bin" / "force_edid"


def dtd_timing(t):
    """Return (refresh_hz, h_active, v_active) for an 18-byte detailed timing."""
    pclk = ((t[1] << 8) | t[0]) * 10000
    h_active = t[2] | ((t[4] & 0xF0) << 4)
    h_blank = t[3] | ((t[4] & 0x0F) << 8)
    v_active = t[5] | ((t[7] & 0xF0) << 4)
    v_blank = t[6] | ((t[7] & 0x0F) << 8)
    if not pclk:
        return None
    total = (h_active + h_blank) * (v_active + v_blank)
    return pclk / total, h_active, v_active


def main():
    data = EDID_PATH.read_bytes()
    assert len(data) == 256, f"expected a 256-byte EDID, got {len(data)} bytes"
    assert data[:8] == bytes([0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]), "bad EDID header"
    assert sum(data[:128]) % 256 == 0, "base block checksum is invalid"
    assert sum(data[128:]) % 256 == 0, "CTA extension checksum is invalid"

    vendor = (data[8] << 8) | data[9]
    product = (data[11] << 8) | data[10]
    name = data[95:108].decode("ascii", "replace").strip("\n ")
    assert vendor == 0x06B3, f"unexpected vendor 0x{vendor:04x}"
    assert product == 0x2582, f"unexpected product 0x{product:04x}"
    assert name == "VG258QM", f"unexpected product name {name!r}"

    timings = [dtd_timing(data[54:72])]
    ext = data[128:]
    assert ext[0] == 0x02, "missing CTA-861 extension"
    offset = ext[2]
    while offset + 18 <= len(ext):
        t = ext[offset:offset + 18]
        if t[0] == 0 and t[1] == 0:
            break
        timings.append(dtd_timing(t))
        offset += 18

    rates = []
    for timing in timings:
        assert timing is not None, "zero-pixel-clock detailed timing"
        refresh, h_active, v_active = timing
        assert (h_active, v_active) == (1920, 1080), f"unexpected timing {h_active}x{v_active}"
        rates.append(round(refresh))
    assert sorted(rates) == [60, 120, 144, 240], f"unexpected refresh rates: {rates}"

    with tempfile.NamedTemporaryFile(delete=False) as bad:
        bad.write(b"\x00" * 128)
        bad_path = bad.name
    try:
        result = subprocess.run(
            [str(FORCE_EDID), bad_path, "--dry-run"],
            capture_output=True,
            text=True,
        )
        assert result.returncode != 0, "force_edid accepted an invalid EDID"
    finally:
        pathlib.Path(bad_path).unlink(missing_ok=True)

    print(
        f"EDID OK: {name}, vendor=0x{vendor:04x}, product=0x{product:04x}, "
        f"modes={sorted(rates)} Hz"
    )
    print("force_edid CLI validation OK")


if __name__ == "__main__":
    main()
