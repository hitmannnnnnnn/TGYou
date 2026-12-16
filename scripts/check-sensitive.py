"""Check tracked files without printing any matched contents."""
import gzip
import re
import subprocess
from pathlib import Path

blocked = re.compile(
    r"(?i)(?:^|/)(?:PowerClient\.txt|classroom_catalog(?:_ui)?\.json|"
    r"\.env(?:\..*)?|id_(?:rsa|ed25519)|.*\.(?:p8|p12|pfx|pem|key|ipa|mobileprovision|har|sqlite3?))$"
)
rules = {
    "phone": rb"(?<!\d)1[3-9]\d{9}(?!\d)",
    "authorization": rb"(?i)\b(?:Basic|Bearer)\s+[A-Za-z0-9+/_.=-]{24,}",
    "credential": rb"""(?i)\b(?:ocr_token|access_token|api_key|password|cookie|refresh_token|token)["']?\s*[:=]\s*["'][^"'\\\r\n]{20,}["']""",
    "student": r"""(?i)(?:student_?id|sno|学号)["']?\s*[:=]\s*["']?\d{8,12}\b""".encode(),
    "private-key": rb"-----BEGIN (?:\w+ )*PRIVATE KEY-----",
}
failed = False
for name in subprocess.check_output(["git", "ls-files", "-z"]).decode().split("\0"):
    if not name:
        continue
    path = Path(name)
    if blocked.search(name) or path.is_symlink():
        print("Blocked file", repr(name))
        failed = True
        continue
    with (gzip.open if name.endswith(".gz") else open)(path, "rb") as stream:
        data = stream.read(32 * 1024 * 1024 + 1)
    if len(data) > 32 * 1024 * 1024:
        print("Review oversized file", repr(name))
        failed = True
    if b"\0" in data:
        continue
    for label, pattern in rules.items():
        if re.search(pattern, data):
            print(label, repr(name))
            failed = True
raise SystemExit(int(failed))
