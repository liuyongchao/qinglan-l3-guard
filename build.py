"""Build an offline source and installer archive using the Python standard library."""
import gzip
import hashlib
import io
from pathlib import Path
import tarfile

ROOT = Path(__file__).resolve().parent
NAME = "qinglan-l3-guard-1.0.0"


def build(folder):
    folder = Path(folder)
    folder.mkdir(exist_ok=True, parents=True)
    output = folder / (NAME + ".tar.gz")
    entries = (ROOT / "MANIFEST").read_text().splitlines()
    if entries != sorted(set(entries)) or "MANIFEST" not in entries:
        raise ValueError("Invalid manifest")
    with output.open("wb") as raw, gzip.GzipFile(fileobj=raw, filename="", mode="wb", mtime=0) as gz:
        with tarfile.open(fileobj=gz, mode="w|", format=tarfile.USTAR_FORMAT) as tar:
            for entry in entries:
                path = ROOT / entry
                if not path.is_file() or path.resolve() != path or path.relative_to(ROOT).as_posix() != entry:
                    raise ValueError(entry)
                content = path.read_bytes()
                info = tarfile.TarInfo(NAME + "/" + entry)
                info.size = len(content)
                info.mode = 0o755 if entry.endswith(".sh") else 0o644
                tar.addfile(info, io.BytesIO(content))
    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    (folder / "SHA256SUMS").write_text(f"{digest}  {output.name}\n")
    return output


if __name__ == "__main__":
    print(build(ROOT / "dist"))
