#!/usr/bin/env python3
"""tools/install-sound-kit.sh 를 만든다: 템플릿에 openverse 스킬 파일을 넣는다."""
import pathlib
root = pathlib.Path(__file__).resolve().parents[2]
tpl = (root / "tools/sound-kit/install.template.sh").read_text(encoding="utf-8")
parts = {
    "@@OPENVERSE_SKILL@@": (root / "skills/openverse/SKILL.md").read_text(encoding="utf-8").rstrip("\n"),
    "@@OPENVERSE_PY@@": (root / "skills/openverse/scripts/openverse.py").read_text(encoding="utf-8").rstrip("\n"),
}
for marker, text in parts.items():
    assert tpl.count(marker) == 1, marker
    assert "SOUNDKIT_EOF_" not in text, "payload contains a heredoc delimiter"
    tpl = tpl.replace(marker, text)
out = root / "tools/install-sound-kit.sh"
out.write_text(tpl, encoding="utf-8")
print("wrote", out, len(tpl), "bytes")
