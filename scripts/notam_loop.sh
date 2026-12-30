#!/usr/bin/env bash
# NOTAM 수집 반복 — .github/workflows/notam.yml 이 돌린다(ATIS 의 scripts/atis_loop.sh 와 같은 꼴).
#
# GitHub 예약은 걸어 둔 간격대로 깨우지 않는다(몇 시간씩 건너뛴다). 그래서 한 번
# 깨면 그 작업 안에서 2시간 간격으로 받아 올린다. 작업 한도(6시간) 안에서 끝내고,
# 그동안 들어온 다음 예약은 대기열에서 기다렸다가 이어받는다(같은 concurrency).
#
#   RUN_SEC      — 이만큼 돌고 끝낸다(기본 335분)
#   EVERY_SEC    — 수집 간격(기본 7200초 = 2시간 — 남의 서버라 자주 두드리지 않는다)
#   RETRY_SEC    — 못 받았을 때 다시 해 볼 간격(기본 900초 = 15분 — 한 번에 요청 1~2번뿐)
#   NOTAM_REMOTE — 올릴 곳(기본: 이 저장소). 시험할 때 바꾼다.
#   NOTAM_MIRROR — AIM 에 닿지 못할 때 쓸 거울 자료(같은 수집기를 돌리는 원래 저장소). 비우면 쓰지 않는다.
#                  거울 자료가 지금 올라가 있는 것보다 새것일 때만 올린다(scripts/notam_mirror.py).
set -u
cd "$(dirname "$0")/.."

run_sec=${RUN_SEC:-$((335 * 60))}
every=${EVERY_SEC:-7200}
retry=${RETRY_SEC:-900}
mirror=${NOTAM_MIRROR-"https://raw.githubusercontent.com/thdenfl-source/skydata/notam-data/notam.json"}
# 지금 올라가 있는 자료 — 이번 작업에서 올린 것이 있으면 그것(last.json)과 견준다(raw 주소는 몇 분 늦게 바뀐다)
current="https://raw.githubusercontent.com/${GITHUB_REPOSITORY:-arty9911/skydata}/notam-data/notam.json"
remote=${NOTAM_REMOTE:-"https://x-access-token:${TOKEN}@github.com/${GITHUB_REPOSITORY}.git"}
end=$(( $(date +%s) + run_sec ))
n=0
ok_n=0

push() {   # notam.new.json 을 notam-data 가지에 올린다(늘 커밋 하나)
  rm -rf out && mkdir out && cp notam.new.json out/notam.json
  ( cd out && git init -q -b notam-data && git add notam.json \
      && git -c user.name="github-actions[bot]" \
             -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
             commit -q -m "NOTAM $(date -u +%Y-%m-%dT%H:%MZ)$1" \
      && git push -q -f "$remote" notam-data ) && cp notam.new.json last.json
}

while :; do
  t0=$(date +%s); n=$((n + 1))
  # 한 건도 못 받았으면(사이트나 네트워크가 막힌 것) 올리지 않는다 —
  # 그대로 올리면 멀쩡한 앞 자료를 '빈 자료' 로 덮어쓴다.
  if timeout 600 python3 scripts/notam_scrape.py > notam.new.json && python3 - <<'PY'
import json, sys
d = json.load(open("notam.new.json"))
print(d.get("generated"), d.get("count"), "/", d.get("total"), d.get("status"), flush=True)
ok = (d.get("count") or 0) > 0 and str(d.get("status", {}).get("list", "")).startswith("ok")
sys.exit(0 if ok else 1)
PY
  then
    wait_sec=$every
    if push ""; then echo "#$n 올림"; ok_n=$((ok_n + 1)); else echo "#$n 올리기 실패 — 다음 차례에 다시"; fi
  else
    wait_sec=$retry   # 사이트가 잠깐 끊긴 것일 수 있다 — 2시간을 기다리지 않고 곧 다시 해 본다
    echo "#$n 수집 실패 — ${retry}초 뒤 다시(앞 자료를 그대로 둔다)"
    if [ -n "$mirror" ] && python3 scripts/notam_mirror.py "$( [ -s last.json ] && echo last.json || echo "$current" )" "$mirror" > notam.new.json; then
      if push " (거울)"; then echo "#$n 거울 자료 올림 — $mirror"; echo "::warning::AIM 에 닿지 못해 거울 자료를 올렸습니다 — $mirror"; ok_n=$((ok_n + 1)); else echo "#$n 거울 자료 올리기 실패"; fi
    fi
  fi

  next=$(( t0 + wait_sec ))
  if [ "$next" -ge "$end" ]; then echo "끝 (${n}회 중 ${ok_n}회 올림)"; break; fi
  now=$(date +%s)
  [ "$next" -gt "$now" ] && sleep $(( next - now ))
done
# 한 번도 못 올렸으면 작업을 실패로 끝낸다 — 그래야 Actions 에 빨간 표시가 뜬다.
# (예전에는 사이트가 막혀도 '성공'으로 끝나 자료가 멈춘 것을 아무도 몰랐다.)
if [ "$ok_n" -eq 0 ]; then echo "::error::NOTAM 을 한 번도 받지(거울 자료도) 못했습니다 — 위 status.error 를 보십시오"; exit 1; fi
