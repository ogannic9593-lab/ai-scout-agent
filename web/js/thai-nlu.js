const THAI_MONTHS = {
  'มกราคม': 0, 'ม.ค.': 0, 'มค': 0,
  'กุมภาพันธ์': 1, 'ก.พ.': 1, 'กพ': 1,
  'มีนาคม': 2, 'มี.ค.': 2, 'มีค': 2,
  'เมษายน': 3, 'เม.ย.': 3, 'เมย': 3,
  'พฤษภาคม': 4, 'พ.ค.': 4, 'พค': 4,
  'มิถุนายน': 5, 'มิ.ย.': 5, 'มิย': 5,
  'กรกฎาคม': 6, 'ก.ค.': 6, 'กค': 6,
  'สิงหาคม': 7, 'ส.ค.': 7, 'สค': 7,
  'กันยายน': 8, 'ก.ย.': 8, 'กย': 8,
  'ตุลาคม': 9, 'ต.ค.': 9, 'ตค': 9,
  'พฤศจิกายน': 10, 'พ.ย.': 10, 'พย': 10,
  'ธันวาคม': 11, 'ธ.ค.': 11, 'ธค': 11, 'ธันวา': 11,
};

export const CATEGORY_META = {
  all: { label: 'ทั้งหมด', icon: '✦' },
  web: { label: 'ทำเว็บ & แอป', icon: '🌐' },
  game: { label: 'ทำเกม', icon: '🎮' },
  '3d': { label: '3D & Blender', icon: '🧊' },
  media: { label: 'ตัดต่อ / โสตฯ / สื่อ', icon: '🎬' },
  concept: { label: 'แนวคิด / วางแผน', icon: '🧠' },
  automation: { label: 'AI & Automation', icon: '🤖' },
};

export function detectCategoryFromText(text) {
  const lower = (text || '').toLowerCase();
  if (/3d|three|blender|shader|โมเดล/.test(lower)) return '3d';
  if (/เกม|game|unity|godot|phaser/.test(lower)) return 'game';
  if (/ตัดต่อ|โสต|วิดีโอ|video|audio|เสียง|สไลด์|slide|ออกแบบ|banner|media|ภาพ|รูป/.test(lower)) return 'media';
  if (/เว็บ|web|frontend|react|next|flutter|แอป|app|ui|ux/.test(lower)) return 'web';
  if (/แนวคิด|วางแผน|brainstorm|grill|ไอเดีย|คิด|สรุป/.test(lower)) return 'concept';
  if (/ai|agent|automation|สกิล|skill|บอท|mcp/.test(lower)) return 'automation';
  return null;
}

export function parseThaiDateTime(text, now = new Date()) {
  const lower = text.toLowerCase();
  let target = new Date(now.getTime());
  let matchedDate = false;

  // Relative minutes / hours / days: "อีก 30 นาที", "อีก 2 ชั่วโมง", "อีก 3 วัน"
  const relMatch = lower.match(/อีก\s*(\d+)\s*(นาที|ชั่วโมง|ชม\.?|วัน)/);
  if (relMatch) {
    const val = parseInt(relMatch[1], 10);
    const unit = relMatch[2];
    if (unit.startsWith('นาที')) target = new Date(now.getTime() + val * 60_000);
    else if (unit.startsWith('ช') || unit.startsWith('ชม')) target = new Date(now.getTime() + val * 3_600_000);
    else target = new Date(now.getTime() + val * 86_400_000);
    return { date: target, matched: true };
  }

  if (lower.includes('พรุ่งนี้')) {
    target.setDate(target.getDate() + 1);
    matchedDate = true;
  } else if (lower.includes('มะรืน')) {
    target.setDate(target.getDate() + 2);
    matchedDate = true;
  } else if (lower.includes('วันนี้')) {
    matchedDate = true;
  } else {
    // Match Thai month: "วันที่ 2 ธันวา" or "2 ธ.ค."
    for (const [mName, mIdx] of Object.entries(THAI_MONTHS)) {
      const rx = new RegExp(`(?:วันที่\\s*)?(\\d{1,2})\\s*${mName.replace('.', '\\.')}`, 'i');
      const m = text.match(rx);
      if (m) {
        const day = parseInt(m[1], 10);
        let year = now.getFullYear();
        const candidate = new Date(year, mIdx, day, 9, 0, 0, 0);
        if (candidate.getTime() < now.getTime() - 86_400_000) {
          year += 1;
        }
        target = new Date(year, mIdx, day, 9, 0, 0, 0);
        matchedDate = true;
        break;
      }
    }

    // Match dd/mm
    if (!matchedDate) {
      const slash = text.match(/(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?/);
      if (slash) {
        const day = parseInt(slash[1], 10);
        const month = parseInt(slash[2], 10) - 1;
        let year = slash[3] ? parseInt(slash[3], 10) : now.getFullYear();
        if (year > 2400) year -= 543; // Buddhist Era -> CE
        if (year < 100) year += 2000;
        target = new Date(year, month, day, 9, 0, 0, 0);
        if (!slash[3] && target.getTime() < now.getTime() - 86_400_000) {
          target.setFullYear(target.getFullYear() + 1);
        }
        matchedDate = true;
      }
    }
  }

  if (!matchedDate) return { date: null, matched: false };

  // Parse explicit time e.g. "09:30", "14.00", "9 โมง", "บ่าย 2"
  const hhmm = text.match(/(\d{1,2})[:.](\d{2})\s*(?:น\.?)?/);
  const thaiHour = text.match(/(?:เวลา\s*)?(\d{1,2})\s*โมง/);
  const afternoon = text.match(/บ่าย\s*(\d{1,2})/);

  if (hhmm) {
    target.setHours(parseInt(hhmm[1], 10), parseInt(hhmm[2], 10), 0, 0);
  } else if (afternoon) {
    let h = parseInt(afternoon[1], 10);
    if (h < 12) h += 12;
    target.setHours(h, 0, 0, 0);
  } else if (thaiHour) {
    let h = parseInt(thaiHour[1], 10);
    if (lower.includes('เย็น') && h < 12) h += 12;
    target.setHours(h, 0, 0, 0);
  } else if (!lower.includes('วันนี้')) {
    target.setHours(9, 0, 0, 0); // Default 09:00 AM
  } else {
    target = new Date(now.getTime() + 60 * 60_000);
  }

  return { date: target, matched: true };
}

export function extractReminderMessage(text) {
  let msg = text
    .replace(/เมื่อถึง|ช่วย|กรุณา|รบกวน|ให้แจ้งเตือนเราว่า|ให้แจ้งเตือนว่า|แจ้งเตือนเราว่า|แจ้งเตือนว่า|เตือนเราว่า|เตือนว่า|ให้เรา|ให้ฉัน/g, ' ')
    .replace(/(?:วันที่\s*)?\d{1,2}\s*(?:มกราคม|กุมภาพันธ์|มีนาคม|เมษายน|พฤษภาคม|มิถุนายน|กรกฎาคม|สิงหาคม|กันยายน|ตุลาคม|พฤศจิกายน|ธันวาคม|ธันวา|[ก-ฮ]{1,3}\.?[ก-ฮ]{0,2}\.?)/g, ' ')
    .replace(/\d{1,2}\/\d{1,2}(?:\/\d{2,4})?/g, ' ')
    .replace(/พรุ่งนี้|มะรืนนี้|มะรืน|วันนี้|อีก\s*\d+\s*(?:นาที|ชั่วโมง|ชม\.?|วัน)/g, ' ')
    .replace(/(?:เวลา\s*)?\d{1,2}[:.]\d{2}\s*(?:น\.?)?/g, ' ')
    .replace(/(?:เวลา\s*)?\d{1,2}\s*โมง(?:เช้า|เย็น)?|บ่าย\s*\d{1,2}/g, ' ')
    .replace(/อะไรแบบนี้|ด้วยนะ|หน่อยนะ|หน่อย|ด้วย/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  return msg || text.trim();
}

export function parseUserIntent(text, now = new Date()) {
  const clean = (text || '').trim();
  const lower = clean.toLowerCase();

  // 1. Watch Rule intent (detect watching skills by category / score / stars)
  const isSkillWatch =
    /(skill|สกิล)/.test(lower) &&
    /(เจอ|แจ้งเตือน|เตือน|เฝ้า|ติดตาม|หมวด|คะแนน|ดาว)/.test(lower) &&
    !lower.startsWith('หา') &&
    !lower.startsWith('แนะนำ') &&
    !lower.startsWith('ติดตั้ง');

  if (isSkillWatch) {
    const category = detectCategoryFromText(clean) || 'all';
    const scoreMatch = clean.match(/(?:คะแนน|ดาว|score)?\s*(\d+(?:\.\d+)?)\s*(?:ขึ้นไป|\+|ดาว)?/i);
    let minScore = 8.0;
    let minStars = 0;
    if (scoreMatch) {
      const val = parseFloat(scoreMatch[1]);
      if (val <= 10) minScore = val;
      else minStars = Math.round(val);
    }
    return {
      type: 'watch_rule',
      category,
      categoryLabel: CATEGORY_META[category]?.label || 'ทั้งหมด',
      minScore,
      minStars,
    };
  }

  // 2. Daily Reminder intent
  const { date, matched } = parseThaiDateTime(clean, now);
  if (matched && /(เตือน|แจ้งเตือน|นัด|ส่งงาน|อย่าลืม|ประชุม|เตือนว่า)/.test(lower)) {
    return {
      type: 'reminder',
      dueAt: date,
      message: extractReminderMessage(clean),
    };
  }

  // 3. Install skill intent
  if (/^(?:ติดตั้ง|install|ลงสกิล)\s+/i.test(clean)) {
    const query = clean.replace(/^(?:ติดตั้ง|install|ลงสกิล)\s+/i, '').trim();
    return { type: 'install', query };
  }

  // 4. Search / recommend skill intent
  if (/(สกิล|skill|แนะนำ|หา|อยากทำ|ช่วยค้น)/.test(lower)) {
    const category = detectCategoryFromText(clean);
    return { type: 'search', query: clean, category };
  }

  return { type: 'chat', text: clean };
}
