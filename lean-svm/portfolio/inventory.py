"""List loop candidates in Percolator's implementation sources for manual classification."""
from collections import Counter
from pathlib import Path, PurePosixPath
import argparse
import csv
import re
import subprocess

REVISION = "d0b39c8ac7a48785b199b035ffb547e222d28caa"
SOURCE = f"https://github.com/aeyakovenko/percolator-lean/blob/{REVISION}"
HERE = Path(__file__).resolve().parent
SCOPE = {
    "single": "One list and one check, sum or first match",
    "joined": "A dependent lookup or a nested check",
    "layout": "Indirect reads, instruction data or multiple cursors",
    "write": "Writes or stateful calls",
    "model": "Models, generators and arithmetic",
}



def git(repo, *args, stdin=None):
    return subprocess.check_output(["git", "--no-replace-objects", "-C", str(repo), *args], input=stdin)


def erase_comments(text):
    # Replace non-code spans with spaces so line numbers and columns stay unchanged.
    chars = list(text)
    i = depth = 0
    quoted = False
    while i < len(text):
        if not quoted and text.startswith("/-", i):
            depth += 1
            chars[i:i + 2] = "  "
            i += 2
        elif depth and text.startswith("-/", i):
            depth -= 1
            chars[i:i + 2] = "  "
            i += 2
        elif not depth and not quoted and text.startswith("--", i):
            end = text.find("\n", i)
            end = len(text) if end == -1 else end
            chars[i:end] = " " * (end - i)
            i = end
        elif quoted and text[i] == "\\":
            if i + 1 == len(text):
                raise ValueError("unterminated escape")
            chars[i:i + 2] = [" ", "\n" if text[i + 1] == "\n" else " "]
            i += 2
        else:
            if (quoted or depth or text[i] == '"') and text[i] != "\n":
                chars[i] = " "
            if not depth and text[i] == '"':
                quoted = not quoted
            i += 1
    if depth or quoted:
        raise ValueError("unterminated comment or string")
    return "".join(chars)


def sources(repo, rev):
    paths = git(repo, "ls-tree", "-r", "--name-only", rev, "Percolator").decode().splitlines()
    keep = []
    for path in paths:
        p = PurePosixPath(path)
        if not path.endswith(".lean"):
            continue
        if "Impl" in p.parts or (len(p.parts) <= 3 and "Audit" not in path and
                                not set(p.parts) & {"Verify", "AuditCheckerNeg", "Proofs", "Abi"} and
                                p.name != "Check.lean"):
            keep.append(path)
    names = "".join(f"{rev}:{path}\n" for path in keep)
    content = git(repo, "cat-file", "--batch", stdin=names.encode())
    start = 0
    for path in keep:
        end = content.index(b"\n", start)
        _, typ, size = content[start:end].decode().split()
        if typ != "blob":
            raise ValueError(f"not a blob: {path}")
        start = end + 1
        end = start + int(size)
        yield path, content[start:end].decode("utf-8")
        start = end + 1
    if start != len(content):
        raise ValueError("unexpected trailing Git output")


# Top-level declarations in this tree start at column zero. This is a
# candidate finder, not a Lean parser or a proof of termination.
DECL = re.compile(
    r"^(?:@\[.*?\]\s*)?"
    r"(?:(?:noncomputable|private|partial|protected|unsafe|public|opaque|nonrec)\s+)*"
    r"(def|abbrev|theorem|lemma|example|class|structure|inductive|instance|end|"
    r"namespace|section|attribute|open)\s+([\w.'₀-₉]+)", re.M,
)
ITER = re.compile(
    r"\b(?:for\s+\w+\s+in|repeat|while|let\s+rec|termination_by|decreasing_by|"
    r"forEachTrail|foldlM?|any|all|forM|forIn|scanUpdate|allSlotsPred|natRec|"
    r"loop|find\?|findM\?|foldrM?)(?![\w'])", re.I,
)


def candidates(text):
    clean = erase_comments(text)
    matches = list(DECL.finditer(clean))
    for idx, m in enumerate(matches):
        if m[1] not in ("def", "abbrev"):
            continue
        name = m[2].split(".")[-1]
        stop = matches[idx + 1].start() if idx + 1 < len(matches) else len(clean)
        body = clean[m.end():stop]
        word = r"(?<![\w'.])" + re.escape(name) + r"(?![\w'])"
        recursive = bool(re.search(word, body))
        if recursive or ITER.search(body):
            yield {
                "name": name,
                "start": clean.count("\n", 0, m.start()) + 1,
                "end": clean.count("\n", 0, m.end() + len(body.rstrip())) + 1,
                "runtime": bool(re.search(r"(?::|→|->)\s*SolanaM\s", body.split(":= do", 1)[0])),
                "recursive": recursive,
            }


def unique(rows):
    result = {}
    for row in rows:
        name = row["name"]
        if not name or name in result:
            raise ValueError(f"missing or ambiguous declaration: {name!r}")
        result[name] = row
    return result


def audit(files, catalogue):
    found = unique(dict(item, path=path) for path, text in files.items()
                   for item in candidates(text))
    if found.keys() != catalogue.keys():
        missing = sorted(catalogue.keys() - found.keys())
        extra = sorted(found.keys() - catalogue.keys())
        raise ValueError(f"missing {missing}, unclassified {extra}")
    for name, item in found.items():
        row = catalogue[name]
        if row["group"] not in SCOPE or not all(row.values()):
            raise ValueError(f"incomplete row: {name}")
        if item["runtime"] != (row["group"] != "model"):
            raise ValueError(f"check return type: {name}")
    return found


def render(files, catalogue):
    found = audit(files, catalogue)
    counts = Counter(row["group"] for row in catalogue.values())
    total = sum(item["runtime"] and item["recursive"] for item in found.values())
    recursion = sum(item["recursive"] for item in found.values())
    lines = [
        "# Loop inventory for Percolator",
        "",
        f"[Source tree]({SOURCE.replace('/blob/', '/tree/')}) · "
        "[Lean-SVM issue 188](https://github.com/aeyakovenko/lean-svm/issues/188)",
        "",
        f"The scan covers {len(files)} implementation and entry modules. Of {len(found)} "
        f"reviewed candidates, {recursion} contain a direct self-reference and {total} "
        "of these return SolanaM. Each function has one primary category. "
        "Two implementations of the same operation count separately.",
        "",
        "Start with `checkAllLegsFlatLoop` and `findMktInTrailLoop`. Both need bounds and a read-only frame. "
        "The first checks two fields in every record. The second must preserve the position "
        "of the first full entry with the requested key, even if a duplicate marker precedes it.",
        "",
        "A generic sum must preserve overflow policy. A search that drops invalid rows would "
        "change the vault check, which rejects an invalid first match. Writes, paired cursors "
        "and arithmetic need separate handling.",
    ]
    for group, heading in SCOPE.items():
        lines.extend(["", f"## {heading} ({counts[group]})", "",
                      "Declaration | Input | Operation | Behavior to preserve",
                      "---|---|---|---"])
        for name, row in catalogue.items():
            if row["group"] != group:
                continue
            item = found[name]
            url = f"{SOURCE}/{item['path']}#L{item['start']}-L{item['end']}"
            lines.append(f"[{name}]({url}) | {row['input']} | {row['operation']} | {row['detail']}")
    lines.extend([
        "", "## Scope and limits", "",
        "The script reads Git blobs at the pinned revision. It includes Lean modules in Impl "
        "and top-level entry and helper modules under Percolator. It skips audit, ABI, proof "
        "and verification modules. See the path filter in inventory.py for the exact scope.",
        "",
        "The candidate finder strips comments and strings, then looks for unqualified self-references "
        "and common iteration forms in top-level definitions. It can miss mutual recursion, qualified "
        "calls, local syntax, generated code and other combinators. The classifications are manual. "
        "The checks verify coverage of these candidates and the source links. They do not establish "
        "semantic equivalence, compute cost or coverage of every possible loop.",
    ])
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path, help="local Git repository containing the pinned commit")
    parser.add_argument("--write", action="store_true", help="regenerate INVENTORY.md")
    args = parser.parse_args()
    with (HERE / "catalogue.tsv").open(encoding="utf-8", newline="") as src:
        catalogue = unique(csv.DictReader(src, delimiter="\t"))
    report = render(dict(sources(args.repo, REVISION)), catalogue)
    target = HERE / "INVENTORY.md"
    if args.write:
        target.write_bytes(report.encode("utf-8"))
    elif target.read_text(encoding="utf-8") != report:
        raise SystemExit("INVENTORY.md has changed. Review the catalogue before regenerating.")
    print(f"Checked {len(catalogue)} entries at {REVISION}.")


if __name__ == "__main__":
    main()
