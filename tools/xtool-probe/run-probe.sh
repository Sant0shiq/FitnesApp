#!/usr/bin/env bash
# Безопасная проба xtool внутри WSL2/Linux.
# НЕ входит в Apple ID, НЕ подписывает и НЕ ставит ничего на iPhone:
# только собирает неподписанные .ipa и пишет лог.
#
#   ./run-probe.sh            # шаг A (без SwiftData) и шаг B (с SwiftData)
#
# Требуется заранее: Swift 6.4, xtool 1.24.0+, установленный Darwin SDK
# (xtool sdk install ~/Downloads/Xcode_27.1.xip). См. docs/XTOOL_EVALUATION.md.
set -uo pipefail
cd "$(dirname "$0")"

log="probe-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee "$log") 2>&1

echo "== Окружение"
uname -a
swift --version
xtool --version 2>/dev/null || xtool --help | head -3
swift sdk list
xtool sdk status || true

echo
echo "== Шаг A: SwiftUI + Observation + #Predicate + Charts (без SwiftData)"
rm -rf .build xtool
if PROBE_SWIFTDATA=0 xtool dev build --ipa; then
  echo "RESULT A: PASS"
  mkdir -p out && mv -f xtool/*.ipa out/FormaProbe-A-unsigned.ipa 2>/dev/null || true
else
  echo "RESULT A: FAIL"
fi

echo
echo "== Шаг B: то же + SwiftData (@Model, @Attribute, @Relationship, @Query)"
rm -rf .build xtool
if PROBE_SWIFTDATA=1 xtool dev build --ipa; then
  echo "RESULT B: PASS — макросы SwiftData собрались, отчёт нужно пересмотреть"
  mkdir -p out && mv -f xtool/*.ipa out/FormaProbe-B-unsigned.ipa 2>/dev/null || true
else
  echo "RESULT B: FAIL — ожидаемо для xtool 1.24.0 / OpenAppleMacros 1.4.1 (SwiftData не поддержан)"
fi

echo
echo "Лог: $(pwd)/$log"
