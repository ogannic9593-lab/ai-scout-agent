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
FIREBASE_CREDS = os.environ.get("FIREBASE_CREDENTIALS_JSON") or os.environ.get("FIREBASE_CREDENTIALS_PATH")

DATA_DIR = os.path.join(os.path.dirname(__file__), "data")
os.makedirs(DATA_DIR, exist_ok=True)
CACHE_FILE = os.path.join(DATA_DIR, "seen_urls.json")
LOCAL_FEED_FILE = os.path.join(DATA_DIR, "skills_feed.json")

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
            print("[Firebase] Connected to Firestore via JSON secret.")
        else:
            cred_path = FIREBASE_CREDS if FIREBASE_CREDS and os.path.exists(FIREBASE_CREDS) else "serviceAccountKey.json"
            if os.path.exists(cred_path):
                cred = credentials.Certificate(cred_path)
                firebase_admin.initialize_app(cred)
                db = firestore.client()
                print("[Firebase] Connected to Firestore via file.")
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
    recent = list(seen_set)[-500:]
    with open(CACHE_FILE, "w", encoding="utf-8") as f:
        json.dump(recent, f, ensure_ascii=False, indent=2)


def fetch_github_skills():
    """Fetch freshly updated AI skills from GitHub."""
    print("[Scout] Searching GitHub for new AI skills & agent tools...")
    results = []
    queries = [
        "topic:agent-skills",
        "topic:claude-skills",
        "claude-skill in:name,description",
        "agent-skill in:name,description",
    ]

    for q in queries:
        url = f"https://api.github.com/search/repositories?q={requests.utils.quote(q)}&sort=updated&order=desc&per_page=5"
        headers = {"User-Agent": "AI-Knowledge-Scout/1.0"}
        if GITHUB_TOKEN:
            headers["Authorization"] = f"Bearer {GITHUB_TOKEN}"
        try:
            r = requests.get(url, headers=headers, timeout=10)
            if r.status_code == 200:
                data = r.json()
                for item in data.get("items", []):
                    results.append({
                        "platform": "GitHub",
                        "title": item.get("full_name") or item.get("name"),
                        "raw_content": f"{item.get('description') or 'No description'} (Stars: {item.get('stargazers_count')}, Language: {item.get('language')})",
                        "url": item.get("html_url"),
                        "author": item.get("owner", {}).get("login", "unknown"),
                    })
            else:
                print(f"[GitHub] HTTP {r.status_code} for '{q}'")
            time.sleep(1)
        except Exception as e:
            print(f"Error fetching GitHub query '{q}': {e}")
    return results


def fetch_reddit_posts():
    """Fetch latest AI community discussions from Reddit (RSS fallback if JSON blocked)."""
    print("[Scout] Searching Reddit for new AI skills & workflows...")
    results = []
    subreddits = ["ClaudeAI", "ChatGPTCoding", "LocalLLaMA"]
    headers = {"User-Agent": "Mozilla/5.0 (compatible; AIScoutBot/1.0; +https://github.com)"}

    for sub in subreddits:
        rss_url = f"https://www.reddit.com/r/{sub}/new/.rss?limit=6"
        try:
            r = requests.get(rss_url, headers=headers, timeout=10)
            if r.status_code == 200:
                root = ET.fromstring(r.text)
                ns = {"atom": "http://www.w3.org/2005/Atom"}
                for entry in root.findall("atom:entry", ns)[:6]:
                    title_el = entry.find("atom:title", ns)
                    link_el = entry.find("atom:link", ns)
                    content_el = entry.find("atom:content", ns)
                    author_el = entry.find("atom:author/atom:name", ns)

                    title = title_el.text.strip() if title_el is not None and title_el.text else ""
                    link = link_el.attrib.get("href", "") if link_el is not None else ""
                    raw_html = content_el.text if content_el is not None and content_el.text else ""
                    clean_body = re.sub(r"<[^>]+>", " ", html.unescape(raw_html)).strip()[:400]
                    author = author_el.text.strip() if author_el is not None and author_el.text else "redditor"
                    if title and link:
                        results.append({
                            "platform": f"Reddit (r/{sub})",
                            "title": title,
                            "raw_content": clean_body or title,
                            "url": link,
                            "author": author,
                        })
            else:
                print(f"[Reddit RSS] HTTP {r.status_code} for r/{sub} (skipping)")
            time.sleep(1)
        except Exception as e:
            print(f"Error fetching Reddit r/{sub}: {e}")
    return results


def fetch_devto_and_hn():
    """Fetch reliable AI agent/skill articles from Dev.to and Hacker News."""
    print("[Scout] Searching Dev.to and Hacker News for AI skills...")
    results = []

    try:
        r = requests.get("https://dev.to/api/articles?tag=ai&per_page=8", timeout=10)
        if r.status_code == 200:
            for art in r.json():
                desc = (art.get("description") or "")[:350]
                title = art.get("title") or "Untitled"
                url = art.get("url")
                if url:
                    results.append({
                        "platform": "Web / Dev.to",
                        "title": title,
                        "raw_content": desc or title,
                        "url": url,
                        "author": (art.get("user") or {}).get("username") or "devto",
                    })
    except Exception as e:
        print(f"Error fetching Dev.to: {e}")

    try:
        hn_url = "https://hn.algolia.com/api/v1/search_by_date?query=claude%20skill%20OR%20agent%20skills&tags=story&hitsPerPage=6"
        r = requests.get(hn_url, timeout=10)
        if r.status_code == 200:
            for hit in r.json().get("hits", []):
                title = hit.get("title") or "Untitled"
                story_url = hit.get("url") or f"https://news.ycombinator.com/item?id={hit.get('objectID')}"
                results.append({
                    "platform": "Web / HN",
                    "title": title,
                    "raw_content": (hit.get("story_text") or title)[:400],
                    "url": story_url,
                    "author": hit.get("author") or "hn",
                })
    except Exception as e:
        print(f"Error fetching Hacker News: {e}")

    return results


def _decode_ddg_url(href):
    """Extract real target URL from DuckDuckGo redirect link."""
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
    """Search for shared AI skills on Facebook, Instagram, and web blogs."""
    print("[Scout] Searching web index for Facebook/IG AI skill shares...")
    results = []
    queries = [
        'site:facebook.com ("แจก skill" OR "claude skill" OR "agent skill")',
        'site:facebook.com/groups ("prompt ai" OR "แจก prompt")',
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

                for idx, (raw_href, raw_title) in enumerate(links[:4]):
                    target_url = _decode_ddg_url(raw_href)
                    if not target_url.startswith("http"):
                        continue
                    clean_title = re.sub(r"<[^>]+>", "", html.unescape(raw_title)).strip()
                    clean_snip = ""
                    if idx < len(snippets):
                        clean_snip = re.sub(r"<[^>]+>", "", html.unescape(snippets[idx])).strip()

                    results.append({
                        "platform": plat,
                        "title": clean_title or f"{plat} AI Share",
                        "raw_content": clean_snip or clean_title,
                        "url": target_url,
                        "author": plat,
                    })
            time.sleep(1)
        except Exception as e:
            print(f"Web search warning for '{q}': {e}")
    return results


def _parse_json_object(text):
    """Extract and parse a JSON object from model output."""
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = re.sub(r"^```(?:json)?\s*", "", cleaned)
        cleaned = re.sub(r"\s*```$", "", cleaned)
    match = re.search(r"\{.*\}", cleaned, re.S)
    if match:
        return json.loads(match.group(0))
    return json.loads(cleaned)


def _build_eval_prompt(item):
    return f"""คุณเป็น AI ผู้เชี่ยวชาญด้าน AI Agents, Claude Skills และ Prompt Engineering
ช่วยประเมินโพสต์/คลังโค้ดต่อไปนี้:
- หัวข้อ: {item['title']}
- แหล่งที่มา: {item['platform']}
- เนื้อหา: {item['raw_content']}

ตอบกลับเป็น JSON เท่านั้น ตามโครงสร้างนี้:
{{
  "decision": "KEEP" หรือ "SKIP",
  "score": <ตัวเลข 1.0 ถึง 10.0>,
  "summary": "<สรุปเป็นภาษาไทย 2-3 บรรทัด ว่าได้เทคนิค เครื่องมือ หรือสกิลอะไร และนำไปใช้ทำอะไรได้บ้าง>",
  "tags": ["<แท็กสั้นๆ 2-3 คำ>"]
}}

กติกา:
- เลือก "SKIP" เฉพาะกรณีที่เป็นสแปม ขายคอร์สตรงๆ หรือไม่เกี่ยวกับ AI/Agent/เทคโนโลยี/การพัฒนาโปรเจกต์
- เลือก "KEEP" หากมีประโยชน์ในการเรียนรู้ AI, Skill, Workflow, Prompt หรือเครื่องมือพัฒนาซอฟต์แวร์"""


def _eval_via_github_models(prompt):
    """Free AI inference inside GitHub Actions using GITHUB_TOKEN (models: read)."""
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
                    "max_tokens": 350,
                },
                timeout=20,
            )
            if r.status_code == 200:
                content = r.json()["choices"][0]["message"]["content"]
                return _parse_json_object(content), f"GitHub Models ({model_id})"
            print(f"[GitHub Models] {model_id} HTTP {r.status_code}: {r.text[:160]}")
        except Exception as e:
            print(f"[GitHub Models] {model_id} error: {e}")
    return None


def _eval_via_groq(prompt):
    """Optional free Groq inference if GROQ_API_KEY is provided."""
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
                "max_tokens": 350,
            },
            timeout=20,
        )
        if r.status_code == 200:
            content = r.json()["choices"][0]["message"]["content"]
            return _parse_json_object(content), "Groq (llama-3.3-70b)"
    except Exception as e:
        print(f"[Groq] error: {e}")
    return None


def _eval_via_gemini_rest(prompt):
    """Call Gemini REST API directly without deprecated SDK."""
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


def _eval_keyword_fallback(item):
    """Smart heuristic fallback if all external AI APIs are restricted or out of quota."""
    combined = f"{item['title']} {item['raw_content']}".lower()
    keywords = ["skill", "agent", "claude", "mcp", "prompt", "workflow", "ai", "llm", "cursor", "codex", "antigravity"]
    hits = [kw for kw in keywords if kw in combined]
    if not hits:
        return None
    score = min(9.2, 6.5 + len(hits) * 0.5)
    snippet = item["raw_content"].strip()[:180] or item["title"]
    return {
        "score": score,
        "summary": f"[{item['platform']}] {snippet}",
        "tags": [h.capitalize() for h in hits[:3]],
    }


def evaluate_with_ai(item):
    """Evaluate item via GitHub Models -> Groq -> Gemini -> Keyword Fallback."""
    prompt = _build_eval_prompt(item)

    for provider_fn in [_eval_via_github_models, _eval_via_groq, _eval_via_gemini_rest]:
        try:
            res = provider_fn(prompt)
            if not res:
                continue
            parsed, provider_name = res
            if not isinstance(parsed, dict):
                continue
            decision = str(parsed.get("decision") or "KEEP").upper()
            if decision == "SKIP":
                return "SKIP", None
            try:
                score = float(parsed.get("score") or 7.0)
            except (TypeError, ValueError):
                score = 7.0
            raw_tags = parsed.get("tags")
            tags = [str(t) for t in raw_tags][:5] if isinstance(raw_tags, list) else ["AI"]
            summary = str(parsed.get("summary") or item.get("raw_content") or item.get("title") or "").strip()
            print(f"  [Evaluated via {provider_name}] {str(item.get('title') or '')[:50]}")
            return "OK", {
                "score": score,
                "summary": summary,
                "tags": tags,
            }
        except Exception as e:
            print(f"[Parse Warning] {e}")
            continue

    # Heuristic fallback so feed still updates even if free API quota runs out
    fallback = _eval_keyword_fallback(item)
    if fallback:
        print(f"  [Evaluated via Keyword Filter] {str(item.get('title') or '')[:50]}")
        return "OK", fallback
    return "SKIP", None


def save_to_database(record):
    """Save to Firebase Firestore (if configured) AND local JSON feed."""
    if db:
        try:
            db.collection("skills_feed").document(record["id"]).set(record)
            print(f"[Firebase] Saved: {record['title']}")
        except Exception as e:
            print(f"[Firebase Error] {e}")

    feed = []
    if os.path.exists(LOCAL_FEED_FILE):
        try:
            with open(LOCAL_FEED_FILE, "r", encoding="utf-8") as f:
                feed = json.load(f)
        except Exception:
            feed = []

    feed = [item for item in feed if item.get("id") != record["id"]]
    feed.insert(0, record)
    feed = feed[:200]
    with open(LOCAL_FEED_FILE, "w", encoding="utf-8") as f:
        json.dump(feed, f, ensure_ascii=False, indent=2)
    print(f"[Local Feed] Saved: {record['title']}")


def run_scout_cycle():
    seen = load_seen_cache()
    candidates = (
        fetch_github_skills()
        + fetch_reddit_posts()
        + fetch_devto_and_hn()
        + fetch_web_google_mentions()
    )

    new_items = []
    batch_urls = set()
    for c in candidates:
        url = c.get("url")
        if not url:
            continue
        url_hash = hashlib.md5(url.encode("utf-8")).hexdigest()
        if url_hash not in seen and url_hash not in batch_urls:
            batch_urls.add(url_hash)
            new_items.append((url_hash, c))

    print(f"[Scout] Found {len(new_items)} new candidates to evaluate.")
    added_count = 0

    for url_hash, item in new_items:
        status, eval_result = evaluate_with_ai(item)
        seen.add(url_hash)

        if status == "OK" and eval_result and eval_result.get("score", 0) >= 6.0:
            record = {
                "id": url_hash,
                "title": item["title"],
                "platform": item["platform"],
                "author": item.get("author", "Unknown"),
                "url": item["url"],
                "score": eval_result.get("score", 7.0),
                "summary": eval_result.get("summary", ""),
                "tags": eval_result.get("tags", []),
                "created_at": datetime.now(timezone.utc).isoformat(),
            }
            save_to_database(record)
            added_count += 1
        else:
            print(f"[Scout] Skipped low-value/spam item: {item['title']}")

        time.sleep(0.3)

    save_seen_cache(seen)
    print(f"[Scout] Cycle completed. Added {added_count} high-quality skills to feed.")


if __name__ == "__main__":
    run_scout_cycle()
