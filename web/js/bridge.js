const BRIDGE_URL = 'http://127.0.0.1:47821';

export async function checkBridgeHealth() {
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 1500);
    const res = await fetch(`${BRIDGE_URL}/health`, { signal: controller.signal });
    clearTimeout(timer);
    if (!res.ok) return { connected: false };
    const data = await res.json();
    return {
      connected: Boolean(data.ok),
      installedCount: data.installedCount || 0,
      globalPaths: data.globalPaths || [],
    };
  } catch {
    return { connected: false };
  }
}

export async function fetchInstalledSkills() {
  try {
    const res = await fetch(`${BRIDGE_URL}/installed`);
    if (!res.ok) return new Set();
    const data = await res.json();
    return new Set((data.skills || []).map((s) => s.toLowerCase()));
  } catch {
    return new Set();
  }
}

export async function installSkillViaBridge(skill) {
  const res = await fetch(`${BRIDGE_URL}/install`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      repoUrl: skill.repo_url || skill.url,
      title: skill.title,
      installCommand: skill.install_command || '',
    }),
  });
  const data = await res.json();
  if (!res.ok || !data.ok) {
    throw new Error(data.error || 'การติดตั้งผ่าน Local Bridge ไม่สำเร็จ');
  }
  return data;
}
