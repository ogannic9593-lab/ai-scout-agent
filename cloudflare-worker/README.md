# ☁️ Optional: Cloudflare Worker (ฟรี 0 บาท ไม่ต้องผูกบัตร)

ไฟล์ในโฟลเดอร์นี้เป็น **ตัวเลือกเสริม** หากคุณต้องการ:
1. ตั้งแจ้งเตือนล่วงหน้า **เกิน 3 วัน / ข้ามเดือน / ข้ามปี** (โดยไม่ต้องเปิดเว็บค้างไว้)
2. ให้น้องๆ ในชมรมคุยกับ Chat AI ได้โดย **ไม่ต้องสมัคร Groq API Key เอง** (ซ่อนคีย์ไว้ใน Worker)

## วิธีเปิดใช้งาน (ใช้เวลา ~3 นาที)
1. สมัครบัญชีฟรีที่ [dash.cloudflare.com](https://dash.cloudflare.com/) (ไม่ต้องใส่บัตรเครดิต)
2. เปิด PowerShell ในโฟลเดอร์นี้แล้วรัน:
   ```bash
   npx wrangler login
   npx wrangler kv namespace create SCOUT_KV
   ```
3. นำ `id` ที่ได้ไปใส่ใน `wrangler.toml` (เอาเครื่องหมาย `#` ออก)
4. ใส่คีย์ Groq ฟรี:
   ```bash
   npx wrangler secret put GROQ_API_KEY
   ```
5. อัปโหลดขึ้น Cloudflare:
   ```bash
   npx wrangler deploy
   ```
6. นำ URL ที่ได้ไปวางในหน้า **⚙️ ตั้งค่า ➔ Cloudflare Worker URL** บน Web App ได้เลย!
