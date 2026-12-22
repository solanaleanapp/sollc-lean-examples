"""Compare Pinocchio metadata iteration with the local Lean prefix model."""
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse
import io
import os
import re
import shutil
import subprocess
import tarfile

HERE = Path(__file__).resolve().parent
BASE = "545b17efcbc2552e4e64127c38ef65b73de7f249"
PACKAGE = Path("programs/token-2022")
SOURCE = Path("programs/token-2022/src/state/extension/token_metadata.rs")
ORIGINAL = "5673647d2cd195753c907e9382c02736d4e9c4dd31bd7b9c7824057f4fc9ea93"
CHANGED = "77904288166d59b29aef49c85ec80ae60a77aed496593cc2852c1c9b34d4caf6"
RESULT = re.compile(r"^cases=(\d+) valid=(\d+) key=(\d+) value=(\d+) prefix=(\d+)$", re.M)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def export(repo, target):
    """Use the commit, ignoring any changes to the caller's working tree."""
    blob = subprocess.check_output([
        "git", "--no-replace-objects", "-c", "core.autocrlf=false", "-c", "core.eol=lf",
        "-C", str(repo), "archive", "--format=tar", BASE
    ])
    with tarfile.open(fileobj=io.BytesIO(blob), mode="r:") as archive:
        for item in archive:
            if item.issym() and item.name == "sdk/README.md" and item.linkname == "../README.md":
                continue
            if item.isdir():
                continue
            destination = (target / item.name).resolve()
            require(item.isfile() and destination.is_relative_to(target.resolve()),
                    f"unexpected archive entry: {item.name}")
            destination.parent.mkdir(parents=True, exist_ok=True)
            with archive.extractfile(item) as data, destination.open("xb") as output:
                shutil.copyfileobj(data, output)
    if not (target / "sdk/README.md").exists():
        shutil.copyfile(target / "README.md", target / "sdk/README.md")
    source = target / SOURCE
    require(sha256(source.read_bytes()).hexdigest() == ORIGINAL, "unexpected baseline source")
    return source


def fuse(source):
    """Apply only the adapter and indentation changes in a temporary tree."""
    text = source.read_bytes().decode()
    begin = "        (0..self.additional_metadata_len)"
    i = text.index(begin)
    j = text.index("\n    }", i)
    call = text[i + len(begin):j]
    body = "\n".join("    " + line for line in call.splitlines()[1:])
    patched = text[:i] + begin + "\n            " + call.splitlines()[0]
    updated = (patched + "\n" + body + "\n            .fuse()" + text[j:]).encode()
    require(sha256(updated).hexdigest() == CHANGED, "unexpected modified source")
    source.write_bytes(updated)


def model():
    csv = subprocess.check_output(
        ["lean", "-DwarningAsError=true", "--run", "Prefix.lean"], cwd=HERE,
    )
    rows = [tuple(map(int, row.split(","))) for row in csv.decode().splitlines()]
    required = [(n, bad) for n in range(17) for bad in range(2 * n + 1)]
    require([(n, bad) for n, bad, _ in rows] == required, "missing or reordered sample")
    require(all(length == bad // 2 for _, bad, length in rows), "unexpected prefix length")
    return csv


def test(tree):
    cmd = ["cargo", "test", "--locked", "--offline", "--all-features", "--manifest-path",
           str(PACKAGE / "Cargo.toml"), "--test", "resume_matrix", "--", "--nocapture"]
    proc = subprocess.run(cmd, cwd=tree, env=dict(os.environ, CARGO_TARGET_DIR=str(tree / "target")),
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8")
    match = RESULT.findall(proc.stdout)
    if len(match) != 1:
        raise RuntimeError(proc.stdout)
    return proc.returncode, tuple(map(int, match[0]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path, help="local Pinocchio Git checkout")
    args = parser.parse_args()
    expected = model()
    with TemporaryDirectory(prefix="metadata-") as tmp:
        tree = Path(tmp)
        source = export(args.repo, tree)
        tests = tree / PACKAGE / "tests"
        tests.mkdir(exist_ok=True)
        (tests / "expected.csv").write_bytes(expected)
        shutil.copyfile(HERE / "resume_matrix.rs", tests / "resume_matrix.rs")
        before = test(tree)
        fuse(source)
        after = test(tree)
    print("             cases  valid  key  value  prefix")
    for label, result in [("Original", before), ("Fused", after)]:
        print(f"{label:<13}" + " ".join(f"{v:>5}" for v in result[1]))
    require(before == (101, (289, 0, 120, 120, 0)), "baseline did not reproduce the expected failure")
    require(after == (0, (289, 0, 0, 0, 0)), "fused version failed")


if __name__ == "__main__":
    main()
