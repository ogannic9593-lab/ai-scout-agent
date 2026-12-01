import os
import re
import json
import html
import hashlib
import time
from datetime import datetime, timezone
from urllib.parse import urlparse, parse_qs, unquote
import requests
from dotenv import load_dotenv

load_dotenv()

GEMINI_API_KEY = os.environ.get("GEMINI_API_KEY")
FIREBASE_CREDS = os.environ.get("FIREBASE_CREDENTIALS_JSON") or os.environ.get("FIREBASE_CREDENTIALS_PATH")
FIREBASE_PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID")

DATA_DIR = os.path.join(os.path.dirname(__file__), "data")
os.makedirs(DATA_DIR, exist_ok=True)
CACHE_FILE = os.path.join(DATA_DIR, "seen_urls.json")
LOCAL_FEED_FILE = os.path.join(DATA_DIR, "skills_feed.json")

CANDIDATE_MODELS = [
    "gemini-2.5-flash",
    "gemini-2.0-flash",
    "gemini-1.5-flash",
]

genai = None
if GEMINI_API_KEY:
    try:
        import google.generativeai as _genai
        _genai.configure(api_key=GEMINI_API_KEY)
        genai = _genai
        print("[AI] Gemini SDK configured.")
    except Exception as e:
        print(f"[Warning] Failed to configure Gemini SDK: {e}")
else:
    print("[Warning] GEMINI_API_KEY not set. Running in fallback summary mode.")

# Initialize Firebase Firestore if credentials available
db = None
if FIREBASE_CREDS or os.path.exists("serviceAccountKey.json"):
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore

        # Support raw JSON string in env var (common in GitHub Secrets) or file path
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
    """Fetch latest AI community discussions and shared prompts from Reddit."""
    print("[Scout] Searching Reddit for new AI skills & workflows...")
    results = []
    subreddits = ["ClaudeAI", "ChatGPTCoding", "LocalLLaMA"]
    headers = {"User-Agent": "ai-scout-agent/1.0 (by /u/ai_scout_bot)"}

    for sub in subreddits:
        url = f"https://www.reddit.com/r/{sub}/new.json?limit=6"
        try:
            r = requests.get(url, headers=headers, timeout=10)
            if r.status_code == 200:
                data = r.json()
                for child in data.get("data", {}).get("children", []):
                    post = child.get("data", {})
                    title = post.get("title", "")
                    body = post.get("selftext", "")[:400]
                    link = f"https://reddit.com{post.get('permalink')}"
                    results.append({
                        "platform": f"Reddit (r/{sub})",
                        "title": title,
                        "raw_content": body or title,
                        "url": link,
                        "author": post.get("author", "unknown"),
                    })
            else:
                print(f"[Reddit] HTTP {r.status_code} for r/{sub}")
            time.sleep(1)
        except Exception as e:
            print(f"Error fetching Reddit r/{sub}: {e}")
    return results


def fetch_devto_and_hn():
    """Fetch reliable AI agent/skill articles from Dev.to and Hacker News."""
    print("[Scout] Searching Dev.to and Hacker News for AI skills...")
    results = []

    # Dev.to public API
    try:
        r = requests.get("https://dev.to/api/articles?tag=ai&per_page=8", timeout=10)
        if r.status_code == 200:
            for art in r.json():
                results.append({
                    "platform": "Web / Dev.to",
                    "title": art.get("title", "Untitled"),
                    "raw_content": art.get("description", "")[:350],
                    "url": art.get("url"),
                    "author": art.get("user", {}).get("username", "devto"),
                })
    except Exception as e:
        print(f"Error fetching Dev.to: {e}")

    # Hacker News Algolia API
    try:
        hn_url = "https://hn.algolia.com/api/v1/search_by_date?query=claude%20skill%20OR%20agent%20skills&tags=story&hitsPerPage=6"
        r = requests.get(hn_url, timeout=10)
        if r.status_code == 200:
            for hit in r.json().get("hits", []):
                story_url = hit.get("url") or f"https://news.ycombinator.com/item?id={hit.get('objectID')}"
                results.append({
                    "platform": "Web / HN",
                    "title": hit.get("title", "Untitled"),
                    "raw_content": hit.get("story_text") or hit.get("title", ""),
                    "url": story_url,
                    "author": hit.get("author", "hn"),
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


def evaluate_with_ai(item):
    """
    Evaluate an item with Gemini.
    Returns (status, payload) where status is 'OK', 'SKIP', or 'ERROR'.
    """
    if not genai:
        return "OK", {
            "score": 7.5,
            "summary": f"สรุปเบื้องต้น ({item['platform']}): {item['raw_content'][:140]}",
            "tags": ["AI", item["platform"].split(" ")[0]],
        }

    prompt = f"""
คุณเป็น AI ผู้เชี่ยวชาญด้าน AI Agents, Claude Skills และ Prompt Engineering
ช่วยประเมินโพสต์/คลังโค้ดต่อไปนี้:
- หัวข้อ: {item['title']}
- แหล่งที่มา: {item['platform']}
- เนื้อหา: {item['raw_content']}

ตอบกลับเป็น JSON เท่านั้น ตามโครงสร้างนี้:
{{
  "decision": "KEEP" หรือ "SKIP",
  "score": <ตัวเลข 1.0 ถึง 10.0>,
  "summary": "<สรุปเป็นภาษาไทย 2-3 บรรทัด ว่าได้เทคนิคหรือเครื่องมืออะไร และนำไปใช้ทำอะไรได้บ้าง>",
  "tags": ["<แท็กสั้นๆ 2-3 คำ>"]
}}

กติกา:
- เลือก "SKIP" เฉพาะกรณีที่เป็นสแปม ขายคอร์สตรงๆ หรือไม่เกี่ยวกับ AI/เทคโนโลยี/การพัฒนาโปรเจกต์เลย
- เลือก "KEEP" หากมีประโยชน์ในการเรียนรู้ AI, Skill, Workflow, Prompt หรือเครื่องมือพัฒนาซอฟต์แวร์
"""

    last_error = None
    for model_name in CANDIDATE_MODELS:
        try:
            m = genai.GenerativeModel(model_name)
            resp = m.generate_content(
                prompt,
                generation_config={"response_mime_type": "application/json"},
            )
            parsed = _parse_json_object(resp.text)
            decision = str(parsed.get("decision", "KEEP")).upper()
            if decision == "SKIP":
                return "SKIP", None
            return "OK", {
                "score": float(parsed.get("score", 7.0)),
                "summary": str(parsed.get("summary", "")).strip(),
                "tags": [str(t) for t in parsed.get("tags", [])][:5],
            }
        except Exception as e:
            last_error = e
            continue

    print(f"[AI Error] All models failed for '{item['title']}': {last_error}")
    return "ERROR", None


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

    # Deduplicate by id and keep newest items at top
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

        if status == "ERROR":
            # Do NOT mark as seen so it can be retried on next run
            continue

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

        time.sleep(0.5)

    save_seen_cache(seen)
    print(f"[Scout] Cycle completed. Added {added_count} high-quality skills to feed.")


if __name__ == "__main__":
    run_scout_cycle()
