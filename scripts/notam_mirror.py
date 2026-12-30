#!/usr/bin/env python3
"""NOTAM 거울 자료 — 이 저장소가 AIM 에서 못 받을 때 같은 수집기를 돌리는 다른 저장소의 자료를 쓴다.

2026-12-30, 이 저장소의 작업은 AIM(aim.koca.go.kr)에 닿지 못해(시간 초과) 15시간 넘게
자료가 멈췄는데, 같은 코드를 돌리는 원래 저장소(thdenfl-source/skydata)는 그사이에도
받았다. GitHub 작업이 어느 서버(IP)에 떨어지느냐에 따라 사이트가 받아 주기도, 끊기도 한다.

  python3 scripts/notam_mirror.py <지금 올라가 있는 notam.json|-> <거울 주소>  > notam.new.json
    → 거울 자료가 온전하고(목록 ok · 1건 넘게) 지금 것보다 새것이면 그것을 내보내고 0,
      아니면 아무것도 내보내지 않고 1 로 끝난다. status.mirror 에 어디서 왔는지 적는다.
"""
import json
import sys
import urllib.request


def usable(d):
    return isinstance(d, dict) and (d.get("count") or 0) > 0 \
        and str((d.get("status") or {}).get("list", "")).startswith("ok")


def pick(cur, mirror, src):
    """지금 자료(cur, 없으면 None)와 거울 자료 중 올릴 것 — 거울이 더 새것일 때만 고른다."""
    if not usable(mirror):
        return None
    if cur and str(mirror.get("generated", "")) <= str(cur.get("generated", "")):
        return None
    out = dict(mirror)
    out["status"] = dict(mirror.get("status") or {}, mirror=src)
    return out


def _load(path_or_url):
    if path_or_url.startswith("http"):
        req = urllib.request.Request(path_or_url, headers={"User-Agent": "skydata-notam-mirror"})
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read().decode("utf-8"))
    with open(path_or_url, encoding="utf-8") as f:
        return json.load(f)


def main(argv):
    cur_src, src = argv[1], argv[2]
    try:
        cur = None if cur_src == "-" else _load(cur_src)
    except Exception:  # noqa: BLE001 — 지금 자료가 없으면 거울 것이 새것이다
        cur = None
    try:
        mirror = _load(src)
    except Exception as e:  # noqa: BLE001
        print(f"거울 자료를 못 받음: {type(e).__name__}", file=sys.stderr)
        return 1
    out = pick(cur, mirror, src)
    if not out:
        print("거울 자료가 지금 것보다 새것이 아님 — 올리지 않는다", file=sys.stderr)
        return 1
    json.dump(out, sys.stdout, ensure_ascii=False, separators=(",", ":"))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
