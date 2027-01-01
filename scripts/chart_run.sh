#!/usr/bin/env bash
# eAIP 차트 수집 한 번 — .github/workflows/chart.yml 이 돌린다(aip_run.sh 와 같은 꼴).
#
# ① 'chart-data' 가지의 앞 판(charts.json · PDF)을 가져와 풀어 둔다 — 주소가 같은 PDF 는
#    다시 받지 않고 그 파일을 옮긴다(사이트 부담 · 올리는 양을 줄인다).
# ② 새로 만든 것이 쓸 만할 때만(scripts/chart_scrape.py good_enough) 올린다.
# ③ 'chart-data' 가지는 늘 커밋 하나만 둔다. 다만 앞 커밋을 받아 둔 저장소에서 새 커밋을 만들어
#    올리므로, 안 바뀐 PDF 는 다시 올라가지 않는다(git 이 이미 있는 내용으로 안다). main 은 건드리지 않는다.
# ④ 진행 상황을 'chart-status' 가지(status.json 한 장)에 30초마다 올린다 — 앱이 '서버가 모으는 중 44%' ·
#    '이번 수집 실패(사유)' 를 보여 준다. 상태: starting → listing → fetching → done | failed
# ⑤ 사이트에 닿지 못해 이번 수집이 실패하면 15분(900초) 쉬고 한 번 더 해 본다 — 첫 요청이 막혀 실패해도
#    다음 날까지 기다리지 않는다(scripts/aip_scrape.py 의 연결 재시도와 함께). 차트.yml 이 아니라 이 스크립트가
#    스스로 다시 돈다 — 두 번째는 남은 작업 시간을 넘기지 않게 수집 시간을 줄인다.
#
#   CHART_REMOTE — 올릴 곳(기본: 이 저장소). 시험할 때 바꾼다.
#   CHART_FORCE=1 — 같은 판이어도 다시 본다(수동 실행에서)
#   CHART_SCRAPE — 수집기 대신 돌릴 것(시험용) · CHART_TICK — 진행 올리는 간격(초, 기본 30)
#   CHART_RETRY_WAIT — 실패한 뒤 다시 해 보기까지 쉬는 시간(초, 기본 900 = 15분)
#   CHART_JOB_BUDGET — 이 작업에 쓸 수 있는 시간(초, 기본 2940 = 49분 — chart.yml 의 timeout-minutes: 50 아래)
set -u
self=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
cd "$(dirname "$0")/.."

# ⑤ 실패하면 15분 뒤 한 번 더 — CHART_TRIED 로 한 번만 돈다
if [ -z "${CHART_TRIED:-}" ]; then
  t0=$(date +%s)
  if CHART_TRIED=1 bash "$self"; then exit 0; fi
  wait_sec=${CHART_RETRY_WAIT:-900}
  echo "차트 수집이 실패했습니다 — 사이트 연결이 잠깐 막힌 것일 수 있어 ${wait_sec}초 뒤 한 번 더 해 봅니다."
  sleep "$wait_sec"
  left=$(( ${CHART_JOB_BUDGET:-2940} - ($(date +%s) - t0) - 60 ))
  if [ "$left" -lt 300 ]; then echo "남은 작업 시간이 모자라 다시 하지 않는다"; exit 1; fi
  CHART_TRIED=1 CHART_SCRAPE_TIMEOUT=$(( left < 2400 ? left : 2400 )) bash "$self"
  exit $?
fi

remote=${CHART_REMOTE:-"https://x-access-token:${TOKEN}@github.com/${GITHUB_REPOSITORY}.git"}
G=(git --git-dir=chart.git)
BOT=(-c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com")

rm -rf chart.git chart.prev chart.out chart.idx chart.progress.json chart.progress.json.tmp chart.st.json
git init -q --bare chart.git
mkdir -p chart.prev

# status.json 한 장을 'chart-status' 가지에 올린다(커밋 하나 · 덮어쓰기)
push_status() {
  local blob tree c
  blob=$("${G[@]}" hash-object -w "$1") || return 1
  tree=$(printf '100644 blob %s\tstatus.json\n' "$blob" | "${G[@]}" mktree) || return 1
  c=$("${G[@]}" "${BOT[@]}" commit-tree "$tree" -m "차트 수집 상태 · $(date -u +%Y-%m-%dT%H:%MZ)") || return 1
  "${G[@]}" push -q -f "$remote" "$c:refs/heads/chart-status" 2>/dev/null
}
# 끝 상태 — state(done|failed) · 사유. 앱이 쓸 수 있는 차트 판(published)과 개수도 적는다
final_status() {
  python3 - "$1" "${2:-}" <<'PY' > chart.st.json
import datetime as dt, json, os, sys
state, reason = sys.argv[1], sys.argv[2]
d = {"state": state, "updated": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
if reason:
    d["reason"] = reason
for f in ("chart.out/charts.json", "chart.prev/charts.json"):     # 새로 올린 것 → 없으면 앞 판(그대로 쓸 수 있다)
    if state == "failed" and f.startswith("chart.out"):
        continue
    if os.path.isfile(f):
        try:
            c = json.load(open(f, encoding="utf-8"))
            d.update({"published": c.get("published"), "charts": len(c.get("charts", [])), "generated": c.get("generated")})
            break
        except Exception:
            pass
print(json.dumps(d, ensure_ascii=False, separators=(",", ":")))
PY
  push_status chart.st.json || echo "상태 올리기 실패(차트 자료와는 상관없다)"
}

printf '{"state":"starting","updated":"%s"}' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > chart.st.json
push_status chart.st.json || true

prev=()
# 이 저장소에 아직 'chart-data' 가 없으면(처음 한 번) CHART_SEED_REPO(공개 저장소)의 것을 앞 판으로 쓴다 —
# 주소가 같은 PDF 는 다시 받지 않으므로 공식 사이트에서 차트 수백 개를 처음부터 다시 받지 않는다.
if "${G[@]}" fetch -q --depth=1 "$remote" "+chart-data:refs/prev" 2>/dev/null \
   || { [ -n "${CHART_SEED_REPO:-}" ] && echo "앞 판 없음 — ${CHART_SEED_REPO} 의 chart-data 로 시작" \
        && "${G[@]}" fetch -q --depth=1 "https://github.com/${CHART_SEED_REPO}.git" "+chart-data:refs/prev" 2>/dev/null; }; then
  "${G[@]}" archive refs/prev | tar -x -C chart.prev
  [ -s chart.prev/charts.json ] && prev=(--prev chart.prev/charts.json --prev-dir chart.prev)
fi
force=()
[ "${CHART_FORCE:-0}" = "1" ] && force=(--force)

# 진행 상황을 바뀔 때마다(최대 CHART_TICK 초에 한 번) 올린다
(
  last=""
  while sleep "${CHART_TICK:-30}"; do
    [ -s chart.progress.json ] || continue
    h=$(cksum < chart.progress.json)
    [ "$h" = "$last" ] && continue
    last=$h
    cp chart.progress.json chart.tick.json && push_status chart.tick.json
  done
) &
ticker=$!

timeout "${CHART_SCRAPE_TIMEOUT:-2400}" python3 "${CHART_SCRAPE:-scripts/chart_scrape.py}" "${prev[@]}" "${force[@]}" --out chart.out --progress chart.progress.json
rc=$?
kill "$ticker" 2>/dev/null; wait "$ticker" 2>/dev/null
rm -f chart.tick.json

if [ "$rc" -eq 3 ]; then
  echo "바뀐 것 없음 — 앞 자료가 같은 AIRAC 판이다. 올리지 않는다."
  final_status done
  exit 0
fi
if [ "$rc" -ne 0 ]; then
  case "$rc" in
    2) why="받은 차트가 너무 적어 올리지 않았습니다(사이트 응답 이상)" ;;
    124) why="시간 안에 끝나지 않았습니다(사이트가 느림)" ;;
    *) why="사이트에 연결하지 못했습니다" ;;
  esac
  echo "쓸 만하지 않음 또는 수집 실패(코드 $rc) — 앞 자료를 그대로 둔다."
  final_status failed "$why"
  exit 1
fi

msg=$(python3 - <<'PY'
import json
d = json.load(open("chart.out/charts.json"))
s = d["status"]
print("차트 %s · %s개(새로 %s · 그대로 %s · 실패 %s)" % (d["published"], s["charts"], s["fetched"], s["kept"], s["failed"]))
PY
)
export GIT_INDEX_FILE="$PWD/chart.idx"
"${G[@]}" --work-tree=chart.out add -A
tree=$("${G[@]}" write-tree)
commit=$("${G[@]}" "${BOT[@]}" commit-tree "$tree" -m "$msg · $(date -u +%Y-%m-%dT%H:%MZ)")
unset GIT_INDEX_FILE
# 올리기 — 세 번까지 다시 해 본다. 그래도 안 되면(한 번에 크게 올리다 서버가 거절 — 처음 옮길 때 약 1.4GB 에서
# 'Internal Server Error' 가 났다) 임시 가지 chart-upload 에 약 CHART_STAGE_MB 씩 쌓아 올린 뒤 마지막 커밋만 올린다
# (그때는 거의 모든 내용이 이미 서버에 있다). 임시 가지는 다 올린 뒤 지운다. chart-data 는 그대로 커밋 하나다.
stage_push() {
  local list n i parent="" c t
  list=$(mktemp -d)
  python3 - "$list" "${CHART_STAGE_MB:-300}" <<'PY' || return 1
import os, sys
out, lim = sys.argv[1], int(sys.argv[2]) * 2**20
files = []
for dp, _, fs in os.walk("chart.out"):
    for f in fs:
        p = os.path.join(dp, f)
        files.append((os.path.relpath(p, "chart.out"), os.path.getsize(p)))
files.sort(key=lambda x: (x[0] == "charts.json", x[0]))   # 목록(charts.json)은 맨 끝에
groups, cur, size = [], [], 0
for f, n in files:
    if cur and size + n > lim:
        groups.append(cur); cur, size = [], 0
    cur.append(f); size += n
if cur: groups.append(cur)
for i, g in enumerate(groups):
    open(os.path.join(out, "%03d" % i), "wb").write(b"".join(x.encode() + b"\0" for x in g))
print(len(groups), "묶음으로 나눠 올린다")
PY
  export GIT_INDEX_FILE="$PWD/chart.stage.idx"
  rm -f "$GIT_INDEX_FILE"
  for i in "$list"/*; do
    "${G[@]}" --work-tree=chart.out add --pathspec-from-file="$i" --pathspec-file-nul || { unset GIT_INDEX_FILE; return 1; }
    t=$("${G[@]}" write-tree)
    c=$("${G[@]}" "${BOT[@]}" commit-tree "$t" ${parent:+-p "$parent"} -m "chart-upload $(basename "$i")")
    "${G[@]}" push -q -f "$remote" "$c:refs/heads/chart-upload" || { unset GIT_INDEX_FILE; echo "나눠 올리기 실패($(basename "$i"))"; return 1; }
    parent=$c
  done
  unset GIT_INDEX_FILE
  rm -rf "$list" chart.stage.idx
}
push_chart() {
  local t
  for t in 1 2 3; do
    "${G[@]}" push -q -f "$remote" "$commit:refs/heads/chart-data" && return 0
    echo "올리기 실패($t번째)"
    [ "$t" -lt 3 ] && sleep $(( t * ${CHART_RETRY_SEC:-30} ))
  done
  stage_push || return 1
  "${G[@]}" push -q -f "$remote" "$commit:refs/heads/chart-data" || return 1
  "${G[@]}" push -q "$remote" :refs/heads/chart-upload 2>/dev/null || true
}
if push_chart; then
  echo "올림 — $msg"
  final_status done
else
  echo "올리기 실패 — 다음 차례에 다시"
  final_status failed "차트를 올리지 못했습니다(다음 수집 때 다시)"
  exit 1
fi
