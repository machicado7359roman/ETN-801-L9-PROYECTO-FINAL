"""Prepara los rótulos de la reproducción y convierte los píxeles RGB de ModelSim a PNG."""

import argparse
import struct
import zlib
from pathlib import Path


def prepare_labels(cells, replay, output, zoom):
    image = cells.read_text(encoding="ascii").splitlines()
    hall, pwm = map(int, replay.read_text(encoding="ascii").splitlines()[-1].split())

    def write(row, column, label):
        for i, character in enumerate(label):
            index = row * 128 + column + i
            image[index] = image[index][:2] + f"{ord(character):02X}"

    write(3, 7, f"{hall:4}")
    write(3, 51, f"{pwm / 10:4.1f}")
    write(3, 72, "REPRODUCCION DEL MODELO PID")
    write(4, 11, f"{hall:08b}")
    if zoom == 8:
        write(6, 83, "ESCALA +/-8 ")
        write(8, 10, "  +8")
        write(24, 10, "  -8")
    output.write_text("\n".join(image) + "\n", encoding="ascii")


def write_png(capture, output):
    pixels = [bytes.fromhex(row) for row in capture.read_text(encoding="ascii").splitlines()]
    if len(pixels) != 768 or any(len(row) != 3072 for row in pixels):
        raise ValueError("Expected 1024 × 768 RGB pixels from ModelSim")

    def chunk(kind, data):
        payload = kind + data
        return struct.pack("!I", len(data)) + payload + struct.pack("!I", zlib.crc32(payload))

    output.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack("!IIBBBBB", 1024, 768, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(b"".join(b"\0" + row for row in pixels), 9))
        + chunk(b"IEND", b"")
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--replay", type=Path)
    parser.add_argument("--zoom", type=int, choices=(8, 32), default=32)
    args = parser.parse_args()
    if args.replay:
        prepare_labels(args.input, args.replay, args.output, args.zoom)
    else:
        write_png(args.input, args.output)
