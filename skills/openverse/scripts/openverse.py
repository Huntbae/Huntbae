#!/usr/bin/env python3
"""Openverse (openverse.org) 검색·다운로드·출처 기록 도구.

  openverse audio  "rain on roof" [--category sound_effect] [--length short] [-n 10]
  openverse images "hanok at night" [--aspect wide] [--size large] [-n 10]
  openverse get audio|images ID -o 폴더        # 파일 저장 + 폴더/CREDITS.md 에 출처 추가
  openverse register "앱 이름" 이메일           # (선택) 무료 키 등록: 한도가 늘어난다
  openverse key                                 # 키 상태와 남은 한도

기본 검색은 '상업적 이용 + 수정 가능' 라이선스만 찾는다(license_type=commercial,modification).
표준 라이브러리만 쓰고, 통신은 curl 로 한다(맥 파이썬의 인증서 문제를 피하려고).
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from urllib.parse import urlencode

API = os.environ.get("OPENVERSE_API", "https://api.openverse.org").rstrip("/")
UA = "huntbae-openverse-skill/1.0 (personal video production; +https://github.com/Huntbae)"
CONF_DIR = os.path.join(os.path.expanduser("~"), ".config", "openverse")
CRED_FILE = os.path.join(CONF_DIR, "credentials.json")
TOKEN_FILE = os.path.join(CONF_DIR, "token.json")

AUDIO_CATEGORIES = ["audiobook", "music", "news", "podcast", "pronunciation", "sound_effect"]
IMAGE_CATEGORIES = ["digitized_artwork", "illustration", "photograph"]
LENGTHS = ["shortest", "short", "medium", "long"]
ASPECTS = ["tall", "wide", "square"]
SIZES = ["small", "medium", "large"]
LICENSES = ["by", "by-sa", "by-nd", "by-nc", "by-nc-sa", "by-nc-nd", "cc0", "pdm"]
MAX_ANON_PAGE = 20
MAX_AUTH_PAGE = 50


def die(msg, code=1):
    sys.stderr.write("[openverse] " + msg + "\n")
    sys.exit(code)


def curl(url, method="GET", data=None, headers=None, out=None, timeout=60):
    """curl 을 실행해 (http_status, body_text) 를 돌려준다. out 이 있으면 파일로 저장."""
    cmd = ["curl", "-sS", "-L", "--max-time", str(timeout), "-A", UA, "-X", method]
    for k, v in (headers or {}).items():
        cmd += ["-H", "%s: %s" % (k, v)]
    for k, v in (data or {}).items():
        cmd += ["--data-urlencode", "%s=%s" % (k, v)]
    if out:
        cmd += ["-o", out, "-w", "%{http_code}"]
    else:
        cmd += ["-w", "\n%{http_code}"]
    cmd.append(url)
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except FileNotFoundError:
        die("curl 이 없습니다. (맥에는 기본으로 들어 있습니다)")
    text = p.stdout.decode("utf-8", "replace")
    if p.returncode != 0:
        die("인터넷 연결에 실패했습니다: " + p.stderr.decode("utf-8", "replace").strip())
    if out:
        return int(text.strip() or 0), ""
    body, _, status = text.rpartition("\n")
    return int(status.strip() or 0), body


def load_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def save_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
    try:
        os.chmod(path, 0o600)
    except OSError:
        pass


def get_token():
    """등록한 키가 있으면 액세스 토큰을 돌려준다(없으면 None = 익명 사용)."""
    cred = load_json(CRED_FILE)
    if not cred or not cred.get("client_id") or not cred.get("client_secret"):
        return None
    tok = load_json(TOKEN_FILE)
    if tok and tok.get("access_token") and tok.get("expires_at", 0) > time.time() + 60:
        return tok["access_token"]
    status, body = curl(API + "/v1/auth_tokens/token/", method="POST", data={
        "client_id": cred["client_id"],
        "client_secret": cred["client_secret"],
        "grant_type": "client_credentials",
    })
    try:
        j = json.loads(body)
    except ValueError:
        j = {}
    if status != 200 or not j.get("access_token"):
        sys.stderr.write("[openverse] 키로 토큰을 받지 못했습니다(HTTP %s). 이메일 인증을 했는지 확인하세요. "
                         "이번에는 익명으로 검색합니다.\n" % status)
        return None
    j["expires_at"] = time.time() + int(j.get("expires_in", 3600))
    save_json(TOKEN_FILE, j)
    return j["access_token"]


def api_get(path, params=None):
    token = get_token()
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    url = API + path
    if params:
        url += "?" + urlencode(params)
    status, body = curl(url, headers=headers)
    if status == 429:
        die("요청 한도를 넘었습니다(HTTP 429). 잠시 뒤 다시 시도하거나, 무료 키를 등록하면 한도가 늘어납니다:\n"
            "    openverse register \"내 앱 이름\" 내이메일@example.com", 3)
    try:
        j = json.loads(body)
    except ValueError:
        die("Openverse 응답을 읽지 못했습니다(HTTP %s): %s" % (status, body[:300]))
    if status != 200:
        detail = j.get("detail") if isinstance(j, dict) else None
        die("Openverse 오류(HTTP %s): %s" % (status, detail or json.dumps(j, ensure_ascii=False)[:400]))
    return j, bool(token)


def license_label(r):
    lic = (r.get("license") or "").lower()
    ver = r.get("license_version") or ""
    if lic == "cc0":
        return "CC0"
    if lic == "pdm":
        return "Public Domain"
    return ("CC " + lic.upper() + (" " + ver if ver else "")).strip()


def fmt_duration(ms):
    if not ms:
        return "-"
    s = int(round(ms / 1000.0))
    return "%d:%02d" % (s // 60, s % 60)


def search(kind, a):
    params = {"q": a.query, "page": a.page}
    if a.license:
        params["license"] = a.license
    elif not a.any_license:
        params["license_type"] = "commercial,modification"
    if a.category:
        params["category"] = a.category
    if a.source:
        params["source"] = a.source
    if a.extension:
        params["extension"] = a.extension
    if kind == "audio" and a.length:
        params["length"] = a.length
    if kind == "images":
        if a.aspect:
            params["aspect_ratio"] = a.aspect
        if a.size:
            params["size"] = a.size
    limit = MAX_AUTH_PAGE if get_token() else MAX_ANON_PAGE
    if a.n > limit:
        sys.stderr.write("[openverse] 한 번에 최대 %d개까지라서 %d개만 찾습니다.\n" % (limit, limit))
        a.n = limit
    params["page_size"] = max(1, a.n)
    j, _ = api_get("/v1/%s/" % kind, params)
    if a.json:
        print(json.dumps(j, ensure_ascii=False, indent=2))
        return
    results = j.get("results") or []
    lic_note = a.license or ("모든 라이선스" if a.any_license else "상업적 이용+수정 가능")
    print("검색어: %s | 라이선스: %s | 전체 %s건 중 %d건 (page %s/%s)" % (
        a.query, lic_note, j.get("result_count", "?"), len(results), j.get("page", a.page), j.get("page_count", "?")))
    if not results:
        print("결과가 없습니다. 검색어를 영어로 바꾸거나 조건을 줄여 보세요.")
        return
    for i, r in enumerate(results, 1):
        title = (r.get("title") or "(제목 없음)").strip()
        creator = (r.get("creator") or "작자 미상").strip()
        if kind == "audio":
            extra = "%s | %s | %s" % (fmt_duration(r.get("duration")), r.get("filetype") or "-", r.get("category") or "-")
        else:
            extra = "%sx%s | %s" % (r.get("width") or "?", r.get("height") or "?", r.get("filetype") or "-")
        print("%2d. %s — %s" % (i, title[:70], creator[:40]))
        print("    %s | %s | %s" % (license_label(r), extra, r.get("source") or r.get("provider") or "-"))
        print("    id: %s" % r.get("id"))
        print("    원본 페이지: %s" % (r.get("foreign_landing_url") or "-"))
    print("\n받기: openverse get %s <id> -o <폴더>" % kind)


def slug(text, fallback):
    s = re.sub(r"[^0-9A-Za-z가-힣]+", "-", text or "").strip("-")[:60]
    return s or fallback


def attribution_line(r):
    att = (r.get("attribution") or "").strip()
    if att:
        return att
    return '"%s" by %s is licensed under %s. %s' % (
        r.get("title") or "Untitled", r.get("creator") or "Unknown", license_label(r), r.get("license_url") or "")


def get(a):
    kind = a.kind
    r, _ = api_get("/v1/%s/%s/" % (kind, a.id))
    url = r.get("url")
    if not url:
        die("이 항목에는 파일 주소가 없습니다. 원본 페이지에서 직접 받으세요: %s" % (r.get("foreign_landing_url") or "-"))
    os.makedirs(a.out, exist_ok=True)
    ext = (r.get("filetype") or "").lower().strip(".")
    if not ext:
        m = re.search(r"\.([A-Za-z0-9]{2,5})(?:\?|$)", url)
        ext = m.group(1).lower() if m else ("mp3" if kind == "audio" else "jpg")
    name = "%s-%s.%s" % (slug(r.get("title"), kind), str(r.get("id"))[:8], ext)
    path = os.path.join(a.out, name)
    status, _ = curl(url, out=path, timeout=300)
    size = os.path.getsize(path) if os.path.exists(path) else 0
    if status != 200 or size == 0:
        if os.path.exists(path):
            os.remove(path)
        die("파일을 받지 못했습니다(HTTP %s). 원본 페이지에서 직접 받으세요: %s" % (
            status, r.get("foreign_landing_url") or url))
    with open(path, "rb") as f:
        head = f.read(200).lstrip().lower()
    if head.startswith(b"<!doctype html") or head.startswith(b"<html"):
        os.remove(path)
        die("파일 대신 웹 페이지가 내려왔습니다. 원본 페이지에서 직접 받으세요: %s" % (
            r.get("foreign_landing_url") or url))
    credits = os.path.join(a.out, "CREDITS.md")
    new = not os.path.exists(credits)
    with open(credits, "a", encoding="utf-8") as f:
        if new:
            f.write("# 출처 표기 (Openverse)\n\n"
                    "영상 설명란이나 엔딩에 아래 문구를 넣으세요. CC0·Public Domain 은 표기 의무가 없지만 적어 두면 안전합니다.\n\n")
        f.write("- `%s`\n  - %s\n  - 라이선스: %s %s\n  - 원본: %s\n  - Openverse id: %s\n" % (
            name, attribution_line(r), license_label(r), r.get("license_url") or "",
            r.get("foreign_landing_url") or "-", r.get("id")))
    print("저장: %s (%.1f KB)" % (path, size / 1024.0))
    print("라이선스: %s" % license_label(r))
    print("출처 기록: %s" % credits)
    lic = (r.get("license") or "").lower()
    if "nc" in lic:
        print("주의: 비상업(NC) 라이선스입니다. 수익화 영상에는 쓰지 마세요.")
    if "nd" in lic:
        print("주의: 변경 금지(ND) 라이선스입니다. 자르거나 편집해서 쓰면 안 됩니다.")
    if "sa" in lic:
        print("참고: 동일조건(SA) 라이선스입니다. 이 소재를 넣어 만든 결과물의 라이선스 조건을 확인하세요.")


def register(a):
    status, body = curl(API + "/v1/auth_tokens/register/", method="POST", data={
        "name": a.name, "description": a.description, "email": a.email})
    try:
        j = json.loads(body)
    except ValueError:
        j = {}
    if status not in (200, 201) or not j.get("client_id"):
        die("등록에 실패했습니다(HTTP %s): %s" % (status, json.dumps(j, ensure_ascii=False)[:400] or body[:300]))
    save_json(CRED_FILE, {"name": j.get("name"), "client_id": j["client_id"], "client_secret": j["client_secret"]})
    if os.path.exists(TOKEN_FILE):
        os.remove(TOKEN_FILE)
    print("등록했습니다. 키는 %s 에 저장했습니다(화면에 표시하지 않음)." % CRED_FILE)
    print("이제 %s 로 온 메일의 인증 링크를 눌러야 늘어난 한도가 적용됩니다." % a.email)


def key(_a):
    cred = load_json(CRED_FILE)
    if not cred:
        print("등록한 키가 없습니다(익명 사용 중). 한도가 부족하면: openverse register \"앱 이름\" 이메일")
        return
    token = get_token()
    if not token:
        print("키는 있지만 토큰을 받지 못했습니다. 메일의 인증 링크를 눌렀는지 확인하세요.")
        return
    status, body = curl(API + "/v1/rate_limit/", headers={"Authorization": "Bearer " + token})
    print("키 사용 중: %s" % (cred.get("name") or cred.get("client_id")))
    if status == 200:
        try:
            j = json.loads(body)
            print("오늘 요청 %s회, 최근 1분 %s회, 한도 등급: %s, 인증됨: %s" % (
                j.get("requests_today"), j.get("requests_this_minute"), j.get("rate_limit_model"), j.get("verified")))
        except ValueError:
            pass


def main():
    p = argparse.ArgumentParser(prog="openverse", description="Openverse 무료 이미지·오디오 검색")
    sub = p.add_subparsers(dest="cmd")

    def common(sp, categories):
        sp.add_argument("query", help="검색어(영어가 결과가 훨씬 많다)")
        sp.add_argument("-n", type=int, default=10, help="결과 수(익명 최대 20)")
        sp.add_argument("--page", type=int, default=1)
        sp.add_argument("--category", choices=categories)
        sp.add_argument("--license", help="쉼표로 구분: " + ",".join(LICENSES))
        sp.add_argument("--any-license", action="store_true", help="비상업·변경금지 라이선스도 포함")
        sp.add_argument("--source", help="출처 한정(예: freesound, jamendo, wikimedia, flickr)")
        sp.add_argument("--extension", help="파일 형식(예: mp3, wav, jpg, png)")
        sp.add_argument("--json", action="store_true", help="원본 JSON 출력")

    sa = sub.add_parser("audio", help="효과음·음악 검색")
    common(sa, AUDIO_CATEGORIES)
    sa.add_argument("--length", choices=LENGTHS, help="shortest<30초, short<2분, medium<10분, long")
    si = sub.add_parser("images", help="이미지 검색")
    common(si, IMAGE_CATEGORIES)
    si.add_argument("--aspect", choices=ASPECTS)
    si.add_argument("--size", choices=SIZES)

    sg = sub.add_parser("get", help="파일 받기 + 출처 기록")
    sg.add_argument("kind", choices=["audio", "images"])
    sg.add_argument("id")
    sg.add_argument("-o", "--out", default=".", help="저장 폴더")

    sr = sub.add_parser("register", help="(선택) 무료 키 등록")
    sr.add_argument("name")
    sr.add_argument("email")
    sr.add_argument("--description", default="Personal video production: searching openly licensed images and audio.")
    sub.add_parser("key", help="키 상태")

    a = p.parse_args()
    if a.cmd == "audio":
        search("audio", a)
    elif a.cmd == "images":
        search("images", a)
    elif a.cmd == "get":
        get(a)
    elif a.cmd == "register":
        register(a)
    elif a.cmd == "key":
        key(a)
    else:
        p.print_help()


if __name__ == "__main__":
    try:
        main()
        sys.stdout.flush()
    except BrokenPipeError:
        # `openverse ... | head` 처럼 받는 쪽이 먼저 닫아도 오류로 보이지 않게 한다
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        sys.exit(0)
