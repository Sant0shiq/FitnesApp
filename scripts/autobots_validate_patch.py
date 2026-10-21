#!/usr/bin/env python3
"""Проверяет и применяет патч, подготовленный Claude AutoBot.

Запускается в задании publish workflow autobots-claude-worker.yml из доверенной
версии main. Не использует сеть и токены; патч и summary — недоверенные данные.

Использование:
    autobots_validate_patch.py <patch-file> <scope>
scope:
    docs — разрешены только файлы в docs/ (по умолчанию, для smoke-тестов);
    app  — дополнительно код приложения и тесты.

Удаление файлов, бинарные файлы, симлинки, сабмодули и исполняемые файлы запрещены.

Код выхода 0 — патч применён в индекс (git apply --index). Иначе — отказ,
причина печатается в stdout строкой "BLOCKED: ...".
"""
import os
import re
import subprocess
import sys

MAX_PATCH_BYTES = 512 * 1024
MAX_FILES = 40

ALLOWED_PREFIXES = {
    "docs": ("docs/",),
    "app": ("docs/", "App/", "Components/", "Models/", "Services/",
            "ViewModels/", "Views/", "Tests/", "UITests/"),
}

# Запрещено при любом scope, даже если попадает под разрешённый префикс.
DENIED_PATTERNS = [
    r"(^|/)\.",                          # скрытые файлы и каталоги: .github, .claude, .git*, .env
    r"\.(entitlements|plist|xcconfig|mobileprovision|p12|pem|key|cer)$",
    r"(^|/)(secrets?|credentials?)(/|\.|$)",
]


# Шаблоны токенов и ключей: такие строки не должны попасть ни в патч, ни в PR.
SECRET_PATTERNS = [
    rb"gh[pousr]_[A-Za-z0-9]{20,}",        # токены GitHub, включая GITHUB_TOKEN (ghs_)
    rb"github_pat_[A-Za-z0-9_]{20,}",
    rb"sk-ant-[A-Za-z0-9_-]{10,}",          # ключи Anthropic
    rb"AIza[0-9A-Za-z_-]{30,}",             # ключи Google/Gemini
    rb"AKIA[0-9A-Z]{16}",
    rb"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    rb"x-access-token:",
]


def scan_secrets(name, data):
    for pattern in SECRET_PATTERNS:
        if re.search(pattern, data):
            blocked(f"{name} содержит строку, похожую на токен или ключ ({pattern.decode()[:20]}…)")


def blocked(reason):
    print(f"BLOCKED: {reason}")
    sys.exit(1)


def git(*args, input_bytes=None):
    result = subprocess.run(["git", *args], input=input_bytes,
                            capture_output=True, check=False)
    if result.returncode != 0:
        blocked(f"git {' '.join(args[:2])} failed: {result.stderr.decode(errors='replace')[:500]}")
    return result.stdout


def check_path(path, scope):
    if not path or path.startswith("/") or "\\" in path or ".." in path.split("/"):
        blocked(f"недопустимый путь: {path!r}")
    if not path.startswith(ALLOWED_PREFIXES[scope]):
        blocked(f"файл вне разрешённого набора для scope={scope}: {path}")
    for pattern in DENIED_PATTERNS:
        if re.search(pattern, path):
            blocked(f"запрещённый файл: {path}")


def numstat_paths(patch):
    """Пути из `git apply --numstat -z`, включая оба пути при переименовании."""
    out = git("apply", "--numstat", "-z", "-", input_bytes=patch).decode("utf-8", errors="strict")
    fields = out.split("\0")
    paths, i = [], 0
    while i < len(fields) and fields[i]:
        added, deleted, rest = fields[i].split("\t", 2)
        if added == "-" or deleted == "-":
            blocked("бинарные изменения запрещены")
        if rest:
            paths.append(rest)
            i += 1
        else:  # переименование/копирование: дальше идут старый и новый путь
            paths.extend([fields[i + 1], fields[i + 2]])
            i += 3
    return paths


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ALLOWED_PREFIXES:
        blocked("usage: autobots_validate_patch.py <patch-file> <docs|app>")
    patch_file, scope = sys.argv[1], sys.argv[2]

    size = os.path.getsize(patch_file)
    if size == 0:
        blocked("Claude не внёс изменений (пустой патч)")
    if size > MAX_PATCH_BYTES:
        blocked(f"патч слишком большой: {size} байт")
    with open(patch_file, "rb") as f:
        patch = f.read()
    scan_secrets("патч", patch)
    summary_file = os.path.join(os.path.dirname(patch_file), "summary.md")
    if os.path.exists(summary_file):
        with open(summary_file, "rb") as f:
            scan_secrets("summary", f.read())

    paths = numstat_paths(patch)
    if not paths:
        blocked("в патче нет файлов")
    if len(set(paths)) > MAX_FILES:
        blocked(f"слишком много файлов: {len(set(paths))}")
    for path in paths:
        check_path(path, scope)

    summary = git("apply", "--summary", "-", input_bytes=patch).decode(errors="replace")
    for line in summary.splitlines():
        if line.strip().startswith("delete mode"):
            blocked(f"удаление файлов запрещено (делается вручную): {line.strip()}")
        if re.search(r"mode (120000|160000|100755)", line):
            blocked(f"запрещённый режим файла (симлинк/сабмодуль/исполняемый): {line.strip()}")

    git("apply", "--check", "--index", "-", input_bytes=patch)
    git("apply", "--index", "-", input_bytes=patch)

    # Повторная проверка по факту: что реально попало в индекс.
    staged = git("diff", "--cached", "--name-only", "--no-renames", "-z").decode().split("\0")
    staged = [p for p in staged if p]
    if not staged:
        blocked("после применения нет изменений")
    for path in staged:
        check_path(path, scope)
    modes = git("diff", "--cached", "--raw", "--no-renames").decode()
    if re.search(r"\b(120000|160000|100755)\b", modes):
        blocked("запрещённый режим файла после применения")

    print(f"OK: {len(staged)} file(s): " + ", ".join(staged))


if __name__ == "__main__":
    main()
