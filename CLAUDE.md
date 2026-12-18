# skydata — Claude 작업 지침

이 저장소는 SkyCompass 앱(`thdenfl-source/Map`, 비공개)의 **자료 수집 · 중계 전용 공개 저장소**다. 앱 코드는 두지 않는다.

- **공개(public)로 둔다.** 앱이 `raw.githubusercontent.com/thdenfl-source/skydata/<가지>/<파일>`에서 자료를 읽는다(비공개면 404). 공개라 Actions 가 무료다.
- 수집기(`scripts/`) · 워크플로(`.github/workflows/`)를 고치면 PR 하나로 올린다. 브랜치는 `claude/…`, PR 은 REST(`gh api repos/thdenfl-source/skydata/pulls …`).
- **PR 머지는 묻지 않고 한다** — 조건: 로컬 단위 검사(`python3 -m unittest scripts/test_*.py`) 통과 + PR 의 '테스트' 검사 통과.
- 자료 가지(`atis-data` · `wx-data` · `notam-data` · `aip-data` · `chart-data` · `chart-status`)는 수집 작업만 쓴다(손으로 올리지 않는다). 늘 커밋 하나.
- 반복 수집(`scripts/*_loop.sh`)은 한 작업 안에서 약 5시간 35분 이어 돈다 — 예약은 깨우기만 한다.
- ATIS 공항 목록 `data/airports_kr.json`은 앱의 `js/04-map.js` `AIRPORTS_KR`와 같게 둔다.
- 앱 쪽 연결: Map 의 `js/00-app.js` `DATA_RELAY_REPOS`가 이 저장소를 가리킨다. 가지 이름 · 파일 이름 · JSON 형식을 바꾸면 앱도 함께 고친다(Map 저장소에 PR).
- 비밀값(`KMA_AUTHKEY`)은 저장소 Secrets 에만 둔다. 코드 · 로그에 적지 않는다.
- 화면에 보일 글 · 주석은 한국어로 쓴다.
