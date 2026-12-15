# ② 이미지/스프라이트 담당 → ① 총괄 세션 인계서 (2026-12-15)

**요약:** Jupi(2안 천둥 북잡이) 기본 몸 그림 10/10행과 보류 보강 묶음 3종(Frey `whirl_spin`, Brave Luna `brave_cyclone`, 소울 카드 전용 아이콘 13장)의 제작·4배 검수·픽셀 감사를 모두 마쳤습니다. `smash-nine-prototype/` 및 기존 추적 파일은 일절 수정하지 않았으며, 커밋도 하지 않았습니다.

## 1. 전달 세트 목록 (전부 PASS)

| # | 대상 | 후보 경로 | 설치/연결 방법 | 예상 용량 / 압축(D52) |
|---|---|---|---|---|
| 1 | **Jupi 2안 기본 몸 10행(48f) + 컨셉 3종** | `art/bakeoff/jupi/jupi-*-v1.{png,json}` + `art/bakeoff/newchar-2026-11-26/jupi/2/` | `python reports/jupi-body-complete-2026-12-15/install_jupi_body.py` → `assets/art/jupi/` | ~0.8 MiB (시트 7종 무손실 / `face`·`illustration` WebP q0.9, `size_limit=768`) |
| 2 | **Frey `whirl_spin` (K, 192칸×6f, 14fps)** | `art/bakeoff/frey/frey-whirl_spin-v1.{png,json}` | `frey_moves_sheet.png`에 `whirl_spin` 줄 편입(`spike_followup` 대체 해제) + `design/SKILLS.md` 6번 갱신 | ~0.08 MiB (무손실) |
| 3 | **Brave Luna `brave_cyclone` (L, 192칸×6f, 20fps, loop)** | `art/bakeoff/luna/luna_brave-brave_cyclone-v1.{png,json}` | `luna_brave_moves_sheet.png`에 `brave_cyclone` 줄 편입(`tumble` 대체 해제) + `design/SKILLS.md` 12번 갱신 | ~0.07 MiB (무손실) |
| 4 | **소울 카드 전용 아이콘 13장 (48×48 RGBA)** | `art/bakeoff/ui/cards/card_<id>-v1.{png,json}` | `python reports/codex-ui-cards-13/install_cards.py` → `assets/art/ui/card_<id>.png` | **15.5 KiB** (13장 합계, 무손실) |

## 2. ① 총괄 통합·검증 체크리스트

1. **소울 카드 13장 연결 시 주의**: 19장 모두 전용 아이콘이 생기므로 `smash-nine-prototype/tests/test_language.gd:154`의 기존 "아이콘 없는 카드 첫 글자 폴백" 검사를 함께 업데이트해야 합니다.
2. **D52/D55 `.import` 확인**: Jupi `jupi_face.png`(q0.9), `jupi_illustration.png`(q0.9, `size_limit=768`)와 나머지 시트·아이콘 무손실(`compress/mode=0`) 설정 후 `test_import_modes.gd`·`test_sprite_frames.gd` 통과 확인.
3. **모션 뷰어**: `tools/motion_viewer/dist` 로컬 빌드 완료(`whirl_spin`·`brave_cyclone` 포함 200후보 반영). Jupi는 `characters/jupi/` 연결 뒤 `tools/motion_viewer/build.mjs` `CHARACTERS`에 추가.
4. **웹 예산 여유**: D59 기준 19.2 MiB 여유 중 4세트 합쳐 약 1.0 MiB 이내 사용 예정.

## 3. 검수 근거 자료
- Jupi 10행: `reports/jupi-body-complete-2026-12-15/{README.md, audit.json, jupi-all-10-rows-2x.png, install_jupi_body.py}`
- Jupi 신규 3행 4배판: `reports/codex-art-100a-fix/{defeat-board-4x.png, victory-board-4x.png}`, `reports/codex-art-100b-fix/hurt-board-4x.png`
- Frey·Brave Luna 4배판: `reports/codex-skm-hold-2026-12-15/{README.md, frey-whirl_spin-4x.png, luna_brave-brave_cyclone-4x.png}`
- 소울 카드 13장: `reports/codex-ui-cards-13/{README.md, cards-board-4x.png, cards-1x.png, install_cards.py}`
