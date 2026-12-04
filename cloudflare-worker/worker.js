export default {
  async fetch(request, env) {
    const cors = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    };
    if (request.method === 'OPTIONS') return new Response(null, { headers: cors });

    const url = new URL(request.url);
    const jsonResp = (obj, status = 200) =>
      new Response(JSON.stringify(obj), {
        status,
        headers: { ...cors, 'Content-Type': 'application/json; charset=utf-8' },
      });

    // 1. Save Reminder for 24/7 Cron (supports cross-month / unlimited future dates)
    if (request.method === 'POST' && url.pathname === '/reminders') {
      if (!env.SCOUT_KV) {
        return jsonResp({ ok: false, error: 'SCOUT_KV not bound (reminders remain local)' }, 200);
      }
      let body = {};
      try {
        body = await request.json();
      } catch {
        return jsonResp({ error: 'Invalid JSON body' }, 400);
      }
      if (!body || typeof body !== 'object' || Array.isArray(body)) {
        return jsonResp({ error: 'JSON object body required' }, 400);
      }
      const message = String(body.message || '').trim();
      const dueMs = new Date(body.dueAt || '').getTime();
      if (!message || !Number.isFinite(dueMs)) {
        return jsonResp({ error: 'message and valid ISO dueAt are required' }, 400);
      }
      const id = String(body.id || Date.now());
      await env.SCOUT_KV.put(`rem:${id}`, JSON.stringify({
        id,
        message,
        dueAt: new Date(dueMs).toISOString(),
        ntfyTopic: String(body.ntfyTopic || env.DEFAULT_NTFY_TOPIC || 'aiscout-club-general').trim(),
        fired: false,
      }));
      return jsonResp({ ok: true, id });
    }

    // 2. Club AI Chat Proxy (supports Gemini + Groq + OpenRouter with automatic failover)
    if (request.method === 'POST' && url.pathname === '/chat') {
      let body = {};
      try {
        body = await request.json();
      } catch {
        return jsonResp({ error: 'Invalid JSON body' }, 400);
      }
      if (!body || typeof body !== 'object' || Array.isArray(body)) {
        return jsonResp({ error: 'JSON object body required' }, 400);
      }

      const geminiKeys = shuffleKeys(parseKeys(env.GEMINI_API_KEY));
      const groqKeys = shuffleKeys(parseKeys(env.GROQ_API_KEY));
      const openRouterKeys = shuffleKeys(parseKeys(env.OPENROUTER_API_KEY));

      if (geminiKeys.length === 0 && groqKeys.length === 0 && openRouterKeys.length === 0) {
        return jsonResp({
          error: 'No GEMINI_API_KEY or GROQ_API_KEY configured in Cloudflare Worker Secrets',
        }, 500);
      }

      const incomingMessages = Array.isArray(body.messages) && body.messages.length > 0
        ? body.messages
        : [
            { role: 'system', content: 'คุณคือ AI Scout Club Assistant ผู้ช่วยชมรมโสตทัศนศึกษา ตอบภาษาไทยสุภาพด้วยคำลงท้ายครับ ห้ามแทรกอักษรจีน/ญี่ปุ่น และห้ามสมมติชื่อเมนูหรือคำสั่งที่ไม่มีในข้อมูลโปรแกรม' },
            { role: 'user', content: String(body.message || 'สวัสดี') },
          ];

      const errors = [];

      // Priority A: Google Gemini Free API Keys
      for (const key of geminiKeys) {
        const res = await callGemini(key, incomingMessages);
        if (res.reply) return jsonResp({ reply: res.reply, provider: 'gemini', model: res.model });
        if (res.error) errors.push(`Gemini: ${res.error}`);
      }

      // Priority B: Groq API Keys (with live /models auto-discovery)
      for (const key of groqKeys) {
        const res = await callGroqAuto(key, incomingMessages);
        if (res.reply) return jsonResp({ reply: res.reply, provider: 'groq', model: res.model });
        if (res.error) errors.push(`Groq: ${res.error}`);
      }

      // Priority C: OpenRouter API Keys (optional)
      for (const key of openRouterKeys) {
        const res = await callOpenRouter(key, incomingMessages);
        if (res.reply) return jsonResp({ reply: res.reply, provider: 'openrouter', model: res.model });
        if (res.error) errors.push(`OpenRouter: ${res.error}`);
      }

      const allRateLimited = errors.length > 0 && errors.every((e) => e.includes('429'));
      return jsonResp(
        { error: errors.join(' | ') || 'All AI providers failed' },
        allRateLimited ? 429 : 502
      );
    }

    // 3. Shared Edge-Cached GitHub Tree proxy (prevents 60/hr shared-Wi-Fi IP exhaustion)
    if (request.method === 'GET' && url.pathname === '/github-tree') {
      const repo = String(url.searchParams.get('repo') || '').trim();
      if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo) || repo.includes('..')) {
        return jsonResp({ error: 'Invalid GitHub repo slug (expected owner/repo)' }, 400);
      }
      const cache = typeof caches !== 'undefined' ? caches.default : null;
      const cacheKey = new Request(url.toString(), { method: 'GET' });
      if (cache) {
        const hit = await cache.match(cacheKey);
        if (hit) return hit;
      }
      const ghHeaders = {
        'User-Agent': 'ai-scout-worker/2.4',
        'Accept': 'application/vnd.github+json',
      };
      const ghToken = String(env.GITHUB_TOKEN || env.GH_DISPATCH_TOKEN || '').trim();
      if (ghToken) ghHeaders['Authorization'] = `Bearer ${ghToken}`;

      try {
        const res = await fetch(
          `https://api.github.com/repos/${repo}/git/trees/HEAD?recursive=1`,
          { headers: ghHeaders }
        );
        if (res.ok) {
          const data = await res.json();
          const out = new Response(JSON.stringify(data), {
            status: 200,
            headers: {
              ...cors,
              'Content-Type': 'application/json; charset=utf-8',
              'Cache-Control': 'public, max-age=900',
            },
          });
          if (cache) await cache.put(cacheKey, out.clone());
          return out;
        }
        return jsonResp({ error: `GitHub tree HTTP ${res.status}` }, res.status);
      } catch (e) {
        return jsonResp({ error: String(e) }, 502);
      }
    }

    // 4. Shared Edge-Cached Release check (uses github.com JSON redirect, zero API rate limit)
    if (request.method === 'GET' && url.pathname === '/latest-release') {
      const repo = String(url.searchParams.get('repo') || 'ogannic9593-lab/ai-scout-agent').trim();
      if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo) || repo.includes('..')) {
        return jsonResp({ error: 'Invalid GitHub repo slug' }, 400);
      }
      const cache = typeof caches !== 'undefined' ? caches.default : null;
      const cacheKey = new Request(url.toString(), { method: 'GET' });
      if (cache) {
        const hit = await cache.match(cacheKey);
        if (hit) return hit;
      }
      try {
        const res = await fetch(`https://github.com/${repo}/releases/latest`, {
          headers: { 'Accept': 'application/json', 'User-Agent': 'ai-scout-worker/2.4' },
        });
        if (res.ok) {
          const data = await res.json();
          const tag = String(data?.tag_name || '').trim();
          if (tag) {
            const out = new Response(
              JSON.stringify({
                tag_name: tag,
                html_url: `https://github.com/${repo}/releases/tag/${tag}`,
                windows_zip_url: `https://github.com/${repo}/releases/download/${tag}/ai-scout-agent-windows.zip`,
                windows_setup_url: `https://github.com/${repo}/releases/download/${tag}/ai-scout-agent-setup.exe`,
                android_apk_url: `https://github.com/${repo}/releases/download/${tag}/app-release.apk`,
              }),
              {
                status: 200,
                headers: {
                  ...cors,
                  'Content-Type': 'application/json; charset=utf-8',
                  'Cache-Control': 'public, max-age=300',
                },
              }
            );
            if (cache) await cache.put(cacheKey, out.clone());
            return out;
          }
        }
        return jsonResp({ error: `Release check HTTP ${res.status}` }, res.status === 404 ? 404 : 502);
      } catch (e) {
        return jsonResp({ error: String(e) }, 502);
      }
    }

    // 5. Health check
    return jsonResp({
      ok: true,
      service: 'ai-scout-worker',
      version: '2.4.3',
      geminiConfigured: parseKeys(env.GEMINI_API_KEY).length > 0,
      groqConfigured: parseKeys(env.GROQ_API_KEY).length > 0,
      openRouterConfigured: parseKeys(env.OPENROUTER_API_KEY).length > 0,
      kvConfigured: Boolean(env.SCOUT_KV),
      githubTokenConfigured: Boolean(String(env.GITHUB_TOKEN || env.GH_DISPATCH_TOKEN || '').trim()),
      githubDispatchConfigured: Boolean(String(env.GH_DISPATCH_TOKEN || '').trim()),
    });
  },

  async scheduled(_event, env) {
    await dispatchScoutIfDue(env);

    if (!env.SCOUT_KV) return;
    const list = await env.SCOUT_KV.list({ prefix: 'rem:' });
    const now = Date.now();
    for (const key of list.keys) {
      const raw = await env.SCOUT_KV.get(key.name);
      if (!raw) continue;
      try {
        const rem = JSON.parse(raw);
        if (!rem || !rem.ntfyTopic || !rem.message) continue;
        if (!rem.fired && new Date(rem.dueAt).getTime() <= now) {
          const res = await fetch(`https://ntfy.sh/${encodeURIComponent(rem.ntfyTopic)}`, {
            method: 'POST',
            headers: { 'Title': 'AI Scout Reminder', 'Tags': 'alarm_clock' },
            body: rem.message,
          });
          if (res.ok) {
            rem.fired = true;
            await env.SCOUT_KV.put(key.name, JSON.stringify(rem), { expirationTtl: 86400 * 7 });
          }
        }
      } catch {}
    }
  },
};

async function dispatchScoutIfDue(env) {
  const token = String(env.GH_DISPATCH_TOKEN || '').trim();
  if (!token) return false;

  const nowMs = Date.now();
  const nowDate = new Date(nowMs);
  const cooldownMs = 105 * 60 * 1000;
  const kvKey = 'meta:last_scout_dispatch_ms';

  if (env.SCOUT_KV) {
    try {
      const lastRaw = await env.SCOUT_KV.get(kvKey);
      const lastMs = Number(lastRaw || 0);
      if (Number.isFinite(lastMs) && lastMs > 0 && nowMs - lastMs < cooldownMs) {
        return false;
      }
    } catch {}
  } else {
    if (nowDate.getUTCHours() % 2 !== 0 || nowDate.getUTCMinutes() >= 15) {
      return false;
    }
  }

  const repo = String(env.GH_REPO || 'ogannic9593-lab/ai-scout-agent').trim();
  const workflowFile = String(env.GH_WORKFLOW_FILE || 'scout-24-7.yml').trim();
  const ref = String(env.GH_REF || 'main').trim();
  try {
    const res = await fetch(
      `https://api.github.com/repos/${repo}/actions/workflows/${workflowFile}/dispatches`,
      {
        method: 'POST',
        headers: {
          'User-Agent': 'ai-scout-worker',
          'Authorization': `Bearer ${token}`,
          'Accept': 'application/vnd.github+json',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ ref }),
      }
    );
    if (res.ok) {
      if (env.SCOUT_KV) {
        await env.SCOUT_KV.put(kvKey, String(nowMs), { expirationTtl: 86400 * 7 });
      }
      return true;
    }
  } catch {}
  return false;
}

function parseKeys(raw) {
  if (!raw || typeof raw !== 'string') return [];
  return raw
    .split(/[\s,;]+/)
    .map((k) => k.replace(/['"]/g, '').trim())
    .filter(Boolean);
}

function shuffleKeys(keys) {
  const arr = [...keys];
  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [arr[i], arr[j]] = [arr[j], arr[i]];
  }
  return arr;
}

async function callGemini(apiKey, messages) {
  const sysText = messages
    .filter((m) => m.role === 'system')
    .map((m) => m.content || '')
    .join('\n')
    .trim();

  const contents = messages
    .filter((m) => m.role !== 'system' && String(m.content || '').trim())
    .map((m) => ({
      role: m.role === 'assistant' ? 'model' : 'user',
      parts: [{ text: String(m.content) }],
    }));

  if (contents.length === 0) {
    contents.push({ role: 'user', parts: [{ text: 'สวัสดี' }] });
  }

  let lastErr = '';
  for (const model of ['gemini-2.5-flash', 'gemini-2.0-flash', 'gemini-2.0-flash-lite']) {
    const payload = {
      contents,
      generationConfig: { temperature: 0.35, maxOutputTokens: 1600 },
    };
    if (sysText) {
      payload.systemInstruction = { parts: [{ text: sysText }] };
    }
    const endpoints = [
      {
        url: `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${encodeURIComponent(apiKey)}`,
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': apiKey },
      },
      ...(apiKey.startsWith('AQ.')
        ? [{
            url: `https://aiplatform.googleapis.com/v1/publishers/google/models/${model}:generateContent?key=${encodeURIComponent(apiKey)}`,
            headers: { 'Content-Type': 'application/json' },
          }]
        : []),
    ];

    for (const ep of endpoints) {
      try {
        const res = await fetch(ep.url, {
          method: 'POST',
          headers: ep.headers,
          body: JSON.stringify(payload),
        });
        if (res.ok) {
          const data = await res.json();
          const parts = data?.candidates?.[0]?.content?.parts || [];
          const reply = parts.map((p) => p?.text || '').join('').trim();
          if (reply) return { reply, model };
        }
        const errBody = await res.text();
        lastErr = `HTTP ${res.status} (${model}): ${errBody.slice(0, 120)}`;
        if (res.status === 401 || res.status === 403) return { error: lastErr };
      } catch (e) {
        lastErr = String(e);
      }
    }
  }
  return { error: lastErr || 'Gemini failed' };
}

async function callGroqAuto(apiKey, messages) {
  const rankModel = (id) => {
    const l = id.toLowerCase();
    if (/whisper|tts|guard|orpheus|playai|embed|rerank|moderation/.test(l)) return 999;
    if (l === 'llama-3.3-70b-versatile') return 1;
    if (l.includes('llama-3.3') && l.includes('70b')) return 2;
    if (l.includes('llama-4')) return 3;
    if (l.includes('gpt-oss')) return 4;
    if (l.includes('qwen')) return 5;
    if (l === 'llama-3.1-8b-instant') return 6;
    if (l.includes('llama-3.1') || l.includes('llama3')) return 7;
    return 50;
  };

  const postChat = (model) =>
    fetch('https://api.groq.com/openai/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model,
        messages,
        temperature: 0.35,
        max_tokens: 1600,
      }),
    });

  let candidates = ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'];
  let lastErr = '';

  for (let pass = 0; pass < 2; pass++) {
    let needDiscover = false;
    for (const model of candidates) {
      try {
        const res = await postChat(model);
        if (res.ok) {
          const data = await res.json();
          const reply = data?.choices?.[0]?.message?.content?.trim();
          if (reply) return { reply, model };
        }
        const errBody = await res.text();
        lastErr = `HTTP ${res.status} (${model}): ${errBody.slice(0, 120)}`;
        if (res.status === 401) {
          return { error: lastErr };
        }
        if (res.status === 429 || res.status === 400 || res.status === 404 || res.status === 403) {
          needDiscover = true;
        }
      } catch (e) {
        lastErr = String(e);
      }
    }
    if (!needDiscover || pass === 1) break;
    try {
      const mRes = await fetch('https://api.groq.com/openai/v1/models', {
        headers: { 'Authorization': `Bearer ${apiKey}` },
      });
      if (mRes.ok) {
        const mData = await mRes.json();
        const discovered = (mData.data || [])
          .map((m) => m.id)
          .filter((id) => id && rankModel(id) < 900)
          .sort((a, b) => rankModel(a) - rankModel(b))
          .slice(0, 6);
        if (discovered.length > 0) {
          candidates = discovered;
          continue;
        }
      }
    } catch {}
    break;
  }

  return { error: lastErr || 'Groq failed' };
}

async function callOpenRouter(apiKey, messages) {
  try {
    const res = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model: 'meta-llama/llama-3.3-70b-instruct:free',
        messages,
        temperature: 0.35,
        max_tokens: 1600,
      }),
    });
    if (res.ok) {
      const data = await res.json();
      const reply = data?.choices?.[0]?.message?.content?.trim();
      if (reply) return { reply, model: 'openrouter-free' };
    }
    const errBody = await res.text();
    return { error: `HTTP ${res.status}: ${errBody.slice(0, 120)}` };
  } catch (e) {
    return { error: String(e) };
  }
}
