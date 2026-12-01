import { CATEGORY_META, parseUserIntent } from './thai-nlu.js';
import { checkBridgeHealth, fetchInstalledSkills, installSkillViaBridge } from './bridge.js';
import {
  requestBrowserNotificationPermission,
  sendNtfyNotification,
  showBrowserNotification,
  syncReminderToCloudflare,
} from './notifications.js';

const STORAGE_KEYS = {
  bookmarks: 'aiscout_bookmarks_v2',
  reminders: 'aiscout_reminders_v2',
  watchRules: 'aiscout_watch_rules_v2',
  notifiedSkills: 'aiscout_notified_skills_v2',
  chatHistory: 'aiscout_chat_v2',
  settings: 'aiscout_settings_v2',
  theme: 'aiscout_theme_v2',
};

const state = {
  skills: [],
  bookmarks: new Set(JSON.parse(localStorage.getItem(STORAGE_KEYS.bookmarks) || '[]')),
  reminders: JSON.parse(localStorage.getItem(STORAGE_KEYS.reminders) || '[]'),
  watchRules: JSON.parse(localStorage.getItem(STORAGE_KEYS.watchRules) || '[]'),
  notifiedSkillIds: new Set(JSON.parse(localStorage.getItem(STORAGE_KEYS.notifiedSkills) || '[]')),
  chatMessages: JSON.parse(localStorage.getItem(STORAGE_KEYS.chatHistory) || '[]'),
  settings: JSON.parse(localStorage.getItem(STORAGE_KEYS.settings) || '{"ntfyTopic":"aiscout-club-general","workerUrl":"","groqKey":""}'),
  activeTab: 'feed',
  category: 'all',
  sort: 'installs_desc',
  search: '',
  installableOnly: false,
  bridge: { connected: false, installed: new Set() },
  unseenAlerts: 0,
};

function escapeHtml(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function formatCompact(num) {
  const n = Number(num || 0);
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(2)}M`;
  if (n >= 1_000) return `${(n / 1_000).toFixed(1)}K`;
  return String(n);
}

function showToast(msg) {
  const el = document.getElementById('toast');
  el.textContent = msg;
  el.classList.remove('hidden');
  clearTimeout(showToast._timer);
  showToast._timer = setTimeout(() => el.classList.add('hidden'), 2800);
}

function saveState() {
  localStorage.setItem(STORAGE_KEYS.bookmarks, JSON.stringify([...state.bookmarks]));
  localStorage.setItem(STORAGE_KEYS.reminders, JSON.stringify(state.reminders));
  localStorage.setItem(STORAGE_KEYS.watchRules, JSON.stringify(state.watchRules));
  localStorage.setItem(STORAGE_KEYS.notifiedSkills, JSON.stringify([...state.notifiedSkillIds]));
  localStorage.setItem(STORAGE_KEYS.chatHistory, JSON.stringify(state.chatMessages.slice(-60)));
  localStorage.setItem(STORAGE_KEYS.settings, JSON.stringify(state.settings));
}

async function copyText(text, label) {
  try {
    await navigator.clipboard.writeText(text);
    showToast(`คัดลอก ${label} เรียบร้อยแล้ว`);
  } catch {
    showToast('คัดลอกไม่สำเร็จ กรุณาเลือกข้อความด้วยตนเอง');
  }
}

function getFilteredSkills(sourceList = state.skills) {
  const q = state.search.trim().toLowerCase();
  const filtered = sourceList.filter((item) => {
    if (state.category !== 'all' && item.category !== state.category) return false;
    if (state.installableOnly && !item.is_installable) return false;
    if (q) {
      const hay = `${item.title} ${item.summary} ${item.author} ${item.category_label} ${(item.tags || []).join(' ')} ${item.install_command || ''}`.toLowerCase();
      if (!hay.includes(q)) return false;
    }
    return true;
  });

  filtered.sort((a, b) => {
    switch (state.sort) {
      case 'installs_desc':
        return (b.installs || 0) - (a.installs || 0) || (b.stars || 0) - (a.stars || 0);
      case 'stars_desc':
        return (b.stars || 0) - (a.stars || 0) || (b.installs || 0) - (a.installs || 0);
      case 'stars_asc':
        return (a.stars || 0) - (b.stars || 0);
      case 'score_desc':
        return (b.score || 0) - (a.score || 0) || (b.installs || 0) - (a.installs || 0);
      case 'newest':
      default:
        return new Date(b.created_at || 0).getTime() - new Date(a.created_at || 0).getTime();
    }
  });
  return filtered;
}

function renderCategories() {
  const rail = document.getElementById('categoryRail');
  const counts = { all: state.skills.length };
  for (const s of state.skills) {
    counts[s.category] = (counts[s.category] || 0) + 1;
  }

  rail.innerHTML = Object.entries(CATEGORY_META)
    .map(([id, meta]) => {
      const active = state.category === id ? 'active' : '';
      return `
        <button class="cat-chip ${active}" data-cat="${id}" type="button">
          <span>${meta.icon}</span>
          <span>${escapeHtml(meta.label)}</span>
          <span class="cat-count">${counts[id] || 0}</span>
        </button>
      `;
    })
    .join('');

  rail.querySelectorAll('.cat-chip').forEach((btn) => {
    btn.addEventListener('click', () => {
      state.category = btn.dataset.cat;
      renderCategories();
      renderFeed();
    });
  });
}

function isSkillInstalledLocally(item) {
  if (!state.bridge.connected) return false;
  const slug = (item.title || '').toLowerCase();
  const cmd = (item.install_command || '').toLowerCase();
  for (const inst of state.bridge.installed) {
    if (slug.includes(inst) || cmd.includes(inst)) return true;
  }
  return false;
}

function createSkillCardHtml(item) {
  const bookmarked = state.bookmarks.has(item.id);
  const installed = isSkillInstalledLocally(item);
  const catMeta = CATEGORY_META[item.category] || { icon: '🤖', label: item.category_label || 'AI' };

  const installActionHtml = item.is_installable
    ? `
      <div class="cmd-preview">${escapeHtml(item.install_command)}</div>
      <div class="btn-row">
        ${
          state.bridge.connected
            ? `<button class="btn btn-install js-bridge-install" data-id="${escapeHtml(item.id)}" type="button">${installed ? '✓ ติดตั้งแล้ว (อัปเดต)' : '⚡ ติดตั้งลงเครื่อง (Global)'}</button>`
            : `<button class="btn btn-primary js-copy-prompt" data-id="${escapeHtml(item.id)}" type="button">📋 คัดลอก Prompt ติดตั้ง</button>`
        }
        <button class="btn js-copy-cmd" data-id="${escapeHtml(item.id)}" type="button">⌘ คัดลอกคำสั่ง</button>
        ${
          state.bridge.connected
            ? `<button class="btn js-copy-prompt" data-id="${escapeHtml(item.id)}" type="button">📋 Prompt</button>`
            : ''
        }
        <button class="btn js-detail" data-id="${escapeHtml(item.id)}" type="button">รายละเอียด</button>
        <a class="btn" href="${escapeHtml(item.url)}" target="_blank" rel="noopener">↗ ต้นทาง</a>
      </div>
    `
    : `
      <div class="btn-row">
        <button class="btn btn-primary js-copy-prompt" data-id="${escapeHtml(item.id)}" type="button">📋 คัดลอก Prompt ถาม AI</button>
        <button class="btn js-detail" data-id="${escapeHtml(item.id)}" type="button">รายละเอียด</button>
        <a class="btn" href="${escapeHtml(item.url)}" target="_blank" rel="noopener">↗ เปิดดูต้นทาง</a>
      </div>
    `;

  return `
    <article class="skill-card">
      <div class="card-head">
        <div class="badge-group">
          <span class="badge badge-cat">${catMeta.icon} ${escapeHtml(item.category_label || catMeta.label)}</span>
          <span class="badge">${escapeHtml(item.platform)}</span>
          ${item.is_official ? '<span class="badge badge-official">✓ Official</span>' : ''}
        </div>
        <button class="icon-btn js-bookmark" data-id="${escapeHtml(item.id)}" type="button" title="บันทึกไว้">
          ${bookmarked ? '🔖' : '📑'}
        </button>
      </div>

      <div>
        <h3 class="card-title">${escapeHtml(item.title)}</h3>
        <div class="card-author">by ${escapeHtml(item.author)}</div>
      </div>

      <div class="stats-strip">
        <span class="stat-item" title="ยอดติดตั้งจริง">👥 <strong>${formatCompact(item.installs)}</strong> ติดตั้ง</span>
        <span class="stat-item" title="ยอดดาว / ไลค์บนแพลตฟอร์ม">⭐ <strong>${formatCompact(item.stars || item.likes)}</strong> ดาว/ไลค์</span>
        <span class="stat-item" title="คะแนนแนะนำ">🎯 <strong>${Number(item.score || 0).toFixed(1)}</strong>/10</span>
      </div>

      <p class="card-desc">${escapeHtml(item.summary)}</p>

      <div class="detail-box">
        <div><strong>วิธีใช้:</strong> ${escapeHtml(item.how_to_use || '-')}</div>
        <div><strong>ประโยชน์:</strong> ${escapeHtml(item.benefits || '-')}</div>
      </div>

      <div class="install-dock">
        ${installActionHtml}
      </div>
    </article>
  `;
}

function bindCardEvents(container) {
  container.querySelectorAll('.js-bookmark').forEach((btn) => {
    btn.addEventListener('click', () => {
      const id = btn.dataset.id;
      if (state.bookmarks.has(id)) state.bookmarks.delete(id);
      else state.bookmarks.add(id);
      saveState();
      updateBadges();
      renderFeed();
      renderBookmarks();
    });
  });

  container.querySelectorAll('.js-copy-cmd').forEach((btn) => {
    btn.addEventListener('click', () => {
      const item = state.skills.find((s) => s.id === btn.dataset.id);
      if (item?.install_command) copyText(item.install_command, 'คำสั่งติดตั้ง');
    });
  });

  container.querySelectorAll('.js-copy-prompt').forEach((btn) => {
    btn.addEventListener('click', () => {
      const item = state.skills.find((s) => s.id === btn.dataset.id);
      if (item?.install_prompt) copyText(item.install_prompt, 'Prompt สำหรับ AI');
    });
  });

  container.querySelectorAll('.js-detail').forEach((btn) => {
    btn.addEventListener('click', () => {
      const item = state.skills.find((s) => s.id === btn.dataset.id);
      if (item) openDetailModal(item);
    });
  });

  container.querySelectorAll('.js-bridge-install').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const item = state.skills.find((s) => s.id === btn.dataset.id);
      if (!item) return;
      btn.disabled = true;
      btn.textContent = 'กำลังติดตั้งลง Global...';
      try {
        const res = await installSkillViaBridge(item);
        showToast(`ติดตั้ง '${item.title}' ลง Global สำเร็จ!`);
        state.bridge.installed = await fetchInstalledSkills();
        renderFeed();
        addChatMessage('bot', `✅ ติดตั้งสกิล <strong>${escapeHtml(item.title)}</strong> ลงโฟลเดอร์ Global ของเครื่องเรียบร้อยแล้ว!<br><small>ตำแหน่ง: ${escapeHtml(res.targetPath || '~/.gemini/config/skills')}</small>`, true);
      } catch (err) {
        showToast(err.message);
        btn.disabled = false;
        btn.textContent = '⚡ ติดตั้งลงเครื่อง (Global)';
      }
    });
  });
}

function renderFeed() {
  const grid = document.getElementById('skillsGrid');
  const list = getFilteredSkills();
  if (!list.length) {
    grid.innerHTML = `
      <div class="panel-card" style="grid-column: 1 / -1; text-align: center; padding: 40px;">
        <strong>ไม่พบสกิลที่ตรงกับตัวกรองนี้</strong>
        <p style="color: var(--text-muted); font-size: 13px;">ลองเปลี่ยนหมวดหมู่หรือล้างคำค้นหาดูครับ</p>
      </div>
    `;
    return;
  }
  grid.innerHTML = list.map(createSkillCardHtml).join('');
  bindCardEvents(grid);
}

function renderBookmarks() {
  const grid = document.getElementById('bookmarksGrid');
  const saved = state.skills.filter((s) => state.bookmarks.has(s.id));
  if (!saved.length) {
    grid.innerHTML = `
      <div class="panel-card" style="grid-column: 1 / -1; text-align: center; padding: 40px;">
        <strong>ยังไม่มีสกิลที่บันทึกไว้</strong>
        <p style="color: var(--text-muted); font-size: 13px;">กดที่ปุ่ม 📑 บนการ์ดสกิลใดก็ได้เพื่อเก็บไว้ใช้งานภายหลัง</p>
      </div>
    `;
    return;
  }
  grid.innerHTML = saved.map(createSkillCardHtml).join('');
  bindCardEvents(grid);
}

function openDetailModal(item) {
  const modal = document.getElementById('detailModal');
  const box = document.getElementById('detailModalContent');
  box.innerHTML = `
    <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:10px; margin-bottom:12px;">
      <div>
        <span class="badge badge-cat">${escapeHtml(item.category_label)}</span>
        <h2 style="margin:6px 0 0 0; font-size:19px;">${escapeHtml(item.title)}</h2>
        <div class="card-author">by ${escapeHtml(item.author)} • ${escapeHtml(item.platform)}</div>
      </div>
      <button id="closeDetailBtn" class="icon-btn" type="button">✕</button>
    </div>

    <div class="stats-strip" style="margin-bottom:14px;">
      <span>👥 ${formatCompact(item.installs)} ติดตั้ง</span>
      <span>⭐ ${formatCompact(item.stars || item.likes)} ดาว/ไลค์</span>
      <span>🎯 คะแนน ${Number(item.score || 0).toFixed(1)}/10</span>
    </div>

    <div class="field-group">
      <label>คำอธิบาย</label>
      <div style="font-size:13.5px;">${escapeHtml(item.summary)}</div>
    </div>

    <div class="field-group">
      <label>วิธีใช้งาน</label>
      <div style="font-size:13.5px;">${escapeHtml(item.how_to_use)}</div>
    </div>

    <div class="field-group">
      <label>ประโยชน์ที่ได้รับ</label>
      <div style="font-size:13.5px;">${escapeHtml(item.benefits)}</div>
    </div>

    <div class="field-group">
      <label>Prompt พร้อมวางให้ AI ติดตั้ง</label>
      <div class="cmd-preview" style="white-space:normal;">${escapeHtml(item.install_prompt)}</div>
    </div>

    <div class="btn-row">
      <button id="modalCopyPrompt" class="btn btn-primary" type="button">📋 คัดลอก Prompt</button>
      ${item.install_command ? `<button id="modalCopyCmd" class="btn" type="button">⌘ คัดลอกคำสั่ง npx</button>` : ''}
      <a class="btn" href="${escapeHtml(item.url)}" target="_blank" rel="noopener">↗ เปิดต้นทาง</a>
    </div>
  `;
  modal.classList.remove('hidden');
  document.getElementById('closeDetailBtn').onclick = () => modal.classList.add('hidden');
  document.getElementById('modalCopyPrompt').onclick = () => copyText(item.install_prompt, 'Prompt');
  const cmdBtn = document.getElementById('modalCopyCmd');
  if (cmdBtn) cmdBtn.onclick = () => copyText(item.install_command, 'คำสั่งติดตั้ง');
}

function addChatMessage(sender, htmlContent, isAlert = false) {
  state.chatMessages.push({
    id: crypto.randomUUID ? crypto.randomUUID() : String(Date.now() + Math.random()),
    sender,
    html: htmlContent,
    isAlert,
    at: new Date().toISOString(),
  });
  if (isAlert && state.activeTab !== 'chat') {
    state.unseenAlerts += 1;
    updateBadges();
  }
  saveState();
  renderChat();
}

function renderChat() {
  const wrap = document.getElementById('chatMessages');
  if (!state.chatMessages.length) {
    state.chatMessages.push({
      id: 'welcome',
      sender: 'bot',
      isAlert: false,
      html: `สวัสดีครับ! ผมคือ <strong>AI Scout Assistant</strong> ประจำชมรมโสตฯ<br>คุณพิมพ์สั่งผมได้ทันทีเลย เช่น:<br>• <em>"วันที่ 2 ธันวา เตือนส่งงานภาษาไทย"</em><br>• <em>"เมื่อเจอ skill หมวดทำเว็บ ดาว 9.0 ขึ้นไป ให้แจ้งเตือนด้วย"</em><br>• <em>"แนะนำสกิลตัดต่อ / โสตฯ ที่คนใช้เยอะสุดหน่อย"</em>`,
    });
  }

  wrap.innerHTML = state.chatMessages
    .map((m) => `<div class="msg ${m.sender === 'user' ? 'msg-user' : 'msg-bot'} ${m.isAlert ? 'msg-alert' : ''}">${m.html}</div>`)
    .join('');

  wrap.querySelectorAll('.js-chat-copy-prompt').forEach((btn) => {
    btn.addEventListener('click', () => {
      const item = state.skills.find((s) => s.id === btn.dataset.id);
      if (item) copyText(item.install_prompt, 'Prompt ติดตั้ง');
    });
  });
  wrap.querySelectorAll('.js-chat-install').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const item = state.skills.find((s) => s.id === btn.dataset.id);
      if (!item) return;
      if (!state.bridge.connected) {
        copyText(item.install_prompt, 'Prompt ติดตั้ง (เนื่องจากยังไม่เปิด PC Bridge)');
        return;
      }
      try {
        await installSkillViaBridge(item);
        showToast(`ติดตั้ง '${item.title}' ลง Global แล้ว!`);
        state.bridge.installed = await fetchInstalledSkills();
        renderFeed();
      } catch (e) {
        showToast(e.message);
      }
    });
  });

  wrap.scrollTop = wrap.scrollHeight;
}

function renderRulesAndReminders() {
  const rulesBox = document.getElementById('watchRulesList');
  if (!state.watchRules.length) {
    rulesBox.innerHTML = `<div style="font-size:12px; color:var(--text-muted);">ยังไม่มีกฎเฝ้าดู — ลองพิมพ์ในแชทว่า "เจอสกิลหมวดทำเว็บ 9.0+ แจ้งเตือน"</div>`;
  } else {
    rulesBox.innerHTML = state.watchRules
      .map(
        (r) => `
      <div class="rule-item">
        <div>
          <strong>${escapeHtml(r.categoryLabel)}</strong> • คะแนน ≥ ${r.minScore}
          ${r.minStars ? `• ดาว ≥ ${r.minStars}` : ''}
        </div>
        <button class="icon-btn js-del-rule" data-id="${escapeHtml(r.id)}" style="width:26px;height:26px;font-size:12px;" type="button">✕</button>
      </div>`
      )
      .join('');
    rulesBox.querySelectorAll('.js-del-rule').forEach((b) => {
      b.addEventListener('click', () => {
        state.watchRules = state.watchRules.filter((x) => x.id !== b.dataset.id);
        saveState();
        renderRulesAndReminders();
      });
    });
  }

  const remBox = document.getElementById('remindersList');
  if (!state.reminders.length) {
    remBox.innerHTML = `<div style="font-size:12px; color:var(--text-muted);">ยังไม่มีนัดแจ้งเตือน — ลองพิมพ์ "วันที่ 2 ธันวา เตือนส่งงานภาษาไทย"</div>`;
  } else {
    remBox.innerHTML = state.reminders
      .map((rem) => {
        const dt = new Date(rem.dueAt);
        const dtStr = dt.toLocaleString('th-TH', { dateStyle: 'medium', timeStyle: 'short' });
        return `
        <div class="rule-item">
          <div>
            <div><strong>${escapeHtml(rem.message)}</strong></div>
            <div style="color:var(--text-muted);">🕒 ${escapeHtml(dtStr)} ${rem.fired ? '✓ แจ้งแล้ว' : ''}</div>
          </div>
          <button class="icon-btn js-del-rem" data-id="${escapeHtml(rem.id)}" style="width:26px;height:26px;font-size:12px;" type="button">✕</button>
        </div>`;
      })
      .join('');
    remBox.querySelectorAll('.js-del-rem').forEach((b) => {
      b.addEventListener('click', () => {
        state.reminders = state.reminders.filter((x) => x.id !== b.dataset.id);
        saveState();
        renderRulesAndReminders();
      });
    });
  }

  document.getElementById('ntfyTopicPreview').textContent = state.settings.ntfyTopic || 'aiscout-club-general';
}

function buildSkillAlertSnippet(item) {
  return `
    <div style="margin-top:8px; padding:10px; background:var(--bg-surface); border:1px solid var(--border-hairline); border-radius:10px;">
      <div><strong>${escapeHtml(item.title)}</strong> <span class="badge badge-cat">${escapeHtml(item.category_label)}</span> (⭐ ${formatCompact(item.stars)} | 🎯 ${item.score})</div>
      <div style="margin-top:4px;"><strong>คำอธิบาย:</strong> ${escapeHtml(item.summary)}</div>
      <div style="margin-top:3px;"><strong>วิธีใช้:</strong> ${escapeHtml(item.how_to_use)}</div>
      <div style="margin-top:3px;"><strong>ประโยชน์:</strong> ${escapeHtml(item.benefits)}</div>
      <div class="btn-row" style="margin-top:8px;">
        <button class="btn btn-install js-chat-install" data-id="${escapeHtml(item.id)}" type="button">${state.bridge.connected ? '⚡ ติดตั้งลง Global' : '📋 คัดลอก Prompt ติดตั้ง'}</button>
        <button class="btn js-chat-copy-prompt" data-id="${escapeHtml(item.id)}" type="button">📋 คัดลอก Prompt</button>
        <a class="btn" href="${escapeHtml(item.url)}" target="_blank" rel="noopener">↗ ต้นทาง</a>
      </div>
    </div>
  `;
}

function evaluateWatchRulesOnFeed() {
  if (!state.watchRules.length || !state.skills.length) return;
  let newHits = 0;

  for (const rule of state.watchRules) {
    const matches = state.skills.filter((s) => {
      if (state.notifiedSkillIds.has(`${rule.id}:${s.id}`)) return false;
      const catOk = rule.category === 'all' || s.category === rule.category;
      const scoreOk = (s.score || 0) >= (rule.minScore || 0);
      const starsOk = (s.stars || 0) >= (rule.minStars || 0);
      return catOk && scoreOk && starsOk;
    });

    for (const m of matches.slice(0, 3)) {
      state.notifiedSkillIds.add(`${rule.id}:${m.id}`);
      newHits += 1;
      addChatMessage(
        'bot',
        `🔔 <strong>พบ Skill ใหม่ตรงเงื่อนไข [${escapeHtml(rule.categoryLabel)} | คะแนน ≥ ${rule.minScore}]!</strong>${buildSkillAlertSnippet(m)}`,
        true
      );
      showBrowserNotification(`พบ Skill ใหม่: ${m.title}`, m.summary, m.url);
    }
  }
  if (newHits > 0) saveState();
}

async function handleChatSubmit(rawText) {
  addChatMessage('user', escapeHtml(rawText));
  const intent = parseUserIntent(rawText);

  if (intent.type === 'reminder') {
    const rem = {
      id: String(Date.now()),
      message: intent.message,
      dueAt: intent.dueAt.toISOString(),
      fired: false,
    };
    state.reminders.push(rem);
    saveState();
    renderRulesAndReminders();

    const dtStr = intent.dueAt.toLocaleString('th-TH', { dateStyle: 'full', timeStyle: 'short' });
    let pushInfo = 'บันทึกแจ้งเตือนในเว็บเบราว์เซอร์แล้ว';

    if (state.settings.workerUrl) {
      const cfRes = await syncReminderToCloudflare(state.settings.workerUrl, {
        ...rem,
        ntfyTopic: state.settings.ntfyTopic,
      });
      if (cfRes.ok) pushInfo = 'ซิงค์ขึ้น Cloudflare 24 ชม. + เตรียมส่งเข้ามือถือผ่าน ntfy แล้ว!';
    } else if (state.settings.ntfyTopic) {
      const ntfyRes = await sendNtfyNotification({
        topic: state.settings.ntfyTopic,
        title: `⏰ แจ้งเตือนจาก AI Scout`,
        message: intent.message,
        atDate: intent.dueAt,
      });
      if (ntfyRes.ok) {
        pushInfo = `ตั้งเวลาส่งเข้ามือถือผ่าน ntfy (${state.settings.ntfyTopic}) เรียบร้อยแล้ว!`;
      } else if (ntfyRes.reason === 'exceeds_3_days') {
        pushInfo = 'บันทึกในแอปแล้ว (หมายเหตุ: วันนัดเกิน 3 วัน หากยังไม่เชื่อม Cloudflare Worker ต้องเปิดแอปหรือตั้งล่วงหน้าไม่เกิน 3 วันสำหรับ ntfy โดยตรง)';
      }
    }

    addChatMessage(
      'bot',
      `⏰ <strong>รับทราบครับ! ตั้งนัดแจ้งเตือนเรียบร้อย</strong><br>📌 เรื่อง: <strong>${escapeHtml(rem.message)}</strong><br>🗓 เวลา: <strong>${escapeHtml(dtStr)}</strong><br>📡 สถานะ: ${escapeHtml(pushInfo)}`
    );
    return;
  }

  if (intent.type === 'watch_rule') {
    const rule = {
      id: String(Date.now()),
      category: intent.category,
      categoryLabel: intent.categoryLabel,
      minScore: intent.minScore,
      minStars: intent.minStars,
    };
    state.watchRules.push(rule);
    saveState();
    renderRulesAndReminders();

    const matchingNow = state.skills
      .filter((s) => (rule.category === 'all' || s.category === rule.category) && (s.score || 0) >= rule.minScore)
      .sort((a, b) => (b.score || 0) - (a.score || 0))
      .slice(0, 2);

    let extraHtml = '';
    if (matchingNow.length) {
      extraHtml = `<br><br>🔎 <strong>ตอนนี้มีสกิลที่ตรงเงื่อนไขอยู่แล้ว ${matchingNow.length} ตัวเด่นๆ:</strong>` + matchingNow.map(buildSkillAlertSnippet).join('');
      for (const m of matchingNow) state.notifiedSkillIds.add(`${rule.id}:${m.id}`);
      saveState();
    }

    addChatMessage(
      'bot',
      `📡 <strong>ตั้งกฎแจ้งเตือนแล้ว!</strong> หมวด: <strong>${escapeHtml(rule.categoryLabel)}</strong> | คะแนน ≥ <strong>${rule.minScore}</strong><br>เมื่อบอท 24 ชม. พบสกิลใหม่ที่เข้าเกณฑ์ จะแจ้งเตือนพร้อมคำอธิบาย วิธีใช้ ประโยชน์ และปุ่มติดตั้งให้ทันทีครับ${extraHtml}`
    );
    return;
  }

  if (intent.type === 'install') {
    const q = intent.query.toLowerCase();
    const match = state.skills.find((s) => s.is_installable && s.title.toLowerCase().includes(q));
    if (!match) {
      addChatMessage('bot', `ไม่พบสกิลชื่อ "${escapeHtml(intent.query)}" ที่ติดตั้งได้ ลองพิมพ์ชื่อสั้นๆ หรือเลือกจากหน้าคลังสกิลนะครับ`);
      return;
    }
    if (state.bridge.connected) {
      try {
        const res = await installSkillViaBridge(match);
        state.bridge.installed = await fetchInstalledSkills();
        renderFeed();
        addChatMessage('bot', `⚡ ติดตั้งสกิล <strong>${escapeHtml(match.title)}</strong> ลงเครื่อง (Global: <code>${escapeHtml(res.targetPath || '~/.gemini/config/skills')}</code>) สำเร็จแล้วครับ!`);
      } catch (e) {
        addChatMessage('bot', `⚠️ ติดตั้งไม่สำเร็จ: ${escapeHtml(e.message)}`);
      }
    } else {
      addChatMessage('bot', `พบสกิล <strong>${escapeHtml(match.title)}</strong> แล้วครับ (ตอนนี้ยังไม่ได้เปิด PC Bridge บนคอม สามารถกดปุ่มคัดลอก Prompt ด้านล่างได้เลย):${buildSkillAlertSnippet(match)}`);
    }
    return;
  }

  if (intent.type === 'search') {
    const matches = state.skills
      .filter((s) => {
        if (intent.category && s.category !== intent.category) return false;
        return true;
      })
      .sort((a, b) => (b.installs || 0) - (a.installs || 0) || (b.stars || 0) - (a.stars || 0))
      .slice(0, 3);

    if (matches.length) {
      addChatMessage(
        'bot',
        `🔎 คัดสกิลยอดนิยมที่ตรงกับคำขอมาให้ ${matches.length} รายการครับ:${matches.map(buildSkillAlertSnippet).join('')}`
      );
      return;
    }
  }

  // Optional live LLM reply if user configured Cloudflare Worker or personal Groq Key
  if (state.settings.workerUrl || state.settings.groqKey) {
    try {
      const endpoint = state.settings.workerUrl
        ? `${state.settings.workerUrl.replace(/\/$/, '')}/chat`
        : 'https://api.groq.com/openai/v1/chat/completions';
      const headers = { 'Content-Type': 'application/json' };
      let payload = {};
      if (state.settings.workerUrl) {
        payload = { message: rawText };
      } else {
        headers['Authorization'] = `Bearer ${state.settings.groqKey}`;
        payload = {
          model: 'llama-3.3-70b-versatile',
          messages: [
            { role: 'system', content: 'คุณคือ AI Scout Assistant ผู้ช่วยชมรมโสตทัศนศึกษา ตอบภาษาไทยกระชับ เข้าใจง่าย' },
            { role: 'user', content: rawText },
          ],
        };
      }
      const res = await fetch(endpoint, { method: 'POST', headers, body: JSON.stringify(payload) });
      if (res.ok) {
        const data = await res.json();
        const reply = data.reply || data.choices?.[0]?.message?.content;
        if (reply) {
          addChatMessage('bot', escapeHtml(reply).replace(/\n/g, '<br>'));
          return;
        }
      }
    } catch {
      // Fall through to built-in response
    }
  }

  addChatMessage(
    'bot',
    `ผมพร้อมช่วย 3 อย่างหลักๆ ครับ:<br>1. <strong>ตั้งเตือนวันเวลา:</strong> พิมพ์เช่น <em>"วันที่ 2 ธันวา เตือนส่งงานภาษาไทย"</em><br>2. <strong>เฝ้าสกิลใหม่:</strong> พิมพ์เช่น <em>"เจอสกิลหมวดทำเว็บ 9.0+ แจ้งเตือน"</em><br>3. <strong>ค้นหา/ติดตั้งสกิล:</strong> พิมพ์เช่น <em>"แนะนำสกิลตัดต่อ"</em> หรือ <em>"ติดตั้ง frontend-design"</em>`
  );
}

function checkDueReminders() {
  const now = Date.now();
  let changed = false;
  for (const rem of state.reminders) {
    if (!rem.fired && new Date(rem.dueAt).getTime() <= now) {
      rem.fired = true;
      changed = true;
      addChatMessage('bot', `⏰ <strong>ถึงเวลานัดแจ้งเตือนแล้ว!</strong><br>📌 ${escapeHtml(rem.message)}`, true);
      showBrowserNotification('⏰ แจ้งเตือนจาก AI Scout', rem.message);
    }
  }
  if (changed) {
    saveState();
    renderRulesAndReminders();
  }
}

function updateBadges() {
  const bm = document.getElementById('bookmarkCount');
  bm.textContent = state.bookmarks.size ? `(${state.bookmarks.size})` : '';
  const ab = document.getElementById('alertBadge');
  ab.textContent = state.unseenAlerts ? `(${state.unseenAlerts})` : '';
}

async function refreshBridgeStatus() {
  const pill = document.getElementById('bridgeStatusBtn');
  const dot = document.getElementById('bridgeDot');
  const txt = document.getElementById('bridgeText');
  const health = await checkBridgeHealth();
  if (health.connected) {
    state.bridge.connected = true;
    state.bridge.installed = await fetchInstalledSkills();
    pill.classList.add('live');
    dot.textContent = '🟢';
    txt.textContent = `PC Bridge (${state.bridge.installed.size} สกิล)`;
  } else {
    state.bridge.connected = false;
    pill.classList.remove('live');
    dot.textContent = '⚪';
    txt.textContent = 'PC Bridge (ปิด)';
  }
  renderFeed();
}

async function loadFeed() {
  const pill = document.getElementById('feedStatusPill');
  try {
    const res = await fetch(`./data/skills_feed.json?t=${Date.now()}`);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    state.skills = Array.isArray(data) ? data : [];
    pill.className = 'status-pill live';
    pill.textContent = `● Live (${state.skills.length})`;
  } catch {
    pill.className = 'status-pill warn';
    pill.textContent = '⚠ Offline';
  }
  renderCategories();
  renderFeed();
  renderBookmarks();
  evaluateWatchRulesOnFeed();
}

function initTheme() {
  const saved = localStorage.getItem(STORAGE_KEYS.theme) || 'light';
  document.documentElement.dataset.theme = saved;
  document.getElementById('themeToggleBtn').textContent = saved === 'dark' ? '☀️' : '🌙';
}

function bindEvents() {
  document.querySelectorAll('.nav-tab').forEach((tab) => {
    tab.addEventListener('click', () => {
      state.activeTab = tab.dataset.tab;
      document.querySelectorAll('.nav-tab').forEach((t) => t.classList.toggle('active', t === tab));
      document.getElementById('tab-feed').classList.toggle('hidden', state.activeTab !== 'feed');
      document.getElementById('tab-chat').classList.toggle('hidden', state.activeTab !== 'chat');
      document.getElementById('tab-bookmarks').classList.toggle('hidden', state.activeTab !== 'bookmarks');
      if (state.activeTab === 'chat') {
        state.unseenAlerts = 0;
        updateBadges();
        renderChat();
      }
    });
  });

  document.getElementById('searchInput').addEventListener('input', (e) => {
    state.search = e.target.value;
    renderFeed();
  });

  document.getElementById('sortSelect').addEventListener('change', (e) => {
    state.sort = e.target.value;
    renderFeed();
  });

  const instBtn = document.getElementById('installableToggle');
  instBtn.addEventListener('click', () => {
    state.installableOnly = !state.installableOnly;
    instBtn.classList.toggle('active', state.installableOnly);
    renderFeed();
  });

  document.getElementById('feedStatusPill').addEventListener('click', loadFeed);
  document.getElementById('bridgeStatusBtn').addEventListener('click', () => {
    refreshBridgeStatus();
    if (!state.bridge.connected) {
      document.getElementById('settingsModal').classList.remove('hidden');
    } else {
      showToast(`เชื่อมต่อ PC Bridge แล้ว (พบ ${state.bridge.installed.size} สกิลในเครื่อง)`);
    }
  });

  document.getElementById('themeToggleBtn').addEventListener('click', () => {
    const next = document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark';
    document.documentElement.dataset.theme = next;
    localStorage.setItem(STORAGE_KEYS.theme, next);
    document.getElementById('themeToggleBtn').textContent = next === 'dark' ? '☀️' : '🌙';
  });

  document.getElementById('openSettingsBtn').addEventListener('click', () => {
    document.getElementById('cfgNtfyTopic').value = state.settings.ntfyTopic || '';
    document.getElementById('cfgWorkerUrl').value = state.settings.workerUrl || '';
    document.getElementById('cfgGroqKey').value = state.settings.groqKey || '';
    document.getElementById('settingsModal').classList.remove('hidden');
  });

  document.getElementById('closeSettingsBtn').addEventListener('click', () => {
    document.getElementById('settingsModal').classList.add('hidden');
  });

  document.getElementById('saveSettingsBtn').addEventListener('click', () => {
    state.settings.ntfyTopic = document.getElementById('cfgNtfyTopic').value.trim() || 'aiscout-club-general';
    state.settings.workerUrl = document.getElementById('cfgWorkerUrl').value.trim();
    state.settings.groqKey = document.getElementById('cfgGroqKey').value.trim();
    saveState();
    renderRulesAndReminders();
    document.getElementById('settingsModal').classList.add('hidden');
    showToast('บันทึกการตั้งค่าแล้ว');
  });

  document.getElementById('chatForm').addEventListener('submit', (e) => {
    e.preventDefault();
    const input = document.getElementById('chatInput');
    const txt = input.value.trim();
    if (!txt) return;
    input.value = '';
    handleChatSubmit(txt);
  });

  document.querySelectorAll('.quick-pill').forEach((btn) => {
    btn.addEventListener('click', () => handleChatSubmit(btn.dataset.prompt));
  });

  document.getElementById('enableNotifBtn').addEventListener('click', async () => {
    const perm = await requestBrowserNotificationPermission();
    showToast(perm === 'granted' ? 'เปิดรับการแจ้งเตือนบนเบราว์เซอร์แล้ว!' : `สถานะแจ้งเตือน: ${perm}`);
  });

  document.getElementById('testNtfyBtn').addEventListener('click', async () => {
    const res = await sendNtfyNotification({
      topic: state.settings.ntfyTopic,
      title: '🔔 ทดสอบแจ้งเตือน AI Scout Club',
      message: 'เชื่อมต่อระบบแจ้งเตือนมือถือและคอมพิวเตอร์สำเร็จแล้ว!',
    });
    showToast(res.ok ? `ส่งเข้าช่อง ntfy (${state.settings.ntfyTopic}) แล้ว!` : 'ส่งไม่สำเร็จ โปรดเช็คอินเทอร์เน็ตหรือชื่อ Topic');
  });

  document.getElementById('detailModal').addEventListener('click', (e) => {
    if (e.target.id === 'detailModal') e.target.classList.add('hidden');
  });
}

if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('./sw.js').catch(() => {});
}

initTheme();
bindEvents();
updateBadges();
renderRulesAndReminders();
renderChat();
loadFeed();
refreshBridgeStatus();
setInterval(checkDueReminders, 30_000);
