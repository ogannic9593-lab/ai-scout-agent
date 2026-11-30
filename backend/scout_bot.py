import os
import json
import hashlib
import time
from datetime import datetime, timezone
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

# Initialize Gemini if key exists
model = None
if GEMINI_API_KEY:
    try:
        import google.generativeai as genai
        genai.configure(api_key=GEMINI_API_KEY)
        # Prefer fast and free Gemini 2.0/1.5 Flash
        try:
            model = genai.GenerativeModel("gemini-2.0-flash")
        except Exception:
            model = genai.GenerativeModel("gemini-1.5-flash")
        print("[AI] Gemini initialized successfully.")
    except Exception as e:
        print(f"[Warning] Failed to initialize Gemini: {e}")

# Initialize Firebase Firestore if credentials available
db = None
if FIREBASE_CREDS or os.path.exists("serviceAccountKey.json"):
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore
        
        cred_path = FIREBASE_CREDS if FIREBASE_CREDS and os.path.exists(FIREBASE_CREDS) else "serviceAccountKey.json"
        if os.path.exists(cred_path):
            cred = credentials.Certificate(cred_path)
            firebase_admin.initialize_app(cred)
            db = firestore.client()
            print("[Firebase] Connected to Firestore.")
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
    """Fetch freshly updated AI skills from GitHub"""
    print("[Scout] Searching GitHub for new AI skills & agent tools...")
    results = []
    queries = [
        "topic:agent-skills",
        "topic:claude-skills",
        "claude-skill in:name,description",
        "agent-skill in:name,description"
    ]
    
    for q in queries:
        url = f"https://api.github.com/search/repositories?q={requests.utils.quote(q)}&sort=updated&order=desc&per_page=6"
        headers = {"User-Agent": "AI-Knowledge-Scout/1.0"}
        try:
            r = requests.get(url, headers=headers, timeout=10)
            if r.status_code == 200:
                data = r.json()
                for item in data.get("items", []):
                    results.append({
                        "platform": "GitHub",
                        "title": item.get("name"),
                        "raw_content": f"{item.get('description', '')} (Stars: {item.get('stargazers_count')}, Language: {item.get('language')})",
                        "url": item.get("html_url"),
                        "author": item.get("owner", {}).get("login", "unknown")
                    })
            time.sleep(1)
        except Exception as e:
            print(f"Error fetching GitHub query '{q}': {e}")
    return results


def fetch_reddit_posts():
    """Fetch latest AI community discussions and shared prompts from Reddit"""
    print("[Scout] Searching Reddit for new AI skills & workflows...")
    results = []
    subreddits = ["ClaudeAI", "ChatGPTCoding", "LocalLLaMA"]
    headers = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AI-Scout-Bot/1.0"}
    
    for sub in subreddits:
        url = f"https://www.reddit.com/r/{sub}/new.json?limit=8"
        try:
            r = requests.get(url, headers=headers, timeout=10)
            if r.status_code == 200:
                data = r.json()
                for child in data.get("data", {}).get("children", []):
                    post = child.get("data", {})
                    # Look for posts tagged with prompt, workflow, guide, or tool
                    title = post.get("title", "")
                    body = post.get("selftext", "")[:400]
                    link = f"https://reddit.com{post.get('permalink')}"
                    results.append({
                        "platform": f"Reddit (r/{sub})",
                        "title": title,
                        "raw_content": body,
                        "url": link,
                        "author": post.get("author", "unknown")
                    })
            time.sleep(1)
        except Exception as e:
            print(f"Error fetching Reddit r/{sub}: {e}")
    return results


def fetch_web_google_mentions():
    """Search for shared AI skills on Facebook, Instagram, and web blogs"""
    print("[Scout] Searching web index for Facebook/IG AI skill shares...")
    results = []
    queries = [
        "site:facebook.com \"แจก skill ai\" OR \"claude skill\" OR \"agent skill\"",
        "site:facebook.com/groups \"prompt ai\" OR \"แจก prompt\"",
        "site:instagram.com \"ai skill\" OR \"claude skill\" OR \"agent skill\""
    ]
    # Use DuckDuckGo HTML endpoint for zero-cost, no-key web search
    headers = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"}
    for q in queries:
        try:
            ddg_url = f"https://html.duckduckgo.com/html/?q={requests.utils.quote(q)}"
            r = requests.post(ddg_url, headers=headers, timeout=10)
            if r.status_code == 200:
                # Basic string parser to extract search results without heavy bs4
                content = r.text
                parts = content.split("class=\"result__snippet\"")
                for p in parts[1:4]:
                    text_chunk = p.split("</a>")[0]
                    clean_text = "".join(c for c in text_chunk if c not in "<>/=\"")[:250]
                    # Generate a reference URL or anchor
                    if "facebook.com" in q:
                        plat = "Facebook"
                        ref_url = "https://www.facebook.com"
                    else:
                        plat = "Instagram"
                        ref_url = "https://www.instagram.com"
                    
                    results.append({
                        "platform": plat,
                        "title": clean_text[:60] + "...",
                        "raw_content": clean_text,
                        "url": ref_url,
                        "author": plat
                    })
            time.sleep(1)
        except Exception as e:
            print(f"Web search warning for '{q}': {e}")
    return results


def evaluate_with_ai(item):
    """Filter noise, grade quality (1-10), and generate Thai summary"""
    if not model:
        # Fallback if no Gemini key provided yet
        return {
            "score": 7.5,
            "summary": f"เนื้อหาเกี่ยวกับ {item['title']}: {item['raw_content'][:100]}...",
            "tags": ["AI", item["platform"]]
        }
    
    prompt = f"""
    คุณเป็น AI ผู้เชี่ยวชาญด้าน AI Agents, Claude Skills, และ Prompt Engineering
    ช่วยประเมินโพสต์/คลังโค้ดต่อไปนี้:
    - หัวข้อ: {item['title']}
    - แหล่งที่มา: {item['platform']}
    - เนื้อหา: {item['raw_content']}
    
    งานของคุณ:
    1. ตรวจสอบว่านี่คือการแบ่งปันความรู้, เทคนิค, ทูล, หรือสกิล AI ที่มีประโยชน์ต่อการพัฒนาโปรเจกต์หรือไม่
    2. ถ้าเป็นเพียงสแปม, ขายคอร์สตรงๆ, ขยะ, หรือเนื้อหาที่ไร้ประโยชน์ ให้ตอบว่า SKIP เพียงคำเดียว
    3. ถ้ามีประโยชน์ ให้ตอบในรูปแบบ JSON เท่านั้น ดังนี้:
    {{
       "score": <ตัวเลขคะแนนคุณค่า 1.0 ถึง 10.0>,
       "summary": "<สรุปใจความสำคัญเป็นภาษาไทย สั้น กระชับ 2-3 บรรทัด ว่าได้เทคนิคอะไร และมีประโยชน์อย่างไร>",
       "tags": ["<แท็กสั้นๆ 2-3 คำ เช่น Claude, Tool, Prompt, Automation>"]
    }}
    """
    try:
        resp = model.generate_content(prompt).text.strip()
        if "SKIP" in resp:
            return None
        # Clean json backticks if any
        if resp.startswith("```"):
            resp = resp.split("\n", 1)[1]
            if resp.endswith("```"):
                resp = resp.rsplit("```", 1)[0]
        parsed = json.loads(resp.strip())
        return parsed
    except Exception as e:
        print(f"Gemini evaluation error for {item['title']}: {e}")
        return None


def save_to_database(record):
    """Save to Firebase Firestore or fallback to local JSON file"""
    if db:
        try:
            doc_id = hashlib.md5(record["url"].encode()).hexdigest()
            db.collection("skills_feed").document(doc_id).set(record)
            print(f"[Firebase] Saved: {record['title']}")
            return
        except Exception as e:
            print(f"[Firebase Error] {e}")

    # Fallback to local skills_feed.json
    feed = []
    if os.path.exists(LOCAL_FEED_FILE):
        try:
            with open(LOCAL_FEED_FILE, "r", encoding="utf-8") as f:
                feed = json.load(f)
        except Exception:
            feed = []
    
    feed.insert(0, record)
    feed = feed[:200]  # keep latest 200 items
    with open(LOCAL_FEED_FILE, "w", encoding="utf-8") as f:
        json.dump(feed, f, ensure_ascii=False, indent=2)
    print(f"[Local Feed] Saved: {record['title']}")


def run_scout_cycle():
    seen = load_seen_cache()
    candidates = fetch_github_skills() + fetch_reddit_posts() + fetch_web_google_mentions()
    
    new_items = []
    for c in candidates:
        url_hash = hashlib.md5(c["url"].encode()).hexdigest()
        if url_hash not in seen:
            new_items.append((url_hash, c))

    print(f"[Scout] Found {len(new_items)} new candidates to evaluate.")
    added_count = 0

    for url_hash, item in new_items:
        seen.add(url_hash)
        eval_result = evaluate_with_ai(item)
        
        if eval_result and eval_result.get("score", 0) >= 6.5:
            record = {
                "id": url_hash,
                "title": item["title"],
                "platform": item["platform"],
                "author": item.get("author", "Unknown"),
                "url": item["url"],
                "score": eval_result.get("score", 7.0),
                "summary": eval_result.get("summary", ""),
                "tags": eval_result.get("tags", []),
                "created_at": datetime.now(timezone.utc).isoformat()
            }
            save_to_database(record)
            added_count += 1
        else:
            print(f"[Scout] Skipped low-value/spam item: {item['title']}")

    save_seen_cache(seen)
    print(f"[Scout] Cycle completed. Added {added_count} high-quality skills to feed.")


if __name__ == "__main__":
    run_scout_cycle()
