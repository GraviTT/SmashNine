# D54 소울 카드 아이콘 후보 13장

공통 행동 8장과 캐릭터 전용 5장이다. 게임에 설치하지 않았다. 아래 미리보기의 각 칸은 48×48픽셀이다. 실제 크기를 보려면 [1배 PNG](cards-1x.png)를 100%로 연다.

![기존 6장과 신규 13장의 실제 크기 비교](cards-1x.png)

[한글 이름이 있는 4배 비교판](cards-board-4x.png) 맨 윗줄은 기존 그림 6장이다. 다음 두 줄은 행동 카드, 마지막 줄은 캐릭터 전용 카드다. 두 미리보기의 배경은 게임 카드 바탕색에 맞춘 `#0c1220`이다. 각 아이콘 파일의 배경은 투명하다.

## 후보 파일

저장 폴더는 [art/bakeoff/ui/cards](../../art/bakeoff/ui/cards/)다. 각 그림 옆의 같은 이름을 가진 JSON에 한글 설명, 설치 대상, 카드 종류와 크기를 적었다. ID와 종류는 [SoulCards.gd](../../smash-nine-prototype/scripts/match/SoulCards.gd#L16), 한글 이름은 게임 번역표의 표기를 따랐다.

| 종류 또는 캐릭터 | 카드 이름 | 후보 PNG | 불투명 픽셀 | 강조색 픽셀 | 바이트 |
|---|---|---|---:|---:|---:|
| 공통 행동 | 공중 대시 | [`card_air_dash-v1.png`](../../art/bakeoff/ui/cards/card_air_dash-v1.png) | 776 | 101 | 1,198 |
| 공통 행동 | 유성 착지 | [`card_meteor_landing-v1.png`](../../art/bakeoff/ui/cards/card_meteor_landing-v1.png) | 796 | 42 | 1,018 |
| 공통 행동 | 되받아치기 | [`card_riposte-v1.png`](../../art/bakeoff/ui/cards/card_riposte-v1.png) | 855 | 82 | 1,388 |
| 공통 행동 | 소울 흡수 | [`card_soul_drain-v1.png`](../../art/bakeoff/ui/cards/card_soul_drain-v1.png) | 664 | 80 | 1,054 |
| 공통 행동 | 마지막 불꽃 | [`card_last_flame-v1.png`](../../art/bakeoff/ui/cards/card_last_flame-v1.png) | 803 | 37 | 1,105 |
| 공통 행동 | 추격자 | [`card_chaser-v1.png`](../../art/bakeoff/ui/cards/card_chaser-v1.png) | 661 | 63 | 1,017 |
| 공통 행동 | 사냥꾼 | [`card_hunter-v1.png`](../../art/bakeoff/ui/cards/card_hunter-v1.png) | 869 | 130 | 1,296 |
| 공통 행동 | 궁극기 가속 | [`card_overcharge-v1.png`](../../art/bakeoff/ui/cards/card_overcharge-v1.png) | 828 | 132 | 1,317 |
| 프레이 | 두 번째 날갯짓 | [`card_second_wingbeat-v1.png`](../../art/bakeoff/ui/cards/card_second_wingbeat-v1.png) | 828 | 36 | 1,316 |
| 루나 | 쌍둥이 별 | [`card_twin_stars-v1.png`](../../art/bakeoff/ui/cards/card_twin_stars-v1.png) | 671 | 98 | 1,253 |
| 노바 | 깊은 중력 | [`card_deep_gravity-v1.png`](../../art/bakeoff/ui/cards/card_deep_gravity-v1.png) | 866 | 31 | 1,330 |
| 리오 | 두 번째 분신 | [`card_second_decoy-v1.png`](../../art/bakeoff/ui/cards/card_second_decoy-v1.png) | 867 | 66 | 1,333 |
| 시온 | 확장 탄창 | [`card_extended_magazine-v1.png`](../../art/bakeoff/ui/cards/card_extended_magazine-v1.png) | 810 | 85 | 1,222 |

## 실제 크기와 4배 검수

- **신속**은 오른쪽 아래로 기울어진 은빛 장화다. **공중 대시**는 금색 밑창이 수평이고 장화 뒤로 푸른 고리가 보인다.
- **활력**은 잎이 감싼 큰 심장이다. **소울 흡수**는 하늘빛 소울이 병목으로 들어가며 유리병 속에 작은 심장이 보인다.
- **유성 착지와 마지막 불꽃**은 색 배치가 가장 가까운 쌍이다. 유성은 왼쪽 아래로 떨어지며 양옆으로 충격파가 퍼진다. 마지막 불꽃은 갈라진 심장 위로 곧게 솟는다.
- **깊은 중력과 확장 탄창**은 불투명한 영역이 가장 많이 겹쳤다. 보라색 중심을 도는 타원과 빨간 원통 두 개가 1배에서도 구분된다.
- 4배에서 아이콘 안에 글자, 잘린 끝, 바탕 잔여물이나 반투명 테두리가 없음을 확인했다. 두 PNG를 다시 열어 19장 모두가 각 칸에 1배 또는 정확한 4배로 표시되는지 픽셀 단위로 대조했다. 실제 전투 중 인지 속도는 측정하지 않았다.

## 제작과 측정

1. 기존 6장을 4배로 보고 프레이·루나·노바·리오·시온의 얼굴과 기술 아이콘을 대조했다. [카드 보고서 1절과 6절](../soul-cards-2026-11-26/README.md), [화면의 종류별 색상](../../smash-nine-prototype/scripts/ui/MatchHud.gd#L110)을 참고했다.
2. 내장 ImageGen으로 투명한 4×2 행동 격자와 3×2 전용 격자를 만들었다. 전용 격자의 마지막 칸은 비웠다. 원본은 Git에서 제외되는 로컬 폴더 `art/raw/ui-cards-13/`의 `action.png`, `fighter.png`에 두었다. [생성 요청 원문](prompts.txt)을 함께 보관했다.
3. Python과 Pillow로 칸을 분리하고 알파 87 미만을 걷어냈다. LANCZOS 축소본과 3배 중간본의 중앙 표본을 섞어 각 그림의 제한된 색상으로 맞췄다. 얇은 외곽선과 작은 빛점, 심장의 균열, 분신의 화살표를 픽셀 단위로 다듬었다.
4. 저장된 RGBA PNG와 JSON을 다시 읽었다. 아래 수치는 [metrics.json](metrics.json)에 카드별로 기록했다.

| 항목 | 기존 6장 | 신규 13장 |
|---|---:|---:|
| 캔버스와 알파 | 48×48, 0 또는 255 | 48×48, 0 또는 255 |
| 그림의 긴 변과 최소 여백 | 42px, 3px | 42px, 3px |
| 불투명 픽셀 수 | 660~879 | 661~869 |
| 투명색 제외 색상 수 | 8~10 | 9~10 |
| 녹색 조건을 만족한 픽셀 | 활력의 잎 28개 | 0개 |

- 신규 무손실 PNG 합계는 **15,847바이트**다. 투명 영역의 RGB 값은 모두 0이다. 녹색 검사는 부호 있는 정수로 모든 픽셀에 `G > R+40`과 `G > B+40`을 함께 적용했다. 신규 그림에는 예외를 두지 않았다.
- 행동 8장에 `#5fd0ff`가 장당 37~132픽셀, 전용 5장에 `#ff7ab8`이 31~98픽셀 들어간다. 가장자리는 남청색으로 정리했다.
- 총 171쌍의 알파 마스크와 색 배치를 비교했다. 동일한 마스크는 없다. 불투명 영역의 교집합을 합집합으로 나눈 최댓값은 0.695다. 색 배치는 1.2픽셀 흐림을 적용한 RGB 벡터의 코사인 유사도로 비교했다. 최댓값은 0.806이다. 두 수치는 눈으로 다시 살펴볼 쌍을 고르는 데 썼다.

## 사용자 승인 후 ① 총괄의 설치 절차

[install_cards.py](install_cards.py)는 경로와 카드 ID, JSON, PNG 규격, 투명 여백 및 기존 파일 충돌을 먼저 확인한다. 같은 파일은 건너뛰고 내용이 다른 파일이 있으면 복사 전에 멈춘다. 설치기 소스는 구문과 대상 ID만 검사했다. 설치기와 Godot은 실행하지 않았다.

저장소 루트에서 사용자 승인 후 총괄이 실행할 명령이다.

```powershell
$env:PYTHONDONTWRITEBYTECODE = '1'
& 'C:/Users/TH/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe' 'reports/codex-ui-cards-13/install_cards.py'
```

설치기는 `art/bakeoff/ui/cards/card_<id>-v1.png`를 `smash-nine-prototype/assets/art/ui/card_<id>.png`로 복사한다. 새 그림을 Godot에서 가져오면 [MatchHud.gd 1403~1406행](../../smash-nine-prototype/scripts/ui/MatchHud.gd#L1403)이 기본 아트 모드에서 첫 글자를 비우고 그림을 표시한다.

**통합할 때 볼 테스트** — [test_language.gd 154행](../../smash-nine-prototype/tests/test_language.gd#L154)은 공중 대시에 그림이 없다고 보고 첫 글자 ‘공’을 요구한다. 기본 아트 모드에서 그림을 가져오면 이 검사가 실패할 것으로 예상된다. 총괄이 그림이 있는 경우의 텍스처와 빈 글자를 검사하고, 그림이 없는 경우의 첫 글자 검사를 별도로 유지하면 된다. 이번 작업에서 제품과 테스트 파일은 수정하지 않았다.
