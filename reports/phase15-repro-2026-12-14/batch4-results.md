# Phase 1.5 Batch 4 검증 결과

2026-12-14 · PR 09~11 · Godot 4.7 · Windows

요청한 테스트 **18/18**, 추가 테스트 **4/4**가 통과했다. 원본 재현 스크립트 4개가 판정한 18건은 모두 `NOT_REPRODUCED`였다. 최종 실행에서 `SCRIPT ERROR`, `Parse Error`, 예상 밖의 `ERROR:`는 0건이었다.

## 경기와 보상에서 확인한 값

| 경기 시각 | 열린 출구 합계 | 연결 상태 |
| --- | ---: | --- |
| 149초 | 16 | 외곽 8개 지역을 연결 |
| 150·155·185·209초 | 각 8 | 미드가르드와 바나헤임이 각각 알프헤임·무스펠헤임과 양방향 연결 |
| 210초 | 8 | 임시 포털 종료, 외곽에서 중앙으로 4개와 중앙에서 외곽으로 4개 |

- 150~209초의 매초를 검사했다. 출구가 없는 지역은 한 번도 없었다. 8개 방향 모두 발판과 도착점을 확인했다. 미드가르드에서 사람이 Q로 이동하고 알프헤임에서 봇이 반대 방향으로 이동한 뒤 양쪽 모두 안전하게 착지했다.
- 119초에 부순 미드가르드 수정은 120초 경고와 143.99초에도 없었고 144초에 다시 생겼다. 붕괴로 경기가 끝나면 종료 단계가 유지되고 몬스터와 수정 생성이 멈췄다.
- 방벽이 전부 흡수한 공격은 기존 공격자와 남은 시간을 바꾸지 않았다. 그 공격만 받고 2초 뒤 떨어졌을 때 보상은 KO 0, 소울 0이었다.
- 8초 안에 유효한 공격자가 있을 때 낙하로 잃은 체력 20·25·30·40에 대해 소울 4·5·6·8을 지급했다. 마지막 저항으로 체력 14를 잃고 다음 낙하에서 남은 체력 6을 잃은 경우 총 피해 20, 피해 보상 4, KO 보상 12로 합계 16소울이었다.
- 일반 피해 하한은 0.2로 정했다. 루나 광선 한 타는 기본 0.542915, 성장 카드 한 장 기준 0.593814, 같은 성장 단계에서 Power 적용 시 0.665071로 12% 증가했다. Anchor는 밀림을 450.530에서 382.951로 15.00% 줄였다.
- 리오는 기본 공중 점프가 2회여서 Sky Step 한 장 후 선택지에서 빠진다. D61 4.C에 따라 사람과 봇 모두 전투 중 실시간 8초 동안 카드를 고른다.
- 대각선 아래로 조준한 루나 봇의 별은 가로 속도 1,050px/s로 움직였다. 노바의 중력장 안에서 일반 몬스터는 떠올랐고 7단계 보스는 떠오르지 않았다.
- 존재하지 않는 폴더로 저장을 시도해 오류 반환과 한영 경고 표시를 검사했다. 챕터 결과, 엔딩, 캐릭터 선택, 지도에서 경고를 확인했고 저장 성공 후 경고가 사라졌다. 실제 플레이 저장 파일은 건드리지 않았다.
- 마스터 버스의 리미터는 1개이며 작동 기준은 −1.5dB, 상한은 −0.5dB다. 봇 경기 20초 동안 Godot 믹서에서 868,352프레임을 측정했다. 0dBFS 초과와 최종 출력 클리핑은 각각 0프레임이었다. 리미터를 지난 최고치는 −0.50dBFS, 마스터 음량 적용 후 최고치는 −2.44dBFS였다. 헤드리스 Dummy 드라이버, 44,100Hz에서 측정했다.

## 테스트별 결과

Godot을 한 번에 하나씩 실행했다. 오디오 검사는 실제 타이틀 장면을 먼저 기동해 종료까지 확인한 뒤 그 출력으로 시작 음악을 검증했다. 항목 수를 출력하지 않는 스크립트에는 통과 여부만 적었다.

### 요청한 18개

| 테스트 | 통과 | 확인 범위 |
| --- | ---: | --- |
| `test_phase15_systems_polish.gd` | 146/146 | 경기 시계, 모든 임시 출구, 양방향 이동, 보상, 카드, 봇, 보스, 저장 경고, 리미터 |
| `test_phase15_state_integrity.gd` | 111/111 | 지역 이동과 상태 보존 |
| `test_phase15_combat_input.gd` | 189/189 | 전투와 입력 |
| `test_phase15_rng_perf.gd` | 196/196 | 난수와 화면 갱신 |
| `test_match_rules.gd` | 13/13 | 경기 규칙과 연속 카드 선택 |
| `test_soul_cards.gd` | 통과 | 19종, 원점과 멀리 떨어진 위치에서 확인 |
| `test_soul_crystals.gd` | 통과 | 파괴, 실제 25초 대기, 재생성, 지역 비활성화 |
| `test_bot_brain.gd` | 통과 | 봇 판단 |
| `test_luna_kit.gd` | 통과 | 루나 기술 |
| `test_nova_kit.gd` | 통과 | 노바 기술, 두 위치에서 확인 |
| `test_ultimates.gd` | 10/10 | 광선 짧은 타격 19회 |
| `test_audio.gd` | 912/912 | 이벤트 79/79종, 시작 음악과 마스터 버스 포함 |
| `test_story_data.gd` | 1672/1672 | 9단계, 두 언어의 대사 138개, 저장 파일 분리 |
| `test_story_flow.gd` | 291/291 | 영웅 5명 × 1~4단계, 고아 노드 0개 |
| `test_monster_ecology.gd` | 250/250 | 스킨 18종, 행동 유형 10종 |
| `test_language.gd` | 통과 | 번역 키 473개, tr 문구 114개, 한영 전환 |
| `test_font_coverage.gd` | 통과 | 번역표 문자 39,652개, 누락 0개 |
| `test_bugfix_review.gd` | 6/6 | 기존 결함 회귀 |

### 추가로 확인한 4개

| 테스트 | 통과 | 확인 범위 |
| --- | ---: | --- |
| `test_practice_mode.gd` | 872/872 | 연습 모드 진입, 초기화, 카드, 저장 파일 미변경 |
| `test_story_rewards.gd` | 24/24 | 보상, 체크포인트, 재도전 |
| `test_story_late_flow.gd` | 194/194 | 영웅 2명의 5~9단계 진행, 보스와 엔딩 |
| `test_rio_kit.gd` | 통과 | 원점과 (9000, 6000)에서 리오 기술 확인 |

## 원본 재현 결과

저장소 루트에서 다음 명령을 실행했다. 재현 스크립트와 판정 기준은 그대로 유지했다.

```powershell
powershell -ExecutionPolicy Bypass -File smash-nine-prototype/tests/analysis/phase15_repro/run_repros.ps1
```

```text
01  Godot 4.7 | 60 Hz | 4개 순차 실행 | 18건
02  CONFIRMED 0 | CONDITIONAL 0 | NOT_REPRODUCED 18
03  A/B/C/D 6.50 / 3.94 / 4.34 / 7.72초 | 실행 오류 0 | 별도 인증서 메시지 4건
04  P0-1  허수아비 피해  | 소울  | 카드  | KO  | 회복
05  P0-2a  구체에 잡힌 채 이동 후 링아웃 0회
06  P0-2b  이동 후 탄창 0발 | 추격자 1.00배 | 다음 카드 뒤 1.00배
07  P0-2c  리오 I 이동 0.0px | 시간 만료 피해 0.000
08  P0-3a/b  루나 변신 유지 False | 프레이 충격파 대조 2개, 광선 피격 2개
09  P0-3c/d  시온 속도 40.00% | 두 번째 유키 피해 2.61762711864407 | 덮어쓴 경직 2.967초
10  P0-4a/b  W 다음 틱 J up | 대각선 가드 1 | K 예약 0.1초
11  P0-5  링아웃 추가 소울 4 | 방벽 KO 0 | 광선 한 타 0.543 → 0.542915254237286
12  P0-6a/b  좌표 변화 0.000px | 유키와 시작 0/5 | 시온 출전 5/5
13  P1-mid/16  155초·185초 출구 8·8개 | 별 속도 (1050.0, 0.0)
14  P1-17/18  120초 수정 교체 False | 종료 직후 단계 Match over
15  P1-extra  공중 점프 2→3→3 | 밀림 감소 15.00% | 보스 상승 0.00px
```

04행은 일반 경기에서 허수아비가 생성되지 않아 측정 칸이 비었다. 15행의 공중 점프는 재현 코드가 카드를 두 번 직접 적용한 값이다. 두 번째 카드가 제안되지 않는지도 새 회귀 검사로 확인했다.

## 실행 환경과 범위

- 샌드박스에서 Godot이 시작할 때 출력하는 `ERROR: Failed to read the root certificate store.`만 별도 집계했다. 재현 실행의 해당 메시지는 4건이었다.
- 번역을 가져올 때 샌드박스가 편집기 캐시와 설정 저장을 제한했다. 번역 파일은 갱신됐고 한글 경고를 포함해 언어·글꼴 검사가 통과했다.
- `Main._ready()`는 그대로 유지했다. Chrome에서 별도 측정은 하지 않았다. 커밋, 푸시, 배포는 실행하지 않았다.

## 변경 파일 25개

### 기존 파일 22개

- `design/SKILLS.md`
- `smash-nine-prototype/assets/i18n/strings.csv`
- `smash-nine-prototype/characters/common/PlayerBase.gd`
- `smash-nine-prototype/characters/nova/Nova.gd`
- `smash-nine-prototype/scripts/Main.gd`
- `smash-nine-prototype/scripts/RealmMonster.gd`
- `smash-nine-prototype/scripts/SoulCrystalSpawner.gd`
- `smash-nine-prototype/scripts/audio/AudioManager.gd`
- `smash-nine-prototype/scripts/match/MatchDirector.gd`
- `smash-nine-prototype/scripts/match/SoulCards.gd`
- `smash-nine-prototype/scripts/match/SoulGrowth.gd`
- `smash-nine-prototype/scripts/practice/PracticeSession.gd`
- `smash-nine-prototype/scripts/realms/RealmLayout.gd`
- `smash-nine-prototype/scripts/realms/RealmWorld.gd`
- `smash-nine-prototype/scripts/story/StoryProgress.gd`
- `smash-nine-prototype/scripts/story/StorySession.gd`
- `smash-nine-prototype/scripts/ui/StoryScreens.gd`
- `smash-nine-prototype/tests/run_all.ps1`
- `smash-nine-prototype/tests/test_audio.gd`
- `smash-nine-prototype/tests/test_match_rules.gd`
- `smash-nine-prototype/tests/test_phase15_rng_perf.gd`
- `smash-nine-prototype/tests/test_soul_cards.gd`

### 새 파일 3개

- `smash-nine-prototype/tests/test_phase15_systems_polish.gd`
- `smash-nine-prototype/tests/test_phase15_systems_polish.gd.uid`
- `reports/phase15-repro-2026-12-14/batch4-results.md`
