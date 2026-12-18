# skydata — SkyCompass 자료 중계

SkyCompass 앱(비공개 저장소 `thdenfl-source/Map`)이 읽는 **공개 자료**를 모아 두는 저장소입니다.
앱은 자료를 `raw.githubusercontent.com/thdenfl-source/skydata/<가지>/<파일>`에서 읽습니다.
그래서 이 저장소는 **공개(public)** 여야 합니다. 공개 저장소는 Actions 도 무료입니다.

| 가지 | 내용 | 수집 | 간격 |
|---|---|---|---|
| `atis-data` | 국내 공항 D-ATIS(`atis.json`) | `.github/workflows/atis.yml` · `scripts/atis_loop.sh` | 10분 |
| `wx-data` | SIGMET · TAF · 낙뢰 · 해상 기상 | `wx.yml` · `scripts/wx_loop.sh` | 10분 |
| `notam-data` | NOTAM(`notam.json`) | `notam.yml` · `scripts/notam_loop.sh` | 2시간 |
| `aip-data` | eAIP 갱신(`aip.json`) | `aip.yml` · `scripts/aip_run.sh` | 하루 두 번 |
| `chart-data` · `chart-status` | AIRAC 차트 PDF · 수집 진행 | `chart.yml` · `scripts/chart_run.sh` | 하루 한 번 |

- 자료 가지는 늘 커밋 하나만 둡니다(매번 새로 만들어 덮어씁니다). `main` 에는 수집기만 둡니다.
- ATIS 를 모을 공항은 `data/airports_kr.json` 입니다. 앱의 공항 목록(`js/04-map.js` `AIRPORTS_KR`)을 바꾸면 함께 고칩니다.
- 낙뢰는 저장소 Settings → Secrets and variables → Actions 에 `KMA_AUTHKEY`(기상청 API 허브 인증키)를 넣어야 모입니다. 없으면 나머지만 올립니다.
- 수집기 단위 검사: `python3 -m unittest scripts/test_*.py` (바깥 사이트를 부르지 않습니다).
