export async function requestBrowserNotificationPermission() {
  if (!('Notification' in window)) return 'unsupported';
  if (Notification.permission === 'granted') return 'granted';
  return await Notification.requestPermission();
}

export function showBrowserNotification(title, body, url = '') {
  if (!('Notification' in window) || Notification.permission !== 'granted') return;
  try {
    const n = new Notification(title, { body });
    if (url) {
      n.onclick = () => window.open(url, '_blank', 'noopener');
    }
  } catch {
    // Ignore on mobile browsers requiring SW registration
  }
}

function encodeRfc2047(str) {
  const bytes = new TextEncoder().encode(str);
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return `=?UTF-8?B?${btoa(bin)}?=`;
}

export async function sendNtfyNotification({ topic, title, message, atDate = null, clickUrl = '' }) {
  if (!topic) return { ok: false, reason: 'no_topic' };

  const headers = {
    'Title': encodeRfc2047(title),
    'Tags': 'robot,bell',
  };
  if (clickUrl) headers['Click'] = clickUrl;

  if (atDate) {
    const diffSec = Math.round((atDate.getTime() - Date.now()) / 1000);
    if (diffSec >= 15 && diffSec <= 72 * 3600) {
      headers['At'] = String(Math.floor(atDate.getTime() / 1000));
    } else if (diffSec > 72 * 3600) {
      return { ok: false, reason: 'exceeds_3_days' };
    }
  }

  try {
    const res = await fetch(`https://ntfy.sh/${encodeURIComponent(topic.trim())}`, {
      method: 'POST',
      headers,
      body: message,
    });
    return { ok: res.ok };
  } catch (e) {
    return { ok: false, reason: String(e) };
  }
}

export async function syncReminderToCloudflare(workerUrl, payload) {
  if (!workerUrl) return { ok: false };
  try {
    const res = await fetch(`${workerUrl.replace(/\/$/, '')}/reminders`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    return { ok: res.ok };
  } catch {
    return { ok: false };
  }
}
