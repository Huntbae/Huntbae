---
name: openverse
description: Openverse(openverse.org)에서 무료로 쓸 수 있는 CC 라이선스 이미지·효과음·음악을 찾아 내려받고 출처 표기를 기록한다. "무료 이미지 찾아줘", "저작권 걱정 없는 배경음악", "CC0 효과음", "오픈버스에서 찾아줘", "free stock image/audio", "영상에 쓸 사진·소리 구해줘" 요청에 사용. 직접 소리를 만들어야 하면 earshot 스킬을 쓴다.
license: MIT
---

# Openverse: 무료 이미지·오디오 찾기

`openverse` 명령(없으면 `python3 ~/.claude/skills/openverse/scripts/openverse.py`)으로 검색하고 받는다.

## 순서

1. **검색** — 검색어는 영어로 바꿔서 넣는다(한국어는 결과가 거의 없다).
   ```bash
   openverse audio "rain on roof" --category sound_effect --length short -n 10
   openverse audio "calm korean traditional" --category music
   openverse images "korean traditional house night" --aspect wide --size large
   ```
   - 오디오 `--category`: sound_effect, music, podcast, audiobook, news, pronunciation
   - 오디오 `--length`: shortest(30초 미만), short(2분 미만), medium(10분 미만), long
   - 이미지 `--category`: photograph, illustration, digitized_artwork / `--aspect`: wide, tall, square / `--size`: small, medium, large
   - `--source freesound` 처럼 출처를 한정할 수 있고, `--page 2` 로 다음 쪽을 본다. 한 번에 최대 20개.
2. **후보를 사용자에게 보여주고 고르게 한다** — 제목·만든 사람·라이선스·길이(또는 크기)·원본 페이지를 그대로 전한다. 듣거나 보지 않고는 품질을 알 수 없으니 원본 페이지 링크를 꼭 같이 준다.
3. **받기** — 고른 항목의 id로 받는다. 파일과 함께 같은 폴더의 `CREDITS.md`에 출처 문구가 추가된다.
   ```bash
   openverse get audio <id> -o <프로젝트 폴더>/assets
   openverse get images <id> -o <프로젝트 폴더>/assets
   ```
4. **출처 표기** — 영상 설명란이나 엔딩에 `CREDITS.md`의 문구를 넣으라고 알려준다.

## 라이선스 규칙

- 기본 검색은 **상업적 이용과 수정이 모두 가능한 것만** 찾는다(CC0, Public Domain, CC BY, CC BY-SA). 수익화 영상에는 이 기본값을 유지한다.
- `--any-license`나 `--license by-nc` 등으로 범위를 넓히는 것은 사용자가 비상업 용도라고 말했을 때만 한다. NC(비상업)·ND(변경 금지) 항목을 받으면 도구가 경고를 출력하니 그대로 전한다.
- CC BY·BY-SA는 출처 표기가 의무다. CC0·Public Domain은 의무가 없지만 `CREDITS.md`에는 남는다.
- Openverse는 라이선스 정보를 모아서 보여줄 뿐 **정확성을 보증하지 않는다.** 중요한 소재(썸네일, 메인 배경음악)는 원본 페이지에서 라이선스를 한 번 더 확인하라고 사용자에게 말한다.
- 사람 얼굴·상표·예술 작품이 찍힌 사진은 저작권과 별개로 초상권·상표권 문제가 있을 수 있다고 알려준다.

## 한도와 오류

- 키 없이도 쓸 수 있지만 요청 한도가 낮다. `HTTP 429`(한도 초과)가 나오면 잠시 기다리거나, 사용자에게 무료 키 등록을 제안한다. 등록에는 사용자의 이메일이 필요하므로 **사용자가 직접 이메일을 말해 주기 전에는 등록 명령을 실행하지 않는다.**
  ```bash
  openverse register "앱 이름" 이메일주소   # 그 뒤 메일의 인증 링크를 눌러야 적용
  openverse key                              # 키 상태 확인
  ```
- "파일을 받지 못했습니다"가 나오면 일부 출처가 직접 다운로드를 막는 경우다. 출력된 원본 페이지 주소를 사용자에게 주고 직접 받게 한다.
- 검색을 반복해서 한도를 낭비하지 않는다. 한 번 검색한 결과에서 고르고, 맞는 게 없을 때만 검색어를 바꾼다.
