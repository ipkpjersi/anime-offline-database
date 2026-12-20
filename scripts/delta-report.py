#!/usr/bin/env python3
"""
Writes a report about the differences between two versions of the dataset into the deltas directory.

The dataset files are not part of the repository, and a delta update replaces the files of the "latest"
release. So without this report nobody could see afterwards what a delta update has changed.

Usage: delta-report.py <published dataset> <new dataset> <deltas directory> <name of the week, e.g. 2026-51>

Both datasets are anime-offline-database-minified.json files. Use - as published dataset to read it from stdin.
The report is a gzip file. Nothing is written if there are no differences, or if the newest report describes
exactly the same ones (delta update run twice).
"""
import collections
import datetime
import gzip
import json
import pathlib
import sys


def load(path):
    if path == "-":
        return json.load(sys.stdin.buffer)["data"]
    with open(path, encoding="utf-8") as file:
        return json.load(file)["data"]


def groups(old, new):
    """Connects old and new entries which have a source in common. Yields (old indices, new indices)."""
    owner = {source: i for i, entry in enumerate(old) for source in entry["sources"]}
    neighbours = collections.defaultdict(set)
    for n, entry in enumerate(new):
        for source in entry["sources"]:
            if source in owner:
                neighbours["new", n].add(("old", owner[source]))
                neighbours["old", owner[source]].add(("new", n))
    seen = set()
    for start in [("old", i) for i in range(len(old))] + [("new", i) for i in range(len(new))]:
        if start in seen:
            continue
        seen.add(start)
        group, queue = [], [start]
        while queue:
            node = queue.pop()
            group.append(node)
            for other in neighbours[node] - seen:
                seen.add(other)
                queue.append(other)
        yield sorted(i for side, i in group if side == "old"), sorted(i for side, i in group if side == "new")


def describe(sign, entry, with_sources=True):
    season = entry["animeSeason"]
    info = f"{entry['type']}, {season['season']} {season.get('year') or '?'}, episodes {entry['episodes']}, {entry['status']}"
    return [f"  {sign} {entry['title']} [{info}]"] + ([f"      {source}" for source in entry["sources"]] if with_sources else [])


def changes(old, new):
    lines = []
    for key in sorted(old.keys() | new.keys()):
        before, after = old.get(key), new.get(key)
        if before == after:
            continue
        if isinstance(before, list) and isinstance(after, list):
            lines.extend(f"      {key}: - {value}" for value in before if value not in after)
            lines.extend(f"      {key}: + {value}" for value in after if value not in before)
        else:
            lines.append(f"      {key}: {json.dumps(before, ensure_ascii=False)} -> {json.dumps(after, ensure_ascii=False)}")
    return lines


def report(old, new):
    sections = {name: [] for name in ("MERGED", "SPLIT", "REGROUPED", "ADDED", "REMOVED", "CHANGED")}
    for before, after in groups(old, new):
        a, b = [old[i] for i in before], [new[i] for i in after]
        if len(a) == 1 and len(b) == 1:
            if a[0] != b[0]:
                sections["CHANGED"].append((b[0]["title"], describe("*", b[0], with_sources=False) + changes(a[0], b[0])))
            continue
        name = "ADDED" if not a else "REMOVED" if not b else "MERGED" if len(b) == 1 else "SPLIT" if len(a) == 1 else "REGROUPED"
        lines = [line for entry in a for line in describe("-", entry)] + [line for entry in b for line in describe("+", entry)]
        sections[name].append(((b or a)[0]["title"], lines))
    if not any(sections.values()):
        return None
    text = [f"entries: {len(old)} -> {len(new)}"]
    text.extend(f"{name.lower()}: {len(items)}" for name, items in sections.items())
    for name, items in sections.items():
        if items:
            text.append(f"\n\n{name}: {len(items)}")
            text.extend("\n" + "\n".join(lines) for _, lines in sorted(items, key=lambda item: item[0].lower()))
    return "\n".join(text) + "\n"


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__.strip())
    old, new, directory, week = load(sys.argv[1]), load(sys.argv[2]), pathlib.Path(sys.argv[3]), sys.argv[4]
    body = report(old, new)
    if body is None:
        print("The dataset has not changed, no delta report written.")
        return
    directory.mkdir(exist_ok=True)
    existing = sorted(directory.glob("*-delta-report.txt.gz"))
    if existing and gzip.decompress(existing[-1].read_bytes()).decode("utf-8").split("\n\n", 1)[1] == body:
        print(f"{existing[-1]} already describes these changes.")
        return
    now = datetime.datetime.now()
    header = f"Delta update of week {week}, created {now:%Y-%m-%d %H:%M:%S}. - is the old and + is the new version of an entry.\n\n"
    target = directory / f"{week}_{now:%Y-%m-%d_%H-%M-%S}-delta-report.txt.gz"
    target.write_bytes(gzip.compress((header + body).encode("utf-8"), mtime=0))
    print(f"Wrote {target}")
    print(body.split("\n\n", 1)[0])


if __name__ == "__main__":
    main()
