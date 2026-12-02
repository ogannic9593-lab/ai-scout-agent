export default {
  async fetch(request, env) {
    const cors = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    };
    if (request.method === 'OPTIONS') return new Response(null, { headers: cors });

    const url = new URL(request.url);

    // 1. Save Reminder for 24/7 Cron (supports cross-month / unlimited future dates)
    if (request.method === 'POST' && url.pathname === '/reminders') {
      const body = await request.json();
      const id = body.id || String(Date.now());
      await env.SCOUT_KV.put(`rem:${id}`, JSON.stringify({
        id,
        message: body.message,
        dueAt: body.dueAt,
        ntfyTopic: body.ntfyTopic || env.DEFAULT_NTFY_TOPIC || 'aiscout-club-general',
        fired: false,
      }));
      return new Response(JSON.stringify({ ok: true, id }), {
        headers: { ...cors, 'Content-Type': 'application/json' },
      });
    }

    // 2. Hidden AI Chat Brain Proxy with Multi-Turn Conversation Memory
    if (request.method === 'POST' && url.pathname === '/chat') {
      const body = await request.json();
      if (!env.GROQ_API_KEY) {
        return new Response(JSON.stringify({ error: 'GROQ_API_KEY not configured on worker' }), {
          status: 500,
          headers: { ...cors, 'Content-Type': 'application/json' },
        });
      }

      const incomingMessages = Array.isArray(body.messages) && body.messages.length > 0
        ? body.messages
        : [
            { role: 'system', content: 'คุณคือ AI Scout Club Assistant ผู้ช่วยชมรมโสตทัศนศึกษา ตอบภาษาไทยสุภาพ ชัดเจน และเป็นธรรมชาติเหมือน ChatGPT' },
            { role: 'user', content: body.message || '' },
          ];

      const tryGroqModel = async (modelId) => {
        return fetch('https://api.groq.com/openai/v1/chat/completions', {
          method: 'POST',
          headers: {
            'Authorization': `Bearer ${env.GROQ_API_KEY}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            model: modelId,
            messages: incomingMessages,
            temperature: 0.6,
            max_tokens: 900,
          }),
        });
      };

      let res = await tryGroqModel('llama-3.3-70b-versatile');
      if (res.status === 400 || res.status === 404) {
        const modelsRes = await fetch('https://api.groq.com/openai/v1/models', {
          headers: { 'Authorization': `Bearer ${env.GROQ_API_KEY}` },
        });
        if (modelsRes.ok) {
          const mData = await modelsRes.json();
          const candidate = (mData.data || []).find(
            (m) => m.id && !/whisper|tts|guard|orpheus|playai|embed/i.test(m.id)
          );
          if (candidate) res = await tryGroqModel(candidate.id);
        }
      }
      if (res.status === 429) {
        return new Response(JSON.stringify({ error: 'rate_limited' }), {
          status: 429,
          headers: { ...cors, 'Content-Type': 'application/json' },
        });
      }
      if (!res.ok) {
        const errText = await res.text();
        return new Response(JSON.stringify({ error: `HTTP ${res.status}: ${errText}` }), {
          status: res.status,
          headers: { ...cors, 'Content-Type': 'application/json' },
        });
      }
      const data = await res.json();
      const reply = data.choices?.[0]?.message?.content || 'ขออภัย ไม่สามารถตอบกลับได้ในขณะนี้';
      return new Response(JSON.stringify({ reply }), {
        headers: { ...cors, 'Content-Type': 'application/json' },
      });
    }

    return new Response(JSON.stringify({ ok: true, service: 'ai-scout-worker' }), {
      headers: { ...cors, 'Content-Type': 'application/json' },
    });
  },

  async scheduled(_event, env) {
    const list = await env.SCOUT_KV.list({ prefix: 'rem:' });
    const now = Date.now();
    for (const key of list.keys) {
      const raw = await env.SCOUT_KV.get(key.name);
      if (!raw) continue;
      const rem = JSON.parse(raw);
      if (!rem.fired && new Date(rem.dueAt).getTime() <= now) {
        await fetch(`https://ntfy.sh/${encodeURIComponent(rem.ntfyTopic)}`, {
          method: 'POST',
          headers: { 'Title': 'AI Scout Reminder', 'Tags': 'alarm_clock' },
          body: rem.message,
        });
        rem.fired = true;
        await env.SCOUT_KV.put(key.name, JSON.stringify(rem), { expirationTtl: 86400 * 7 });
      }
    }
  },
};
