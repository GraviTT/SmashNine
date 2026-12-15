# Jupi(유피 · 2안 천둥 북잡이) 기본 몸 그림 10/10행 완성 및 ① 총괄 인계서 (2026-12-15)

**결론: Jupi 2안(천둥 북잡이) 기본 몸 동작 10행(48프레임) + 컨셉 원본 3종(일러스트·얼굴·대기 앵커) 전체 제작·4배 검수·자동 픽셀 감사(10/10 PASS)를 완료했습니다.**  
게임 로직 코드와 `smash-nine-prototype/` 폴더는 건드리지 않았으며(② 이미지/스프라이트 담당 경계 준수), 사용자 최종 확인 후 ① 총괄 세션이 아래 설치 스크립트로 게임에 연결할 수 있습니다.

![Jupi 10행 2배 전체 요약판](jupi-all-10-rows-2x.png)

## 1. 전체 10행 검수 결과 (`audit.json`)

| 행 | 칸 크기 | 프레임 | fps | 반복 | 최소 여백 | 경계 / 초록 / 반투명 | 파일 크기 | 비고 |
|---|---:|---:|---:|---|---:|---|---:|---|
| `idle` | 128 | 6 | 6.3 | O | 7px | 0 / 0 / 0 | 79.8 KB | F1 = 앵커 픽셀 일치 (ART-100a) |
| `walk` | 128 | 8 | 13.3 | O | 7px | 0 / 0 / 0 | 104.6 KB | 발 이동 ≤19.2px, 보브 ±3px (ART-100b) |
| `jump` | 128 | 3 | 10.0 | X | 4px | 0 / 0 / 0 | 40.7 KB | ART-100b |
| `fall` | 128 | 2 | 8.0 | O | 6px | 0 / 0 / 0 | 28.8 KB | ART-100b |
| `land` | 128 | 2 | 12.0 | X | 7px | 0 / 0 / 0 | 28.0 KB | ART-100b |
| `attack` | 128 | 6 | 35.25 | X | 7px | 0 / 0 / 0 | 70.0 KB | 기본 시트 예비 줄 (ART-100a) |
| `shield` | 128 | 6 | 12.0 | X | 7px | 0 / 0 / 0 | 73.5 KB | ART-100a |
| `hurt` | 128 | 3 | 12.0 | X | 7px | 0 / 0 / 0 | 44.1 KB | **신규 완성**: 부츠 중심 이동 **0px**, 머리 1.00 (ART-100b-fix) |
| `victory` | 192 | 6 | 8.0 | X | 24px | 0 / 0 / 0 | 80.4 KB | **신규 완성**: 부츠 중심 이동 **0px**, 머리 1.00 (ART-100a-fix) |
| `defeat` | 192 | 6 | 10.0 | X | 34px | 0 / 0 / 0 | 62.6 KB | **바닥 보정 복원**: F5(+5)·F6(+4) 몸 바닥선 y=152 오차 **0px** |

- **10행 스트립 합계**: 48프레임, 무손실 PNG 612,513 바이트 (약 0.60 MiB)
- **컨셉 원본 3종** (`art/bakeoff/newchar-2026-11-26/jupi/2/`):
  - `jupi-idle-2.png` (128×128, 앵커)
  - `jupi_face-2.png` (256×256)
  - `jupi_illustration-2.png` (1024×1536)

## 2. ① 총괄 세션 설치 및 압축 규칙 (D52 · D55 · D59)

1. 사용자 확인 후 저장소 루트에서 실행:
   ```powershell
   python reports/jupi-body-complete-2026-12-15/install_jupi_body.py
   ```
2. `smash-nine-prototype/assets/art/jupi/` 생성 파일의 `.import` 설정:
   - **무손실 (`compress/mode=0`)**: `jupi_sheet.png`, `jupi_jump.png`, `jupi_fall.png`, `jupi_hurt.png`, `jupi_land.png`, `jupi_victory.png`, `jupi_defeat.png`
   - **손실 WebP q0.9 (`compress/mode=1`, `compress/lossy_quality=0.9`)**: `jupi_face.png`, `jupi_illustration.png` (`process/size_limit=768` → 512×768)
3. 예상 웹 다운로드 증가량: 약 **0.7~0.9 MiB** (현재 D59 예산 여유 19.2 MiB 중 약 4.5% 사용).
4. 후속 모션 속도 채택(D39) 및 `tools/motion_viewer/build.mjs`의 `CHARACTERS` 등록은 Jupi 캐릭터 코드(`characters/jupi/Jupi.gd`, `JupiData.gd`)가 연결된 뒤 함께 반영한다.

## 3. 개별 4배 검수 자료
- 패배 바닥 보정: `reports/codex-art-100a-fix/defeat-board-4x.png`, `defeat-f56-floor-4x.png`, `floor.json`
- 승리 6프레임: `reports/codex-art-100a-fix/victory-board-4x.png`, `feet.json`, `README.md`
- 피격 3프레임: `reports/codex-art-100b-fix/hurt-board-4x.png`, `feet.json`, `README.md`
