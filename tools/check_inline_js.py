#!/usr/bin/env python3
"""Extrai e valida blocos JavaScript inline de index.html com Node.js."""
from pathlib import Path
import re, subprocess, sys, tempfile
root = Path(__file__).resolve().parents[1]
html = (root / "index.html").read_text()
blocks = re.findall(r"<script\b([^>]*)>(.*?)</script\s*>", html, re.I | re.S)
checked = 0
for attrs, body in blocks:
    if re.search(r"\bsrc\s*=", attrs, re.I):
        continue
    typ = re.search(r"\btype\s*=\s*['\"]?([^\s'\">]+)", attrs, re.I)
    if typ and typ.group(1).lower() not in ("text/javascript", "application/javascript", "module"):
        continue
    if not body.strip():
        continue
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8") as f:
        f.write(body); f.flush()
        result = subprocess.run(["node", "--check", f.name], text=True, capture_output=True)
        if result.returncode:
            print(result.stderr, file=sys.stderr); raise SystemExit(result.returncode)
    checked += 1
print(f"OK: {checked} bloco(s) JavaScript inline verificado(s).")
