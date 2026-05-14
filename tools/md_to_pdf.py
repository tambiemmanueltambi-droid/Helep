from __future__ import annotations

import sys
import textwrap
from pathlib import Path


PAGE_W = 612
PAGE_H = 792
LEFT = 54
TOP = 738
LINE_H = 13
MAX_CHARS = 88


def escape_pdf(text: str) -> str:
    return text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


def markdown_to_lines(path: Path) -> list[str]:
    lines: list[str] = []
    in_fence = False
    for raw in path.read_text(encoding="utf-8").splitlines():
        text = raw.rstrip()
        if text.startswith("```"):
            in_fence = not in_fence
            lines.append(text)
            continue
        if not in_fence:
            text = text.replace("### ", "").replace("## ", "").replace("# ", "")
            text = text.replace("**", "").replace("|", " | ")
        if not text:
            lines.append("")
            continue
        width = 76 if in_fence else MAX_CHARS
        lines.extend(textwrap.wrap(text, width=width, replace_whitespace=False) or [""])
    return lines


def paginate(lines: list[str]) -> list[list[str]]:
    pages: list[list[str]] = []
    current: list[str] = []
    max_lines = int((TOP - 54) / LINE_H)
    for line in lines:
        if len(current) >= max_lines:
            pages.append(current)
            current = []
        current.append(line)
    if current:
        pages.append(current)
    return pages


def build_pdf(lines: list[str]) -> bytes:
    pages = paginate(lines)
    objects: list[bytes] = []
    objects.append(b"<< /Type /Catalog /Pages 2 0 R >>")
    kids = " ".join(f"{4 + i * 2} 0 R" for i in range(len(pages)))
    objects.append(f"<< /Type /Pages /Kids [{kids}] /Count {len(pages)} >>".encode())
    objects.append(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")

    for i, page in enumerate(pages):
        page_obj = 4 + i * 2
        content_obj = page_obj + 1
        objects.append(
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {PAGE_W} {PAGE_H}] "
            f"/Resources << /Font << /F1 3 0 R >> >> /Contents {content_obj} 0 R >>".encode()
        )
        stream_lines = ["BT", "/F1 10 Tf", f"{LEFT} {TOP} Td"]
        first = True
        for line in page:
            if not first:
                stream_lines.append(f"0 -{LINE_H} Td")
            first = False
            stream_lines.append(f"({escape_pdf(line)}) Tj")
        stream_lines.append("ET")
        stream = "\n".join(stream_lines).encode()
        objects.append(b"<< /Length " + str(len(stream)).encode() + b" >>\nstream\n" + stream + b"\nendstream")

    out = bytearray(b"%PDF-1.4\n")
    offsets = [0]
    for idx, obj in enumerate(objects, start=1):
        offsets.append(len(out))
        out.extend(f"{idx} 0 obj\n".encode())
        out.extend(obj)
        out.extend(b"\nendobj\n")
    xref = len(out)
    out.extend(f"xref\n0 {len(objects) + 1}\n".encode())
    out.extend(b"0000000000 65535 f \n")
    for off in offsets[1:]:
        out.extend(f"{off:010d} 00000 n \n".encode())
    out.extend(
        f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
    )
    return bytes(out)


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: md_to_pdf.py input.md output.pdf", file=sys.stderr)
        return 2
    src = Path(sys.argv[1])
    dest = Path(sys.argv[2])
    dest.write_bytes(build_pdf(markdown_to_lines(src)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
