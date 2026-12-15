"""사용자 승인 후 ① 총괄이 D54 소울 카드 후보 13장을 원본 그대로 설치한다.

저장소 루트에서 python reports/codex-ui-cards-13/install_cards.py 로 실행한다.
"""

import json
import shutil
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
BAKE = ROOT / "art" / "bakeoff" / "ui" / "cards"
DST = ROOT / "smash-nine-prototype" / "assets" / "art" / "ui"
ACTION = (
    "air_dash", "meteor_landing", "riposte", "soul_drain",
    "last_flame", "chaser", "hunter", "overcharge",
)
CHARACTER = (
    "second_wingbeat", "twin_stars", "deep_gravity", "second_decoy",
    "extended_magazine",
)


def main() -> None:
    copies = []
    # 한 장이라도 누락되거나 다른 그림과 충돌하면 복사 전에 멈춘다.
    for card_id in ACTION + CHARACTER:
        src = BAKE / f"card_{card_id}-v1.png"
        dst = DST / f"card_{card_id}.png"
        info = src.with_suffix(".json")
        if not src.is_file() or not info.is_file():
            raise SystemExit(f"후보 그림 또는 설명 누락 — {src.stem}")
        meta = json.loads(info.read_text(encoding="utf-8"))
        kind = "action" if card_id in ACTION else "character"
        if (meta.get("replaces") != f"assets/art/ui/{dst.name}"
                or meta.get("kind") != kind or meta.get("size") != [48, 48]):
            raise SystemExit(f"후보 설명 불일치 — {info.name}")
        with Image.open(src) as image:
            if (image.format, image.mode, image.size) != ("PNG", "RGBA", (48, 48)):
                raise SystemExit(f"그림 규격 불일치 — {src.name}")
            alpha = image.getchannel("A")
            box = alpha.getbbox()
            if (not box or min(box[:2]) < 3 or max(box[2:]) > 45
                    or any(alpha.histogram()[1:255])):
                raise SystemExit(f"투명 배경 또는 여백 불일치 — {src.name}")
        if dst.is_symlink() or (dst.exists() and dst.read_bytes() != src.read_bytes()):
            raise SystemExit(f"기존 그림과 충돌 — {dst}")
        if not dst.exists():
            copies.append((src, dst))

    DST.mkdir(parents=True, exist_ok=True)
    for src, dst in copies:
        shutil.copyfile(src, dst)
    print(f"소울 카드 13장 확인, {len(copies)}장 복사 완료 — {DST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
