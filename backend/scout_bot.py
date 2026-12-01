import os
import re
import json
import html
import hashlib
import time
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from urllib.parse import urlparse, parse_qs, unquote
import requests
from dotenv import load_dotenv

load_dotenv()

GITHUB_TOKEN = os.environ.get("GITHUB_TOKEN")
GEMINI_API_KEY = os.environ.get("GEMINI_API_KEY")
GROQ_API_KEY = os.environ.get("GROQ_API_KEY")
NTFY_TOPIC_PREFIX = os.environ.get("NTFY_TOPIC_PREFIX", "").strip()
DISCORD_WEBHOOK_URL = os.environ.get("DISCORD_WEBHOOK_URL", "").strip()
CLOUDFLARE_WEBHOOK_URL = os.environ.get("CLOUDFLARE_WEBHOOK_URL", "").strip()
FIREBASE_CREDS = os.environ.get("FIREBASE_CREDENTIALS_JSON") or os.environ.get("FIREBASE_CREDENTIALS_PATH")

ROOT_DIR = os.path.dirname(os.path.dirname(__file__))
DATA_DIR = os.path.join(os.path.dirname(__file__), "data")
WEB_DATA_DIR = os.path.join(ROOT_DIR, "web", "data")
os.makedirs(DATA_DIR, exist_ok=True)
os.makedirs(WEB_DATA_DIR, exist_ok=True)

CACHE_FILE = os.path.join(DATA_DIR, "seen_urls.json")
LOCAL_FEED_FILE = os.path.join(DATA_DIR, "skills_feed.json")
WEB_FEED_FILE = os.path.join(WEB_DATA_DIR, "skills_feed.json")

CATEGORIES = {
    "web": {
        "label": "ทำเว็บ & แอป",
        "keywords": ["react", "next", "vue", "svelte", "css", "tailwind", "html", "frontend", "ui", "ux", "web", "flutter", "mobile", "ios", "android", "vercel", "supabase", "auth", "a11y", "seo", "browser", "playwright"],
    },
    "game": {
        "label": "ทำเกม",
        "keywords": ["game", "unity", "godot", "unreal", "phaser", "pygame", "rpg", "multiplayer", "sprite", "tilemap", "physics", "gamedev"],
    },
    "3d": {
        "label": "3D & Blender",
        "keywords": ["3d", "threejs", "three.js", "r3f", "react-three", "blender", "shader", "glsl", "webgl", "webgpu", "mesh", "rigging", "uv", "pbr", "model-viewer", "splat", "webxr"],
    },
    "media": {
        "label": "ตัดต่อ / โสตฯ / สื่อ",
        "keywords": ["video", "audio", "ffmpeg", "media", "edit", "slide", "ppt", "pptx", "banner", "poster", "logo", "brand", "image", "photo", "canvas", "figma", "remotion", "hyperframes", "subtitle", "music", "voice", "tts", "design"],
    },
    "concept": {
        "label": "แนวคิด / วางแผน",
        "keywords": ["brainstorm", "grill", "plan", "council", "architecture", "spec", "prd", "review", "debug", "tdd", "test", "research", "doc", "writing", "strategy", "decision"],
    },
    "automation": {
        "label": "AI & Automation",
        "keywords": ["agent", "skill", "mcp", "workflow", "cron", "bot", "automation", "cli", "python", "github", "docker", "deploy", "prompt", "llm", "claude", "codex", "antigravity", "subagent", "swarm"],
    },
}

# Initialize Firebase Firestore if credentials available
db = None
if FIREBASE_CREDS or os.path.exists("serviceAccountKey.json"):
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore

        if FIREBASE_CREDS and FIREBASE_CREDS.strip().startswith("{"):
            cred = credentials.Certificate(json.loads(FIREBASE_CREDS))
            firebase_admin.initialize_app(cred)
            db = firestore.client()
        else:
            cred_path = FIREBASE_CREDS if FIREBASE_CREDS and os.path.exists(FIREBASE_CREDS) else "serviceAccountKey.json"
            if os.path.exists(cred_path):
                cred = credentials.Certificate(cred_path)
                firebase_admin.initialize_app(cred)
                db = firestore.client()
    except Exception as e:
        print(f"[Warning] Firebase init skipped: {e}")


def load_seen_cache():
    if os.path.exists(CACHE_FILE):
        try:
            with open(CACHE_FILE, "r", encoding="utf-8") as f:
                return set(json.load(f))
        except Exception:
            return set()
    return set()


def save_seen_cache(seen_set):
    recent = list(seen_set)[-1000:]
    with open(CACHE_FILE, "w", encoding="utf-8") as f:
        json.dump(recent, f, ensure_ascii=False, indent=2)


def _gh_headers():
    headers = {"User-Agent": "AI-Knowledge-Scout/2.0", "Accept": "application/vnd.github+json"}
    if GITHUB_TOKEN:
        headers["Authorization"] = f"Bearer {GITHUB_TOKEN}"
    return headers


def _clean_text(raw):
    if not raw:
        return ""
    text = html.unescape(str(raw))
    text = re.sub(r"<[^>]+>", " ", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def classify_category(text):
    lower = (text or "").lower()
    specific_cats = ["3d", "game", "media", "web", "concept"]
    best_cat = "automation"
    best_hits = 0
    for cat_id in specific_cats:
        hits = sum(1 for kw in CATEGORIES[cat_id]["keywords"] if kw in lower)
        if hits > best_hits:
            best_hits = hits
            best_cat = cat_id
    return best_cat, CATEGORIES[best_cat]["label"]


def fetch_skillssh_leaderboard():
    """Fetch real skills and exact install counts from skills.sh RSC payload."""
    print("[Scout] Fetching skills.sh leaderboard with real install counts...")
    results = []
    repo_cache = {}
    try:
        r = requests.get("https://skills.sh/", headers={"User-Agent": "AI-Knowledge-Scout/2.0"}, timeout=15)
        if r.status_code != 200:
            print(f"[skills.sh] HTTP {r.status_code}")
            return results

        text = r.text
        marker = '\\"initialSkills\\":['
        idx = text.find(marker)
        if idx == -1:
            print("[skills.sh] Could not locate initialSkills payload.")
            return results

        tail = text[idx + len(marker) - 1:idx + 350000]
        end_marker = '],\\"totalSkills\\":'
        end_pos = tail.find(end_marker)
        if end_pos == -1:
            print("[skills.sh] Could not locate end of initialSkills payload.")
            return results

        raw_json = tail[:end_pos + 1].replace('\\"', '"').replace("\\\\", "\\")
        skills_list = json.loads(raw_json)
        print(f"[skills.sh] Parsed {len(skills_list)} ranked skills.")

        # Take top 55 diverse skills (plus media/3d/game/concept matches)
        selected = []
        seen_ids = set()
        for s in skills_list[:35]:
            key = f"{s.get('source')}/{s.get('skillId')}"
            if key not in seen_ids:
                seen_ids.add(key)
                selected.append(s)

        # Also pick relevant domain skills deeper in the 600 list (3D, game, video, design, planning)
        interesting_kws = ["three", "blender", "game", "video", "ffmpeg", "audio", "slide", "design", "figma", "grill", "brainstorm", "flutter", "react", "canvas", "banner", "motion"]
        for s in skills_list[35:]:
            sid = (s.get("skillId") or "").lower()
            src = (s.get("source") or "").lower()
            if any(k in sid or k in src for k in interesting_kws):
                key = f"{s.get('source')}/{s.get('skillId')}"
                if key not in seen_ids:
                    seen_ids.add(key)
                    selected.append(s)
                    if len(selected) >= 75:
                        break

        # Fetch repo metadata (stars/description) once per unique source
        unique_sources = list({s.get("source") for s in selected if s.get("source")})[:40]
        for src in unique_sources:
            try:
                repo_r = requests.get(f"https://api.github.com/repos/{src}", headers=_gh_headers(), timeout=8)
                if repo_r.status_code == 200:
                    rj = repo_r.json()
                    repo_cache[src] = {
                        "stars": int(rj.get("stargazers_count") or 0),
                        "description": rj.get("description") or "",
                    }
                time.sleep(0.15)
            except Exception:
                pass

        for s in selected:
            source = s.get("source", "")
            skill_id = s.get("skillId", "")
            name = s.get("name") or skill_id
            installs = int(s.get("installs") or 0)
            is_official = bool(s.get("isOfficial", False))
            repo_meta = repo_cache.get(source, {})
            stars = repo_meta.get("stars", 0)
            repo_desc = repo_meta.get("description", "")

            install_cmd = f"npx skills add {source} --skill {skill_id} -g -y"
            github_url = f"https://github.com/{source}"
            skill_page_url = f"https://skills.sh/{source}/{skill_id}"

            results.append({
                "platform": "skills.sh",
                "title": name,
                "raw_content": f"Official: {is_official}. Repo: {source}. {repo_desc}",
                "url": skill_page_url,
                "repo_url": github_url,
                "repo_slug": source,
                "skill_id": skill_id,
                "author": source.split("/")[0] if "/" in source else source,
                "stars": stars,
                "likes": stars,
                "installs": installs,
                "is_installable": True,
                "install_command": install_cmd,
                "is_official": is_official,
            })
    except Exception as e:
        print(f"[skills.sh Error] {e}")
    return results


def fetch_github_skills():
    """Fetch freshly updated AI skills repositories across creator & dev domains."""
    print("[Scout] Searching GitHub for AI skills across categories...")
    results = []
    queries = [
        "topic:agent-skills",
        "topic:claude-skills",
        "threejs-skills OR blender-skills OR gamedev skills in:name,description",
        "video editing OR ffmpeg OR design skill claude in:name,description",
    ]

    for q in queries:
        url = f"https://api.github.com/search/repositories?q={requests.utils.quote(q)}&sort=stars&order=desc&per_page=8"
        try:
            r = requests.get(url, headers=_gh_headers(), timeout=10)
            if r.status_code == 200:
                for item in r.json().get("items", []):
                    full_name = item.get("full_name") or item.get("name")
                    stars = int(item.get("stargazers_count") or 0)
                    desc = _clean_text(item.get("description") or "Agent skills repository")
                    results.append({
                        "platform": "GitHub",
                        "title": full_name,
                        "raw_content": f"{desc} (Language: {item.get('language') or 'Markdown'}, Stars: {stars})",
                        "url": item.get("html_url"),
                        "repo_url": item.get("html_url"),
                        "repo_slug": full_name,
                        "skill_id": "",
                        "author": (item.get("owner") or {}).get("login", "unknown"),
                        "stars": stars,
                        "likes": stars,
                        "installs": 0,
                        "is_installable": True,
                        "install_command": f"npx skills add {full_name} --all -g -y",
                        "is_official": False,
                    })
            else:
                print(f"[GitHub] HTTP {r.status_code} for '{q}'")
            time.sleep(0.8)
        except Exception as e:
            print(f"Error fetching GitHub query '{q}': {e}")
    return results


def fetch_devto_and_hn():
    """Fetch AI tools & tutorials from Dev.to and Hacker News with real likes/points."""
    print("[Scout] Searching Dev.to and Hacker News...")
    results = []

    for tag in ["ai", "webdev", "gamedev"]:
        try:
            r = requests.get(f"https://dev.to/api/articles?tag={tag}&per_page=5", timeout=10)
            if r.status_code == 200:
                for art in r.json():
                    title = _clean_text(art.get("title") or "Untitled")
                    desc = _clean_text(art.get("description") or title)[:350]
                    url = art.get("url")
                    likes = int(art.get("public_reactions_count") or 0)
                    if url:
                        results.append({
                            "platform": "Web / Dev.to",
                            "title": title,
                            "raw_content": desc,
                            "url": url,
                            "repo_url": "",
                            "repo_slug": "",
                            "skill_id": "",
                            "author": (art.get("user") or {}).get("username") or "devto",
                            "stars": likes,
                            "likes": likes,
                            "installs": 0,
                            "is_installable": False,
                            "install_command": "",
                            "is_official": False,
                        })
        except Exception as e:
            print(f"Error fetching Dev.to ({tag}): {e}")

    try:
        hn_url = "https://hn.algolia.com/api/v1/search_by_date?query=claude%20skill%20OR%20agent%20skills&tags=story&hitsPerPage=6"
        r = requests.get(hn_url, timeout=10)
        if r.status_code == 200:
            for hit in r.json().get("hits", []):
                title = _clean_text(hit.get("title") or "Untitled")
                story_url = hit.get("url") or f"https://news.ycombinator.com/item?id={hit.get('objectID')}"
                points = int(hit.get("points") or 0)
                is_gh = "github.com/" in story_url
                repo_slug = ""
                if is_gh:
                    parts = urlparse(story_url).path.strip("/").split("/")
                    if len(parts) >= 2:
                        repo_slug = f"{parts[0]}/{parts[1]}"
                results.append({
                    "platform": "Web / HN",
                    "title": title,
                    "raw_content": _clean_text(hit.get("story_text") or title)[:400],
                    "url": story_url,
                    "repo_url": story_url if is_gh else "",
                    "repo_slug": repo_slug,
                    "skill_id": "",
                    "author": hit.get("author") or "hn",
                    "stars": points,
                    "likes": points,
                    "installs": 0,
                    "is_installable": bool(repo_slug),
                    "install_command": f"npx skills add {repo_slug} --all -g -y" if repo_slug else "",
                    "is_official": False,
                })
    except Exception as e:
        print(f"Error fetching Hacker News: {e}")

    return results


def _decode_ddg_url(href):
    if not href:
        return ""
    href = html.unescape(href)
    if href.startswith("//"):
        href = "https:" + href
    parsed = urlparse(href)
    qs = parse_qs(parsed.query)
    if "uddg" in qs and qs["uddg"]:
        return unquote(qs["uddg"][0])
    return href


def fetch_web_google_mentions():
    """Search public web index for Facebook/IG AI skill shares."""
    print("[Scout] Searching web index for Facebook/IG mentions...")
    results = []
    queries = [
        'site:facebook.com ("แจก skill" OR "claude skill" OR "agent skill")',
        'site:instagram.com ("ai skill" OR "claude skill" OR "agent skill")',
    ]
    headers = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"}
    link_pattern = re.compile(r'<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>(.*?)</a>', re.S)
    snippet_pattern = re.compile(r'class="result__snippet"[^>]*>(.*?)</a>', re.S)

    for q in queries:
        try:
            ddg_url = f"https://html.duckduckgo.com/html/?q={requests.utils.quote(q)}"
            r = requests.post(ddg_url, headers=headers, timeout=10)
            if r.status_code == 200:
                links = link_pattern.findall(r.text)
                snippets = snippet_pattern.findall(r.text)
                plat = "Facebook" if "facebook.com" in q else "Instagram"
                for idx, (raw_href, raw_title) in enumerate(links[:3]):
                    target_url = _decode_ddg_url(raw_href)
                    if not target_url.startswith("http"):
                        continue
                    clean_title = _clean_text(raw_title)
                    clean_snip = _clean_text(snippets[idx]) if idx < len(snippets) else clean_title
                    results.append({
                        "platform": plat,
                        "title": clean_title or f"{plat} AI Share",
                        "raw_content": clean_snip,
                        "url": target_url,
                        "repo_url": "",
                        "repo_slug": "",
                        "skill_id": "",
                        "author": plat,
                        "stars": 0,
                        "likes": 0,
                        "installs": 0,
                        "is_installable": False,
                        "install_command": "",
                        "is_official": False,
                    })
            time.sleep(0.8)
        except Exception as e:
            print(f"Web search warning for '{q}': {e}")
    return results


def _parse_json_object(text):
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = re.sub(r"^```(?:json)?\s*", "", cleaned)
        cleaned = re.sub(r"\s*```$", "", cleaned)
    match = re.search(r"\{.*\}", cleaned, re.S)
    if match:
        return json.loads(match.group(0))
    return json.loads(cleaned)


def _build_eval_prompt(item):
    return f"""คุณเป็นผู้เชี่ยวชาญ AI Agent Skills สำหรับชมรมโสตทัศนศึกษาและนักพัฒนาซอฟต์แวร์
ช่วยวิเคราะห์รายการต่อไปนี้:
- ชื่อ: {item['title']}
- แหล่งที่มา: {item['platform']}
- รายละเอียด: {item['raw_content']}
- ยอดติดตั้ง: {item['installs']}, ดาว: {item['stars']}

ตอบเป็น JSON เท่านั้น:
{{
  "decision": "KEEP" หรือ "SKIP",
  "category": "เลือก 1 ค่าจาก: web, game, 3d, media, concept, automation",
  "score": <คะแนนคุณภาพ 1.0 - 10.0>,
  "summary": "<คำอธิบายสั้นๆ ภาษาไทย 1-2 ประโยค ว่า Skill/เครื่องมือนี้คืออะไร>",
  "how_to_use": "<วิธีใช้งานสั้นๆ เป็นภาษาไทย 1-2 ประโยค เช่น พิมพ์สั่ง AI หรือติดตั้งอย่างไร>",
  "benefits": "<ประโยชน์ที่ได้ ภาษาไทย 1-2 ประโยค>",
  "tags": ["<แท็กสั้นๆ 2-4 คำ>"]
}}"""


def _eval_via_github_models(prompt):
    if not GITHUB_TOKEN:
        return None
    for model_id in ["openai/gpt-4o-mini", "meta/llama-3.3-70b-instruct"]:
        try:
            r = requests.post(
                "https://models.github.ai/inference/chat/completions",
                headers={
                    "Authorization": f"Bearer {GITHUB_TOKEN}",
                    "Content-Type": "application/json",
                },
                json={
                    "model": model_id,
                    "messages": [{"role": "user", "content": prompt}],
                    "temperature": 0.2,
                    "max_tokens": 450,
                },
                timeout=20,
            )
            if r.status_code == 200:
                content = r.json()["choices"][0]["message"]["content"]
                return _parse_json_object(content), f"GitHub Models ({model_id})"
        except Exception:
            continue
    return None


def _eval_via_groq(prompt):
    if not GROQ_API_KEY:
        return None
    try:
        r = requests.post(
            "https://api.groq.com/openai/v1/chat/completions",
            headers={
                "Authorization": f"Bearer {GROQ_API_KEY}",
                "Content-Type": "application/json",
            },
            json={
                "model": "llama-3.3-70b-versatile",
                "messages": [{"role": "user", "content": prompt}],
                "temperature": 0.2,
                "max_tokens": 450,
            },
            timeout=20,
        )
        if r.status_code == 200:
            content = r.json()["choices"][0]["message"]["content"]
            return _parse_json_object(content), "Groq (llama-3.3-70b)"
    except Exception:
        pass
    return None


def _eval_via_gemini_rest(prompt):
    if not GEMINI_API_KEY:
        return None
    for model_id in ["gemini-2.5-flash", "gemini-2.0-flash"]:
        try:
            url = f"https://generativelanguage.googleapis.com/v1beta/models/{model_id}:generateContent?key={GEMINI_API_KEY}"
            r = requests.post(
                url,
                headers={"Content-Type": "application/json"},
                json={
                    "contents": [{"parts": [{"text": prompt}]}],
                    "generationConfig": {"responseMimeType": "application/json"},
                },
                timeout=20,
            )
            if r.status_code == 200:
                text = r.json()["candidates"][0]["content"]["parts"][0]["text"]
                return _parse_json_object(text), f"Gemini ({model_id})"
        except Exception:
            continue
    return None


def _eval_smart_fallback(item):
    """Deterministic Thai metadata + accurate categorization when AI API is unavailable."""
    combined = f"{item['title']} {item['raw_content']} {item.get('repo_slug', '')}"
    cat_id, cat_label = classify_category(combined)

    # Calculate organic score from real installs / stars when available
    installs = item.get("installs", 0)
    stars = item.get("stars", 0)
    base_score = 7.0
    if installs >= 500000:
        base_score = 9.6
    elif installs >= 100000:
        base_score = 9.2
    elif installs >= 20000:
        base_score = 8.7
    elif installs >= 1000 or stars >= 1000:
        base_score = 8.3
    elif stars >= 100:
        base_score = 7.8

    # Check relevance for non-installable posts
    if not item.get("is_installable"):
        kws = ["skill", "agent", "claude", "mcp", "prompt", "workflow", "ai", "3d", "blender", "video", "game", "web"]
        hits = sum(1 for k in kws if k in combined.lower())
        if hits == 0:
            return None

    desc = _clean_text(item.get("raw_content") or item["title"])
    desc = re.sub(r"^Official:\s*(True|False)\.\s*Repo:\s*[^.]+\.\s*", "", desc).strip()
    if not desc:
        desc = f"ชุดสกิล {item['title']} จาก {item.get('repo_slug') or item['platform']}"

    if item.get("is_installable"):
        summary = f"สกิลหมวด{cat_label} ({item['title']}): {desc[:180]}"
        how_to_use = f"กดคัดลอกคำสั่ง `{item['install_command']}` หรือคัดลอก Prompt ด้านล่างไปวางให้ AI (Antigravity / Codex) ติดตั้งลงโฟลเดอร์ Global ได้เลย"
        benefits = f"ช่วยยกระดับงานสาย{cat_label} ให้ AI ทำงานตามมาตรฐานมืออาชีพ ลดเวลาลองผิดลองถูกและลดข้อผิดพลาด"
    else:
        summary = f"บทความ/เครื่องมือหมวด{cat_label}: {desc[:180]}"
        how_to_use = "กดปุ่ม 'เปิดดูต้นทาง' เพื่ออ่านรายละเอียด แนวคิด หรือซอร์สโค้ดตัวอย่างจากผู้เผยแพร่"
        benefits = f"เพิ่มไอเดียและเทคนิคใหม่ๆ ด้าน{cat_label} สำหรับนำไปประยุกต์ใช้ในโปรเจกต์"

    tags = [cat_label.split(" ")[0], item["platform"].split(" ")[0]]
    if item.get("is_official"):
        tags.append("Official")

    return {
        "category": cat_id,
        "category_label": cat_label,
        "score": round(base_score, 1),
        "summary": summary,
        "how_to_use": how_to_use,
        "benefits": benefits,
        "tags": tags,
    }


def evaluate_item(item, use_ai=True):
    """Evaluate item via AI providers (with rate conservation) or smart fallback."""
    if use_ai and (GITHUB_TOKEN or GROQ_API_KEY or GEMINI_API_KEY):
        prompt = _build_eval_prompt(item)
        for provider_fn in [_eval_via_github_models, _eval_via_groq, _eval_via_gemini_rest]:
            try:
                res = provider_fn(prompt)
                if not res:
                    continue
                parsed, provider_name = res
                if not isinstance(parsed, dict):
                    continue
                if str(parsed.get("decision") or "KEEP").upper() == "SKIP":
                    return "SKIP", None
                cat_id = str(parsed.get("category") or "").lower().strip()
                if cat_id not in CATEGORIES:
                    cat_id, cat_label = classify_category(f"{item['title']} {item['raw_content']}")
                else:
                    cat_label = CATEGORIES[cat_id]["label"]
                try:
                    score = max(1.0, min(10.0, float(parsed.get("score") or 7.5)))
                except (TypeError, ValueError):
                    score = 7.5
                print(f"  [AI:{provider_name}] {item['title'][:45]} -> {cat_id} ({score})")
                return "OK", {
                    "category": cat_id,
                    "category_label": cat_label,
                    "score": round(score, 1),
                    "summary": str(parsed.get("summary") or "").strip(),
                    "how_to_use": str(parsed.get("how_to_use") or "").strip(),
                    "benefits": str(parsed.get("benefits") or "").strip(),
                    "tags": [str(t) for t in (parsed.get("tags") or [])][:5],
                }
            except Exception:
                continue

    fallback = _eval_smart_fallback(item)
    if fallback:
        return "OK", fallback
    return "SKIP", None


def build_install_prompt(item):
    if item.get("install_command"):
        return (
            f"ช่วยติดตั้งสกิล '{item['title']}' ลงในโฟลเดอร์ Global ของเครื่องให้หน่อย "
            f"โดยรันคำสั่ง `{item['install_command']}` หรือดึงไฟล์ SKILL.md จาก {item.get('repo_url') or item['url']}"
        )
    return f"ช่วยสรุปวิธีนำเทคนิคจาก {item['url']} ({item['title']}) มาประยุกต์ใช้กับโปรเจกต์ของฉันหน่อย"


def send_notifications(new_records):
    """Send real-time category alerts via ntfy.sh / Discord / Cloudflare Worker."""
    if not new_records:
        return

    top_items = [r for r in new_records if r.get("score", 0) >= 8.0][:5]
    if not top_items:
        return

    if NTFY_TOPIC_PREFIX:
        for rec in top_items:
            cat = rec["category"]
            for topic_suffix in ["all", cat]:
                topic = f"{NTFY_TOPIC_PREFIX}-{topic_suffix}"
                try:
                    body = (
                        f"{rec['summary']}\n\n"
                        f"⭐ ดาว: {rec['stars']} | 👥 ติดตั้ง: {rec['installs']:,}\n"
                        f"🛠 คำสั่ง: {rec.get('install_command') or rec['url']}"
                    )
                    requests.post(
                        f"https://ntfy.sh/{topic}",
                        data=body.encode("utf-8"),
                        headers={
                            "Title": f"AI Scout [{rec['category']}]: {rec['title']}".encode("ascii", "ignore").decode("ascii") or "AI Scout Alert",
                            "Priority": "default",
                            "Tags": "sparkles,robot",
                            "Click": rec["url"],
                        },
                        timeout=8,
                    )
                except Exception as e:
                    print(f"[ntfy error] {e}")

    if DISCORD_WEBHOOK_URL:
        try:
            lines = [
                f"• **[{r['category_label']}] {r['title']}** (⭐ {r['stars']} | 👥 {r['installs']:,})\n  {r['summary']}\n  `{r.get('install_command') or r['url']}`"
                for r in top_items
            ]
            requests.post(
                DISCORD_WEBHOOK_URL,
                json={"content": "🚨 **AI Scout พบสกิลใหม่น่าสนใจ!**\n\n" + "\n\n".join(lines)},
                timeout=8,
            )
        except Exception as e:
            print(f"[Discord error] {e}")

    if CLOUDFLARE_WEBHOOK_URL:
        try:
            requests.post(CLOUDFLARE_WEBHOOK_URL, json={"new_items": top_items}, timeout=10)
        except Exception as e:
            print(f"[Cloudflare webhook error] {e}")


def load_existing_feed():
    for path in [WEB_FEED_FILE, LOCAL_FEED_FILE]:
        if os.path.exists(path):
            try:
                with open(path, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    if isinstance(data, list):
                        return data
            except Exception:
                pass
    return []


def save_feeds(feed_list):
    # Keep sorted newest-first, capped at 250 items
    feed_list = feed_list[:250]
    for path in [LOCAL_FEED_FILE, WEB_FEED_FILE]:
        with open(path, "w", encoding="utf-8") as f:
            json.dump(feed_list, f, ensure_ascii=False, indent=2)
    print(f"[Feed] Saved {len(feed_list)} total items to backend/data and web/data.")


def run_scout_cycle():
    seen = load_seen_cache()
    existing_feed = load_existing_feed()
    existing_by_id = {item["id"]: item for item in existing_feed if item.get("id")}

    # Upgrade legacy V1 items in existing_feed that lack V2 fields
    upgraded_existing = False
    for item in existing_feed:
        if "category" not in item or "install_prompt" not in item:
            cat_id, cat_label = classify_category(f"{item.get('title', '')} {item.get('summary', '')}")
            item.setdefault("category", cat_id)
            item.setdefault("category_label", cat_label)
            item.setdefault("stars", 0)
            item.setdefault("likes", 0)
            item.setdefault("installs", 0)
            is_gh = "github.com/" in (item.get("url") or "")
            repo_slug = ""
            if is_gh:
                parts = urlparse(item["url"]).path.strip("/").split("/")
                if len(parts) >= 2:
                    repo_slug = f"{parts[0]}/{parts[1]}"
            item.setdefault("is_installable", bool(repo_slug))
            item.setdefault("install_command", f"npx skills add {repo_slug} --all -g -y" if repo_slug else "")
            item.setdefault("how_to_use", "กดปุ่มคัดลอกคำสั่งติดตั้งหรือเปิดดูต้นทางเพื่อใช้งาน")
            item.setdefault("benefits", f"ช่วยเสริมความสามารถในหมวด{cat_label}")
            item["install_prompt"] = build_install_prompt(item)
            upgraded_existing = True

    candidates = (
        fetch_skillssh_leaderboard()
        + fetch_github_skills()
        + fetch_devto_and_hn()
        + fetch_web_google_mentions()
    )

    new_records = []
    batch_ids = set()
    ai_budget = 20  # Limit live LLM calls per 2h cycle to conserve free quotas

    for c in candidates:
        url = c.get("url")
        if not url:
            continue
        item_id = hashlib.md5(url.encode("utf-8")).hexdigest()
        if item_id in batch_ids:
            continue
        batch_ids.add(item_id)

        # If item already exists in feed, refresh its real install/star counts cleanly
        if item_id in existing_by_id:
            old = existing_by_id[item_id]
            if c.get("installs", 0) > old.get("installs", 0):
                old["installs"] = c["installs"]
                upgraded_existing = True
            if c.get("stars", 0) > old.get("stars", 0):
                old["stars"] = c["stars"]
                old["likes"] = max(old.get("likes", 0), c["stars"])
                upgraded_existing = True
            continue

        if item_id in seen:
            continue

        seen.add(item_id)
        status, eval_res = evaluate_item(c, use_ai=(ai_budget > 0))
        if ai_budget > 0 and (GITHUB_TOKEN or GROQ_API_KEY or GEMINI_API_KEY):
            ai_budget -= 1

        if status == "OK" and eval_res and eval_res.get("score", 0) >= 6.0:
            record = {
                "id": item_id,
                "title": c["title"],
                "platform": c["platform"],
                "author": c.get("author", "Unknown"),
                "url": c["url"],
                "repo_url": c.get("repo_url", ""),
                "category": eval_res["category"],
                "category_label": eval_res["category_label"],
                "score": eval_res["score"],
                "stars": c.get("stars", 0),
                "likes": c.get("likes", 0),
                "installs": c.get("installs", 0),
                "is_official": c.get("is_official", False),
                "is_installable": c.get("is_installable", False),
                "install_command": c.get("install_command", ""),
                "install_prompt": build_install_prompt(c),
                "summary": eval_res["summary"],
                "how_to_use": eval_res["how_to_use"],
                "benefits": eval_res["benefits"],
                "tags": eval_res["tags"],
                "created_at": datetime.now(timezone.utc).isoformat(),
            }
            new_records.append(record)
            if db:
                try:
                    db.collection("skills_feed").document(item_id).set(record)
                except Exception as e:
                    print(f"[Firebase Error] {e}")

    if new_records or upgraded_existing:
        combined_feed = new_records + existing_feed
        save_feeds(combined_feed)
        if new_records:
            send_notifications(new_records)

    save_seen_cache(seen)
    print(f"[Scout] Cycle done. New added: {len(new_records)}, Total in feed: {len(new_records) + len(existing_feed)}")


if __name__ == "__main__":
    run_scout_cycle()
