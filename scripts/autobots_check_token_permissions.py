#!/usr/bin/env python3
"""Сверяет фактические права GITHUB_TOKEN завершённого задания с ожидаемыми.

Источник — данные самого GitHub Actions: раздел «GITHUB_TOKEN Permissions»,
который раннер пишет в начало лога каждого задания, например:

    ##[group]GITHUB_TOKEN Permissions
    Contents: read
    Metadata: read
    ##[endgroup]

Использование (в задании с permissions: actions: read):
    autobots_check_token_permissions.py <job-name> <Scope:level,...>
Пример:
    autobots_check_token_permissions.py generate "Contents:read,Issues:read,Metadata:read"

Набор прав должен совпасть ТОЧНО: лишнее право или отсутствие раздела в логе — ошибка.

API GitHub обновляется с задержкой: следующее задание может стартовать, пока предыдущее
ещё числится незавершённым или его лог не загружен. Поэтому статус и лог запрашиваются
повторно, не дольше WAIT_BUDGET секунд. Проверка прав при этом не ослабляется:
несовпадение прав — ошибка сразу, без повторов.
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

API = os.environ.get("GITHUB_API_URL", "https://api.github.com")
WAIT_DELAYS = (5, 10, 15, 20, 30)   # секунды между попытками, всего не больше WAIT_BUDGET
WAIT_BUDGET = sum(WAIT_DELAYS)
sleep = time.sleep                    # подменяется в тестах


class NotReady(Exception):
    """Задание или его лог ещё не доступны в API — стоит повторить позже."""


def fail(message):
    print(f"::error::{message}")
    sys.exit(1)


def request(url):
    req = urllib.request.Request(url)
    # Не передавать токен при редиректе на хранилище логов.
    req.add_unredirected_header("Authorization", f"Bearer {os.environ['GH_TOKEN']}")
    req.add_unredirected_header("Accept", "application/vnd.github+json")
    with urllib.request.urlopen(req, timeout=30) as resp:
        return resp.read()


def parse_permissions(log_text):
    lines = [re.sub(r"^﻿?\S+Z ", "", line) for line in log_text.splitlines()]
    try:
        start = lines.index("##[group]GITHUB_TOKEN Permissions")
    except ValueError:
        raise NotReady("в логе нет раздела 'GITHUB_TOKEN Permissions'") from None
    perms = {}
    for line in lines[start + 1:]:
        if line.startswith("##[endgroup]"):
            return perms
        scope, _, level = line.partition(":")
        if not level:
            fail(f"неожиданная строка в разделе прав: {line!r}")
        perms[scope.strip().lower()] = level.strip().lower()
    fail("раздел 'GITHUB_TOKEN Permissions' не закрыт")


def read_permissions(job_name):
    repo = os.environ["GITHUB_REPOSITORY"]
    run_id = os.environ["GITHUB_RUN_ID"]
    attempt = os.environ.get("GITHUB_RUN_ATTEMPT", "1")
    jobs = json.loads(request(f"{API}/repos/{repo}/actions/runs/{run_id}/attempts/{attempt}/jobs?per_page=100"))["jobs"]
    matches = [j for j in jobs if j["name"] == job_name]
    if len(matches) != 1:
        fail(f"задание {job_name!r} не найдено однозначно в run {run_id}")
    job = matches[0]
    if job["status"] != "completed":
        raise NotReady(f"задание {job_name!r} ещё не завершено: лог недоступен")
    try:
        log = request(f"{API}/repos/{repo}/actions/jobs/{job['id']}/logs")
    except urllib.error.HTTPError as e:
        if e.code == 404:
            raise NotReady(f"лог задания {job_name!r} ещё не загружен (HTTP 404)") from None
        raise
    return parse_permissions(log.decode("utf-8", "replace"))


def main():
    if len(sys.argv) != 3:
        fail("usage: autobots_check_token_permissions.py <job-name> <Scope:level,...>")
    job_name = sys.argv[1]
    expected = {}
    for item in sys.argv[2].split(","):
        scope, _, level = item.partition(":")
        expected[scope.strip().lower()] = level.strip().lower()

    for delay in WAIT_DELAYS + (None,):
        try:
            actual = read_permissions(job_name)
            break
        except NotReady as e:
            if delay is None:
                fail(f"{e} (ждали {WAIT_BUDGET} с)")
            print(f"{e}; повтор через {delay} с", flush=True)
            sleep(delay)
    print(f"{job_name}: фактические права GITHUB_TOKEN = {actual}")
    if actual != expected:
        fail(f"{job_name}: права не совпадают с ожидаемыми {expected}")
    print(f"OK: права задания {job_name} совпадают с ожидаемыми.")


if __name__ == "__main__":
    main()
