#!/usr/bin/env python3
"""Собирает docs/CODEMAP.md: компактную карту Swift-кода (файл -> типы, строки).

Запуск: python scripts/codemap.py
Карта нужна AI-агентам, чтобы находить нужный файл без чтения всего репозитория.
"""
import re
import subprocess
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DECL = re.compile(
    r"^(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|internal|private|fileprivate|final|indirect)\s+)*"
    r"(struct|class|enum|protocol|actor|extension)\s+([A-Za-z_][\w.]*)"
)


def swift_files():
    out = subprocess.run(
        ["git", "ls-files", "*.swift"], cwd=ROOT, capture_output=True, text=True, check=True
    ).stdout.split("\n")
    return sorted(p for p in out if p)


def describe(path):
    lines = (ROOT / path).read_text(encoding="utf-8").split("\n")
    names = []
    for line in lines:
        m = DECL.match(line)  # только объявления верхнего уровня (без отступа)
        if not m:
            continue
        kind, name = m.groups()
        label = f"+{name}" if kind == "extension" else name
        if label not in names and name != Path(path).stem:
            names.append(label)
    return len(lines), names


def main():
    groups = defaultdict(list)
    total = 0
    for path in swift_files():
        count, names = describe(path)
        total += count
        folder, _, _ = path.rpartition("/")
        groups[folder or "."].append((Path(path).name, count, names))

    out = [
        "# CODEMAP — карта кода (генерируется, не править руками)",
        "",
        "Обновить: `python scripts/codemap.py`. Формат: `Файл (строк)` — другие типы в файле; `+X` — extension X.",
        f"Всего Swift: {total} строк. Сборка: XcodeGen (`project.yml`), новые файлы в этих папках подхватываются сами.",
        "",
    ]
    for folder in sorted(groups):
        out.append(f"## {folder}/")
        for name, count, names in groups[folder]:
            extra = f" — {', '.join(names)}" if names else ""
            out.append(f"- {name} ({count}){extra}")
        out.append("")
    (ROOT / "docs" / "CODEMAP.md").write_text("\n".join(out), encoding="utf-8", newline="\n")
    print(f"docs/CODEMAP.md: {sum(len(v) for v in groups.values())} files, {total} lines")


if __name__ == "__main__":
    main()
