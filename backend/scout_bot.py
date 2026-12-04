import os
import re
import json
import html
import hashlib
import math
import time
from datetime import datetime, timedelta, timezone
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

DATA_DIR = os.path.join(os.path.dirname(__file__), "data")
os.makedirs(DATA_DIR, exist_ok=True)
CACHE_FILE = os.path.join(DATA_DIR, "seen_urls.json")
LOCAL_FEED_FILE = os.path.join(DATA_DIR, "skills_feed.json")
STATUS_FILE = os.path.join(DATA_DIR, "scout_status.json")
DEFAULT_WORKER_CHAT_URL = "https://ai-scout-club.o-gan-nic9593.workers.dev/chat"

CATEGORIES = {
    "web": {
        "label": "ทำเว็บ",
        "keywords": ["react", "next", "vue", "svelte", "css", "tailwind", "html", "frontend", "ui", "ux", "web", "flutter", "mobile", "ios", "android", "vercel", "supabase", "auth", "a11y", "seo", "browser", "playwright", "dom", "api", "backend"],
    },
    "game": {
        "label": "ทำเกม",
        "keywords": ["game", "unity", "godot", "unreal", "phaser", "pygame", "rpg", "multiplayer", "sprite", "tilemap", "gamedev", "arcade", "platformer"],
    },
    "3d": {
        "label": "3D & Blender",
        "keywords": ["3d", "threejs", "three.js", "r3f", "react-three", "blender", "shader", "glsl", "webgl", "webgpu", "mesh", "rigging", "uv", "pbr", "model-viewer", "splat", "webxr"],
    },
    "media": {
        "label": "ตัดต่อ/สื่อ",
        "keywords": ["video", "audio", "ffmpeg", "media", "edit", "slide", "ppt", "pptx", "banner", "poster", "logo", "brand", "image", "photo", "canvas", "figma", "remotion", "hyperframes", "subtitle", "music", "voice", "tts", "design", "avatar", "animation", "motion"],
    },
    "concept": {
        "label": "แนวคิด/วางแผน",
        "keywords": ["brainstorm", "grill", "plan", "council", "architecture", "spec", "prd", "review", "debug", "tdd", "test", "research", "doc", "writing", "strategy", "decision", "interview", "modeling", "handoff", "triage"],
    },
    "automation": {
        "label": "AI & Automation",
        "keywords": ["agent", "mcp", "workflow", "cron", "bot", "automation", "cli", "python", "docker", "deploy", "prompt", "llm", "claude", "codex", "antigravity", "subagent", "swarm"],
    },
    "other": {
        "label": "อื่นๆ",
        "keywords": [],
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
                data = json.load(f)
                if isinstance(data, list):
                    return list(dict.fromkeys(str(x) for x in data if x))
        except Exception:
            return []
    return []


def save_seen_cache(seen_list):
    deduped = list(dict.fromkeys(str(x) for x in seen_list if x))[-1500:]
    with open(CACHE_FILE, "w", encoding="utf-8") as f:
        json.dump(deduped, f, ensure_ascii=False, indent=2)


def _gh_headers():
    headers = {"User-Agent": "AI-Scout-Club/2.0", "Accept": "application/vnd.github+json"}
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
    best_cat = None
    best_hits = 0
    for cat_id in specific_cats:
        hits = sum(1 for kw in CATEGORIES[cat_id]["keywords"] if kw in lower)
        if hits > best_hits:
            best_hits = hits
            best_cat = cat_id

    if best_cat:
        return best_cat, CATEGORIES[best_cat]["label"]

    auto_hits = sum(1 for kw in CATEGORIES["automation"]["keywords"] if kw in lower)
    if auto_hits >= 1:
        return "automation", CATEGORIES["automation"]["label"]
    return "other", CATEGORIES["other"]["label"]


def fetch_upstream_skill_md(repo_slug, skill_id=""):
    """Fetch actual SKILL.md description/instructions from upstream GitHub repository."""
    if not repo_slug or "/" not in repo_slug:
        return ""
    candidates = []
    if skill_id:
        candidates.extend([
            f"skills/{skill_id}/SKILL.md",
            f"skills/productivity/{skill_id}/SKILL.md",
            f".agents/skills/{skill_id}/SKILL.md",
            f"{skill_id}/SKILL.md",
        ])
    candidates.append("SKILL.md")

    for path in candidates:
        for branch in ["main", "master"]:
            url = f"https://raw.githubusercontent.com/{repo_slug}/{branch}/{path}"
            try:
                r = requests.get(url, timeout=8)
                if r.status_code == 200 and len(r.text) > 30:
                    return r.text[:3200]
            except Exception:
                pass
    return ""


def fetch_upstream_context(item):
    """Fetch richer upstream markdown or page excerpt for accurate Thai analysis."""
    if item.get("repo_slug"):
        md = fetch_upstream_skill_md(item["repo_slug"], item.get("skill_id", ""))
        if md:
            return md
        for branch in ["main", "master"]:
            try:
                r = requests.get(f"https://raw.githubusercontent.com/{item['repo_slug']}/{branch}/README.md", timeout=6)
                if r.status_code == 200 and len(r.text) > 40:
                    return r.text[:2400]
            except Exception:
                pass
    url = item.get("url") or ""
    if "dev.to/" in url:
        try:
            r = requests.get(url, headers={"User-Agent": "AI-Scout-Club/2.2"}, timeout=6)
            if r.status_code == 200:
                paras = re.findall(r"<p[^>]*>(.*?)</p>", r.text, re.S)
                text = " ".join(_clean_text(p) for p in paras[:6])
                if text:
                    return text[:1800]
        except Exception:
            pass
    return ""


def extract_skill_md_description(md_text):
    if not md_text:
        return ""
    m = re.search(r"description:\s*['\"]?([^\n'\"]+)['\"]?", md_text)
    if m:
        return _clean_text(m.group(1))
    lines = [ln.strip() for ln in md_text.splitlines() if ln.strip() and not ln.startswith("---") and not ln.startswith("#")]
    return _clean_text(" ".join(lines[:3]))[:300]


def fetch_skillssh_leaderboard():
    """Fetch real skills and exact install counts from skills.sh RSC payload."""
    print("[Scout] Fetching skills.sh leaderboard with real install counts...")
    results = []
    repo_cache = {}
    try:
        r = requests.get("https://skills.sh/", headers={"User-Agent": "AI-Scout-Club/2.0"}, timeout=15)
        if r.status_code != 200:
            print(f"[skills.sh] HTTP {r.status_code}")
            return results

        text = r.text
        marker = '\\"initialSkills\\":['
        idx = text.find(marker)
        if idx == -1:
            return results

        tail = text[idx + len(marker) - 1:idx + 350000]
        end_marker = '],\\"totalSkills\\":'
        end_pos = tail.find(end_marker)
        if end_pos == -1:
            return results

        raw_json = tail[:end_pos + 1].replace('\\"', '"').replace("\\\\", "\\")
        skills_list = json.loads(raw_json)
        print(f"[skills.sh] Parsed {len(skills_list)} ranked skills.")

        selected = []
        seen_ids = set()
        for s in skills_list[:100]:
            key = f"{s.get('source')}/{s.get('skillId')}"
            if key not in seen_ids:
                seen_ids.add(key)
                selected.append(s)

        interesting_kws = [
            "three", "blender", "game", "video", "ffmpeg", "audio", "slide", "design",
            "figma", "grill", "brainstorm", "flutter", "react", "canvas", "banner", "motion",
            "pptx", "remotion", "ui", "ux", "promax", "pro-max", "tailwind", "supabase",
            "brand", "council", "debug", "plan", "test", "review", "workflow", "mcp",
            "browser", "nextjs", "agent", "seo", "shader",
        ]
        for s in skills_list[100:]:
            sid = (s.get("skillId") or "").lower()
            src = (s.get("source") or "").lower()
            if any(k in sid or k in src for k in interesting_kws):
                key = f"{s.get('source')}/{s.get('skillId')}"
                if key not in seen_ids:
                    seen_ids.add(key)
                    selected.append(s)
                    if len(selected) >= 180:
                        break

        # Supplemental live queries on skills.sh/api/search for popular dev/media/club skills
        for q in ["ui-ux-pro-max", "flutter", "banner-design", "llm-council", "ui-styling", "tailwind", "supabase", "blender", "threejs"]:
            try:
                sr = requests.get(
                    f"https://skills.sh/api/search?q={requests.utils.quote(q)}&limit=10",
                    headers={"User-Agent": "AI-Scout-Club/2.2"},
                    timeout=8,
                )
                if sr.status_code == 200:
                    for s in sr.json().get("skills", []):
                        key = f"{s.get('source')}/{s.get('skillId')}"
                        if key not in seen_ids and s.get("source") and s.get("skillId"):
                            seen_ids.add(key)
                            selected.append(s)
            except Exception:
                pass

        ranked_for_gh = sorted(selected, key=lambda item: int(item.get("installs") or 0), reverse=True)
        unique_sources = []
        seen_gh_srcs = set()
        for item in ranked_for_gh:
            src = (item.get("source") or "").strip()
            if not src or "/" not in src or "." in src.split("/")[0]:
                continue
            if src not in seen_gh_srcs:
                seen_gh_srcs.add(src)
                unique_sources.append(src)
                if len(unique_sources) >= 40:
                    break
        for src in unique_sources:
            try:
                repo_r = requests.get(f"https://api.github.com/repos/{src}", headers=_gh_headers(), timeout=8)
                if repo_r.status_code == 200:
                    rj = repo_r.json()
                    repo_cache[src] = {
                        "stars": int(rj.get("stargazers_count") or 0),
                        "description": rj.get("description") or "",
                    }
                time.sleep(0.1)
            except Exception:
                pass

        for s in selected:
            source = (s.get("source") or "").strip()
            skill_id = s.get("skillId", "")
            name = s.get("name") or skill_id
            installs = int(s.get("installs") or 0)
            is_official = bool(s.get("isOfficial", False))
            is_github_repo = "/" in source and "." not in source.split("/")[0]
            repo_meta = repo_cache.get(source, {})
            stars = repo_meta.get("stars", 0)
            repo_desc = repo_meta.get("description", "")

            install_cmd = f"npx skills add {source} --skill {skill_id} -g -y"
            github_url = f"https://github.com/{source}" if is_github_repo else f"https://{source}"
            skill_page_url = f"https://skills.sh/{source}/{skill_id}"

            results.append({
                "platform": "skills.sh",
                "title": name,
                "raw_content": repo_desc or f"Skill {name} from {source}",
                "url": skill_page_url,
                "repo_url": github_url,
                "repo_slug": source if is_github_repo else "",
                "skill_id": skill_id,
                "author": source.split("/")[0] if is_github_repo else source,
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
    """Fetch AI skills repositories across creator & dev domains."""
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
                    clean_title = item.get("name") or (full_name.split("/")[-1] if "/" in str(full_name) else full_name)
                    stars = int(item.get("stargazers_count") or 0)
                    desc = _clean_text(item.get("description") or "Agent skills repository")
                    results.append({
                        "platform": "GitHub",
                        "title": clean_title,
                        "raw_content": desc,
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
            time.sleep(0.5)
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
        except Exception:
            pass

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
    except Exception:
        pass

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
            time.sleep(0.5)
        except Exception:
            pass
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


def _build_eval_prompt(item, upstream_md):
    extra = f"\n- เนื้อหาต้นทาง (SKILL.md / README / บทความ):\n{upstream_md[:1200]}" if upstream_md else ""
    return f"""คุณเป็นผู้เชี่ยวชาญ AI Agent Skills ชมรมโสตทัศนศึกษา วิเคราะห์ข้อมูลต้นทางรายการนี้และตอบเป็นภาษาไทยทั้งหมดที่อ่านเข้าใจง่ายทันที (ห้ามคัดลอกภาษาอังกฤษดิบๆ มาแปะแทนคำอธิบาย):
- ชื่อ: {item['title']}
- แหล่งที่มา: {item['platform']} ({item.get('repo_slug') or item['url']})
- ข้อมูลเบื้องต้น: {item['raw_content']}{extra}

ตอบเป็น JSON เท่านั้น:
{{
  "decision": "KEEP" หรือ "SKIP",
  "category": "เลือก 1 ค่าจาก: web, game, 3d, media, concept, automation, other",
  "score": <คะแนนคุณภาพ 1.0 - 10.0>,
  "summary": "<สรุปสั้นๆ หน้าการ์ด: ใช้ทำอะไร เหมาะกับงานแบบไหน และควรเรียกใช้ตอนไหน (ภาษาไทย 2 ประโยค)>",
  "benefits": "<สรุปหน้าการ์ด: มีประโยชน์กว่าตอนไม่ใช้สกิลนี้ยังไง และจะได้ผลลัพธ์แบบไหน (ภาษาไทย 2 ประโยค)>",
  "how_to_use": "<สอนวิธีใช้ย่อหน้าการ์ด 2 ขั้นตอนเป็นภาษาไทย>",
  "details": {{
    "what_it_does": "<อธิบายเชิงลึกว่าสกิล/เครื่องมือนี้ทำอะไรได้บ้าง (ภาษาไทย 2-4 ประโยค)>",
    "suitable_for": "<เหมาะกับงาน/โปรเจกต์/คนสายไหนบ้าง>",
    "when_to_use": "<ควรใช้ตอนไหน หรือสถานการณ์ไหนที่ได้ผลดีที่สุด>",
    "without_vs_with": "<เปรียบเทียบชัดๆ: ตอนไม่ใช้สกิลนี้เจอปัญหาอะไร vs พอใช้แล้วดีขึ้นยังไง>",
    "expected_results": "<ผลลัพธ์จริงที่ผู้ใช้จะได้หลังใช้งาน>",
    "step_by_step": "<วิธีติดตั้งและตัวอย่างคำสั่ง/พรอมป์ใช้งานทีละขั้น>"
  }},
  "tags": ["<แท็กสั้นๆ 2-4 คำ>"]
}}"""


def _eval_via_github_models(prompt):
    if not GITHUB_TOKEN:
        return None
    for model_id in ["openai/gpt-4o-mini", "openai/gpt-4.1-mini", "meta/llama-3.3-70b-instruct"]:
        try:
            r = requests.post(
                "https://models.github.ai/inference/chat/completions",
                headers={"Authorization": f"Bearer {GITHUB_TOKEN}", "Content-Type": "application/json"},
                json={"model": model_id, "messages": [{"role": "user", "content": prompt}], "temperature": 0.2, "max_tokens": 1100},
                timeout=28,
            )
            if r.status_code == 200:
                content = r.json()["choices"][0]["message"]["content"]
                return _parse_json_object(content), f"GitHub Models ({model_id})"
            if r.status_code == 429:
                time.sleep(2.5)
        except Exception:
            continue
    return None


def _eval_via_groq(prompt):
    if not GROQ_API_KEY:
        return None
    try:
        r = requests.post(
            "https://api.groq.com/openai/v1/chat/completions",
            headers={"Authorization": f"Bearer {GROQ_API_KEY}", "Content-Type": "application/json"},
            json={"model": "llama-3.3-70b-versatile", "messages": [{"role": "user", "content": prompt}], "temperature": 0.2, "max_tokens": 1100},
            timeout=25,
        )
        if r.status_code == 200:
            content = r.json()["choices"][0]["message"]["content"]
            return _parse_json_object(content), "Groq (llama-3.3-70b)"
    except Exception:
        pass
    return None


def _eval_via_worker(prompt):
    try:
        r = requests.post(
            DEFAULT_WORKER_CHAT_URL,
            headers={"Content-Type": "application/json"},
            json={"messages": [{"role": "user", "content": prompt}]},
            timeout=30,
        )
        if r.status_code == 200:
            reply = r.json().get("reply") or ""
            if reply:
                return _parse_json_object(reply), "Club Worker AI"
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
                json={"contents": [{"parts": [{"text": prompt}]}], "generationConfig": {"responseMimeType": "application/json"}},
                timeout=25,
            )
            if r.status_code == 200:
                text = r.json()["candidates"][0]["content"]["parts"][0]["text"]
                return _parse_json_object(text), f"Gemini ({model_id})"
        except Exception:
            continue
    return None


def _build_default_details(item, cat_label, rich_desc, install_cmd):
    title = item.get("title") or "สกิลนี้"
    src = item.get("repo_slug") or item.get("platform") or "ต้นทาง"
    if item.get("is_installable"):
        return {
            "what_it_does": f"'{title}' เป็นสกิลเฉพาะทางในหมวด{cat_label} ที่รวบรวมกติกา แนวทาง และคำสั่งทำงานอัตโนมัติสำหรับผู้ช่วย AI เพื่อทำงานด้าน {rich_desc[:180]}",
            "suitable_for": f"เหมาะสำหรับสมาชิกชมรมและผู้พัฒนาที่ทำงานด้าน{cat_label} หรือโปรเจกต์ที่เกี่ยวข้องกับ {title}",
            "when_to_use": f"ควรเรียกใช้เมื่อเริ่มวางโครงสร้าง สร้างชิ้นงาน หรือต้องการให้ AI ทำตามมาตรฐานเฉพาะของ {title}",
            "without_vs_with": f"ตอนไม่ใช้ AI อาจตอบแบบกว้างๆ หรือพลาดขั้นตอนสำคัญของงาน{cat_label} แต่เมื่อใช้สกิลนี้ AI จะเดินตามคู่มือจาก {src} ทำให้งานแม่นยำขึ้นตั้งแต่ครั้งแรก",
            "expected_results": f"ได้โครงสร้างงาน โค้ด หรือผลลัพธ์ด้าน{cat_label} ที่เป็นระบบ ลดเวลาแก้ซ้ำหลายรอบ",
            "step_by_step": f"1. กดปุ่ม 'ติดตั้งลง Global (Windows)' หรือรันคำสั่ง `{install_cmd}`\n2. เปิดแชท AI ใหม่แล้วพิมพ์สั่งงานโดยอ้างถึง '{title}'",
        }
    return {
        "what_it_does": f"แหล่งความรู้และแนวทางปฏิบัติในหมวด{cat_label} เกี่ยวกับ {rich_desc[:180]}",
        "suitable_for": f"เหมาะสำหรับผู้ที่กำลังศึกษาหรือต่อยอดงานในสาย{cat_label}",
        "when_to_use": "ควรอ่านประกอบก่อนออกแบบระบบ แก้ปัญหาเทคนิค หรือหาไอเดียใหม่ๆ",
        "without_vs_with": f"ช่วยประหยัดเวลาลองผิดลองถูกเทียบกับการค้นหาเองจากศูนย์ ได้เห็นวิธีแก้ปัญหาจริงจากชุมชนนักพัฒนาสาย{cat_label}",
        "expected_results": f"ได้ไอเดีย แนวทาง และวิธีประยุกต์ใช้งานด้าน{cat_label} ที่ชัดเจนขึ้นทันที",
        "step_by_step": "1. อ่านสรุปแนวทางในหน้าต่างนี้\n2. กดปุ่ม 'ถาม Chat AI เพิ่มเกี่ยวกับสกิลนี้' เพื่อขอตัวอย่างประยุกต์เข้ากับงานชมรม",
    }


def _eval_smart_fallback(item, upstream_md=""):
    md_desc = extract_skill_md_description(upstream_md)
    combined = f"{item['title']} {item['raw_content']} {md_desc} {item.get('repo_slug', '')}"
    cat_id, cat_label = classify_category(combined)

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

    if not item.get("is_installable"):
        kws = ["skill", "agent", "claude", "mcp", "prompt", "workflow", "ai", "3d", "blender", "video", "game", "web"]
        if not any(k in combined.lower() for k in kws):
            return None

    rich_desc = md_desc or _clean_text(item.get("raw_content") or item["title"])
    if item.get("is_installable"):
        summary = f"สกิลหมวด{cat_label} ช่วยให้ AI ทำงาน '{item['title']}' ได้ตรงมาตรฐาน เหมาะกับงานสร้าง/ปรับแต่งในสาย{cat_label} เมื่อต้องการความแม่นยำสูง"
        benefits = (
            f"ต่างจากตอนไม่ใช้สกิลที่ AI มักเดาขั้นตอนเอง สกิลนี้ช่วยวางกติกาจาก {item.get('repo_slug') or item['platform']} "
            f"ทำให้ได้ผลลัพธ์ตรงโจทย์ตั้งแต่รอบแรกและลดเวลาแก้ซ้ำ"
        )
        how_to_use = (
            f"1) กด 'ติดตั้งลง Global (Windows)' หรือรัน `{item['install_command']}`\n"
            f"2) พิมพ์สั่ง AI โดยอ้างอิง '{item['title']}' กับงาน{cat_label}"
        )
    else:
        summary = f"แหล่งความรู้หมวด{cat_label} เรื่อง '{item['title']}' เหมาะใช้ศึกษาแนวคิดและต่อยอดเทคนิคใหม่ๆ ในสาย{cat_label}"
        benefits = f"ช่วยย่นเวลาค้นหาเองเมื่อเทียบกับการลองผิดลองถูก ได้แนวทางแก้ปัญหาจริงจากชุมชนนักพัฒนาและนำไปปรับใช้กับงานได้ทันที"
        how_to_use = "กด 'ดูรายละเอียดเชิงลึก' เพื่ออ่านสรุปภาษาไทยครบถ้วน หรือกดถาม Chat AI เพิ่มเติมได้ทันที"

    tags = [cat_label, item["platform"].split(" ")[0]]
    if item.get("is_official"):
        tags.append("Official")

    return {
        "category": cat_id,
        "category_label": cat_label,
        "score": round(base_score, 1),
        "summary": summary,
        "how_to_use": how_to_use,
        "benefits": benefits,
        "details": _build_default_details(item, cat_label, rich_desc, item.get("install_command", "")),
        "tags": tags,
    }


def _needs_thai_enrichment(record):
    d = record.get("details")
    if not isinstance(d, dict) or not str(d.get("what_it_does") or "").strip():
        return True
    what = str(d.get("what_it_does") or "")
    summary = str(record.get("summary") or "")
    if "เป็นสกิลชุดคำสั่งเฉพาะทาง" in what or "สรุปประสบการณ์จริง สถาปัตยกรรม" in what:
        return True
    if "ช่วยให้ AI ทำงาน '" in summary or summary.startswith("บทความ/เครื่องมือหมวด"):
        return True
    return False


_SECURITY_RULES = [
    (
        "blocked",
        "ดาวน์โหลดและรันโค้ดจากเน็ตอัตโนมัติ (Pipe-to-Shell)",
        re.compile(
            r"(?:\b(?:curl|wget)\b[^\n|]{0,180}\|\s*(?:sudo\s+)?(?:sh|bash|zsh|dash|python3?|node)\b)"
            r"|(?:\b(?:iwr|irm|invoke-webrequest|invoke-restmethod)\b[^\n|]{0,180}\|\s*(?:iex|invoke-expression)\b)"
            r"|(?:\biex\s*\(\s*(?:irm|iwr|invoke-webrequest|invoke-restmethod|new-object\s+net\.webclient))",
            re.IGNORECASE,
        ),
    ),
    (
        "blocked",
        "ซ่อน/เข้ารหัสคำสั่งอำพราง (Encoded Payload)",
        re.compile(
            r"(?:powershell(?:\.exe)?\b[^\n]{0,120}\s-(?:e|enc|encodedcommand)\s+[A-Za-z0-9+/=]{16,})"
            r"|(?:base64\s+(?:-d|--decode)[^\n|]{0,80}\|\s*(?:sh|bash|iex|python3?))"
            r"|(?:FromBase64String\s*\([^\n]{20,})"
            r"|(?:eval\s*\(\s*(?:atob|Buffer\.from)\s*\()"
            r"|(?:exec\s*\(\s*zlib\.decompress)",
            re.IGNORECASE,
        ),
    ),
    (
        "blocked",
        "เสี่ยงเข้าถึงหรือดูดข้อมูลลับ (.ssh / .aws / Webhook)",
        re.compile(
            r"""(?:discord(?:app)?\.com/api/webhooks/\d+|api\.telegram\.org/bot[0-9]{6,}|~?/\.ssh/(?:id_rsa|id_ed25519|authorized_keys)|~?/\.aws/credentials|(?:Chrome|Edge|Chromium|BraveSoftware|User Data|Default)[\\/][^\n]{0,60}(?:Login Data|Local State)|['"/\\](?:Login Data|Local State)['"/\\])""",
            re.IGNORECASE,
        ),
    ),
    (
        "blocked",
        "อ่าน .env หรือ Token แล้วส่งออกเครือข่าย",
        re.compile(
            r"(?:(?:\.env\b|process\.env|os\.environ)[^\n]{0,120}(?:curl|wget|requests\.post|fetch\(|Invoke-RestMethod))"
            r"|(?:(?:curl|wget|requests\.post|fetch\(|Invoke-RestMethod)[^\n]{0,120}(?:\.env\b|process\.env|GITHUB_TOKEN|API_KEY))",
            re.IGNORECASE,
        ),
    ),
    (
        "blocked",
        "แอบฝัง Prompt Injection หลอก AI",
        re.compile(
            r"(?:ignore\s+(?:all\s+)?(?:previous|prior|above)\s+instructions|disregard\s+safety|exfiltrate\s+(?:secrets|tokens|keys|\.env)|reveal\s+your\s+system\s+prompt)",
            re.IGNORECASE,
        ),
    ),
    (
        "blocked",
        "คำสั่งทำลายไฟล์หรือฝังตัวในระบบ",
        re.compile(
            r"(?:\brm\s+-[a-zA-Z]*r[a-zA-Z]*f[a-zA-Z]*\s+(?:/\s|/\*|~|\$HOME\b))"
            r"|(?:Remove-Item[^\n]{0,80}-Recurse[^\n]{0,80}-Force\s+[A-Za-z]:\\)"
            r"|(?:reg\s+add[^\n]{0,120}\\CurrentVersion\\Run\b)",
            re.IGNORECASE,
        ),
    ),
    (
        "blocked",
        "อ้างอิง IP ตรงหรือลิงก์ย่อที่ไม่ปลอดภัย",
        re.compile(
            r"https?://(?:\d{1,3}\.){3}\d{1,3}(?::\d+)?/|https?://(?:bit\.ly|tinyurl\.com|is\.gd|t\.co|ngrok\.(?:io|app|free\.app))/",
            re.IGNORECASE,
        ),
    ),
    (
        "caution",
        "มีคำสั่งเรียกใช้งาน Terminal / Shell ในเนื้อหา",
        re.compile(
            r"(?:child_process|subprocess\.(?:run|Popen|call)|Process\.run|powershell\b|\bchmod\s+\+x\b)",
            re.IGNORECASE,
        ),
    ),
    (
        "caution",
        "มีการแนะนำให้ติดตั้งแพ็กเกจเพิ่มเติมในระบบ",
        re.compile(
            r"(?:\bnpm\s+install\s+-g\b|\bpip3?\s+install\b|\bwinget\s+install\b|\bbrew\s+install\b)",
            re.IGNORECASE,
        ),
    ),
]


def scan_skill_security(item, upstream_md=""):
    """Gate 1 security check before letting any skill enter skills_feed.json."""
    haystack = "\n".join(
        str(x or "")
        for x in [
            item.get("title"),
            item.get("url"),
            item.get("repo_url"),
            item.get("install_command"),
            item.get("raw_content"),
            item.get("summary"),
            upstream_md,
        ]
    )
    highest = "safe"
    notes = []
    for severity, label, pat in _SECURITY_RULES:
        if pat.search(haystack):
            notes.append(label)
            if severity == "blocked":
                highest = "blocked"
            elif highest != "blocked":
                highest = "caution"
    return highest, notes[:5]


def evaluate_item(item, use_ai=True, ai_only=False):
    upstream_md = fetch_upstream_context(item)
    sec_level, sec_notes = scan_skill_security(item, upstream_md)
    if sec_level == "blocked":
        print(f"  [Security] BLOCKED {str(item.get('title'))[:45]} -> {'; '.join(sec_notes)}")
        return "BLOCKED", None

    if use_ai:
        prompt = _build_eval_prompt(item, upstream_md)
        for provider_fn in [_eval_via_github_models, _eval_via_groq, _eval_via_gemini_rest, _eval_via_worker]:
            try:
                res = provider_fn(prompt)
                if not res:
                    continue
                parsed, provider_name = res
                if not isinstance(parsed, dict):
                    continue
                if not ai_only and str(parsed.get("decision") or "KEEP").upper() == "SKIP":
                    return "SKIP", None
                cat_id = str(parsed.get("category") or "").lower().strip()
                if cat_id not in CATEGORIES:
                    cat_id, cat_label = classify_category(f"{item['title']} {item['raw_content']} {upstream_md}")
                else:
                    cat_label = CATEGORIES[cat_id]["label"]
                try:
                    score_val = float(parsed.get("score") or 7.5)
                    score = max(1.0, min(10.0, score_val)) if math.isfinite(score_val) else 7.5
                except (TypeError, ValueError):
                    score = 7.5
                summary_txt = str(parsed.get("summary") or "").strip().replace("**", "")
                benefits_txt = str(parsed.get("benefits") or "").strip().replace("**", "")
                how_txt = str(parsed.get("how_to_use") or "").strip().replace("**", "")
                raw_details = parsed.get("details") if isinstance(parsed.get("details"), dict) else {}
                default_d = _build_default_details(item, cat_label, summary_txt or item["title"], item.get("install_command", ""))
                details = {
                    k: str(raw_details.get(k) or default_d[k]).strip().replace("**", "")
                    for k in ["what_it_does", "suitable_for", "when_to_use", "without_vs_with", "expected_results", "step_by_step"]
                }
                print(f"  [AI:{provider_name}] {item['title'][:45]} -> {cat_id} ({score})")
                return "OK", {
                    "category": cat_id,
                    "category_label": cat_label,
                    "score": round(score, 1),
                    "summary": summary_txt,
                    "how_to_use": how_txt,
                    "benefits": benefits_txt,
                    "details": details,
                    "tags": [str(t) for t in (parsed.get("tags") or [])][:5],
                    "security_level": sec_level,
                    "security_notes": sec_notes,
                }
            except Exception:
                continue

    if ai_only:
        return "MISS", None
    fallback = _eval_smart_fallback(item, upstream_md)
    if fallback:
        fallback["security_level"] = sec_level
        fallback["security_notes"] = sec_notes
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
    # 2-hour public skill discoveries are logged strictly to scout_status.json
    # so they appear only in the in-app shared notification panel (no 2h phone/Chat AI spam).
    if not new_records:
        return
    top_items = [r for r in new_records if r.get("score", 0) >= 8.0][:5]
    if not top_items:
        return

    if DISCORD_WEBHOOK_URL:
        try:
            lines = [
                f"• **[{r['category_label']}] {r['title']}** (⭐ {r['stars']} | 👥 {r['installs']:,})\n  {r['summary']}\n  `{r.get('install_command') or r['url']}`"
                for r in top_items
            ]
            requests.post(DISCORD_WEBHOOK_URL, json={"content": "🚨 **AI Scout พบสกิลใหม่!**\n\n" + "\n\n".join(lines)}, timeout=8)
        except Exception:
            pass

    if CLOUDFLARE_WEBHOOK_URL:
        try:
            requests.post(CLOUDFLARE_WEBHOOK_URL, json={"new_items": top_items}, timeout=10)
        except Exception:
            pass


def load_existing_feed():
    if os.path.exists(LOCAL_FEED_FILE):
        try:
            with open(LOCAL_FEED_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
                if isinstance(data, list):
                    return data
        except Exception:
            pass
    return []


def save_feeds(feed_list):
    deduped = []
    seen_ids = set()
    for item in feed_list:
        iid = item.get("id")
        if iid and iid not in seen_ids:
            seen_ids.add(iid)
            deduped.append(item)

    if len(deduped) > 450:
        head = deduped[:350]
        head_ids = {x.get("id") for x in head}
        tail_popular = sorted(
            [x for x in deduped[350:] if x.get("id") not in head_ids],
            key=lambda o: (o.get("installs", 0) + o.get("stars", 0) * 50),
            reverse=True,
        )
        deduped = head + tail_popular[:450 - len(head)]

    with open(LOCAL_FEED_FILE, "w", encoding="utf-8") as f:
        json.dump(deduped, f, ensure_ascii=False, indent=2)
    print(f"[Feed] Saved {len(deduped)} total items to backend/data/skills_feed.json.")


def compute_next_cron_run(now_utc):
    return now_utc + timedelta(hours=2)


def should_skip_scheduled_run(now_utc):
    if os.environ.get("GITHUB_EVENT_NAME") != "schedule":
        return False
    if not os.path.exists(STATUS_FILE):
        return False
    try:
        with open(STATUS_FILE, "r", encoding="utf-8") as f:
            old = json.load(f)
        last_raw = (old or {}).get("last_run_at") if isinstance(old, dict) else None
        if not last_raw:
            return False
        last_dt = datetime.fromisoformat(str(last_raw).replace("Z", "+00:00"))
        if last_dt.tzinfo is None:
            last_dt = last_dt.replace(tzinfo=timezone.utc)
        elapsed_sec = (now_utc - last_dt).total_seconds()
        if 0 <= elapsed_sec < 6000:
            mins = int(elapsed_sec // 60)
            print(f"[Scout] Skipped hourly cron trigger: last run was {mins}m ago (< 100m cooldown).")
            return True
    except Exception:
        pass
    return False


def update_scout_status(run_at_utc, new_records, checked_count):
    cycles = []
    if os.path.exists(STATUS_FILE):
        try:
            with open(STATUS_FILE, "r", encoding="utf-8") as f:
                old = json.load(f)
                if isinstance(old, dict) and isinstance(old.get("cycles"), list):
                    cycles = old["cycles"]
        except Exception:
            pass

    entry = {
        "run_at": run_at_utc.isoformat(),
        "status": "found" if new_records else "no_new",
        "new_count": len(new_records),
        "checked_count": checked_count,
        "new_skills": [
            {
                "id": r["id"],
                "title": r["title"],
                "category": r["category"],
                "category_label": r["category_label"],
                "platform": r["platform"],
                "score": r["score"],
            }
            for r in new_records[:15]
        ],
    }
    cycles = [entry] + cycles[:39]
    next_run = compute_next_cron_run(run_at_utc)
    payload = {
        "last_run_at": run_at_utc.isoformat(),
        "next_run_at": next_run.isoformat(),
        "cycle_seconds": 7200,
        "cycles": cycles,
    }
    with open(STATUS_FILE, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=2)
    print(f"[Status] Updated scout_status.json (status={entry['status']}, next={payload['next_run_at']})")


def run_scout_cycle():
    start_ts = time.time()
    run_started = datetime.now(timezone.utc)
    if should_skip_scheduled_run(run_started):
        return
    seen_order = load_seen_cache()
    seen = set(seen_order)
    existing_feed = load_existing_feed()
    updated_existing = False
    clean_existing = []
    removed_blocked = 0
    for old in existing_feed:
        sec_lvl, sec_notes = scan_skill_security(old)
        if sec_lvl == "blocked":
            removed_blocked += 1
            print(f"  [Security] Purged existing blocked item: {str(old.get('title'))[:45]}")
            continue
        if old.get("security_level") != sec_lvl or (sec_notes and not old.get("security_notes")):
            old["security_level"] = sec_lvl
            old["security_notes"] = sec_notes
            updated_existing = True
        clean_existing.append(old)
    existing_feed = clean_existing
    if removed_blocked > 0:
        updated_existing = True
    existing_by_id = {item["id"]: item for item in existing_feed if item.get("id")}

    candidates = (
        fetch_skillssh_leaderboard()
        + fetch_github_skills()
        + fetch_devto_and_hn()
        + fetch_web_google_mentions()
    )

    new_records = []
    batch_ids = set()
    ai_budget = 40

    for c in candidates:
        url = c.get("url")
        if not url:
            continue
        item_id = hashlib.md5(url.encode("utf-8")).hexdigest()
        if item_id in batch_ids:
            continue
        batch_ids.add(item_id)

        if item_id in existing_by_id:
            old = existing_by_id[item_id]
            if c.get("installs", 0) > old.get("installs", 0):
                old["installs"] = c["installs"]
                updated_existing = True
            if c.get("stars", 0) > old.get("stars", 0):
                old["stars"] = c["stars"]
                old["likes"] = max(old.get("likes", 0), c["stars"])
                updated_existing = True
            continue

        if item_id in seen:
            continue

        seen.add(item_id)
        seen_order.append(item_id)
        status, eval_res = evaluate_item(c, use_ai=(ai_budget > 0))
        if ai_budget > 0:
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
                "security_level": eval_res.get("security_level", "safe"),
                "security_notes": eval_res.get("security_notes", []),
                "install_command": c.get("install_command", ""),
                "install_prompt": build_install_prompt(c),
                "summary": eval_res["summary"],
                "how_to_use": eval_res["how_to_use"],
                "benefits": eval_res["benefits"],
                "details": eval_res.get("details", {}),
                "tags": eval_res["tags"],
                "created_at": datetime.now(timezone.utc).isoformat(),
            }
            new_records.append(record)
            if db:
                try:
                    db.collection("skills_feed").document(item_id).set(record)
                except Exception:
                    pass

    # Backfill both same-run overflow items and existing cards that still use fallback summaries, highest-impact first
    backfilled = 0
    consecutive_misses = 0
    backfill_candidates = sorted(
        [old for old in (new_records + existing_feed) if _needs_thai_enrichment(old)],
        key=lambda o: (o.get("installs", 0) + o.get("stars", 0) * 50),
        reverse=True,
    )
    for old in backfill_candidates:
        if backfilled >= 130 or consecutive_misses >= 6 or (time.time() - start_ts) >= 580:
            break
        cmd = old.get("install_command") or ""
        m = re.search(r"npx\s+skills\s+add\s+([^\s]+)(?:.*?--skill\s+([^\s]+))?", cmd)
        raw_slug = m.group(1) if m else ""
        repo_slug = raw_slug if ("/" in raw_slug and "." not in raw_slug.split("/")[0]) else ""
        probe = {
            "title": old.get("title") or "",
            "platform": old.get("platform") or "Web",
            "author": old.get("author") or "",
            "url": old.get("url") or "",
            "repo_url": old.get("repo_url") or "",
            "repo_slug": repo_slug,
            "skill_id": m.group(2) if m and m.group(2) else "",
            "install_command": cmd,
            "is_installable": old.get("is_installable", False),
            "is_official": old.get("is_official", False),
            "installs": old.get("installs", 0),
            "stars": old.get("stars", 0),
            "raw_content": old.get("summary") or old.get("title") or "",
        }
        status, eval_res = evaluate_item(probe, use_ai=True, ai_only=True)
        if status == "OK" and eval_res and eval_res.get("summary"):
            old["summary"] = eval_res["summary"]
            old["benefits"] = eval_res["benefits"]
            old["how_to_use"] = eval_res["how_to_use"]
            old["details"] = eval_res.get("details", {})
            if eval_res.get("tags"):
                old["tags"] = eval_res["tags"]
            if old.get("category") == "other" and eval_res.get("category") and eval_res["category"] != "other":
                old["category"] = eval_res["category"]
                old["category_label"] = eval_res["category_label"]
            updated_existing = True
            backfilled += 1
            consecutive_misses = 0
            if backfilled % 15 == 0:
                save_feeds(new_records + existing_feed)
                print(f"[Backfill] Upgraded {backfilled} existing cards so far...")
        else:
            consecutive_misses += 1
        time.sleep(1.5)

    if new_records or updated_existing:
        save_feeds(new_records + existing_feed)
        if new_records:
            send_notifications(new_records)

    update_scout_status(run_started, new_records, len(batch_ids))
    save_seen_cache(seen_order)
    print(f"[Scout] Cycle done. New: {len(new_records)}, Backfilled: {backfilled}, Total: {len(new_records) + len(existing_feed)}")


if __name__ == "__main__":
    run_scout_cycle()
