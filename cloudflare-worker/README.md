# ☁️ วิธีตั้งค่า Cloudflare Worker กลางสำหรับชมรมโสตฯ (3 นาที • งบ 0 บาท)

เมื่อตั้งค่า Worker นี้ 1 ครั้งแล้ว **น้องๆ ในชมรมทุกคนแค่โหลดโปรแกรม AI Scout Club ไปเปิด ก็คุย Chat AI ได้ทันทีเหมือน ChatGPT โดยไม่ต้องสมัครหรือกรอก API Key ในเครื่องตัวเองเลยครับ**

## ขั้นตอนที่ 1: ขอ API Key ฟรี (เลือกอย่างน้อย 1 ค่าย หรือใส่คู่กันก็ได้)
- **Google Gemini Free API Key (แนะนำ):** เข้า https://aistudio.google.com/apikey → กด **Create API key** → คัดลอกคีย์ (`AIza...`) *(ฟรี ไม่ใช้บัตรเครดิต ได้โควต้า ~10–15 ครั้ง/นาที)*
- **Groq Free API Key (สำรอง / คู่กัน):** เข้า https://console.groq.com/keys → สร้างคีย์ (`gsk_...`)

*(เคล็ดลับ: ระบบจะสุ่มลำดับคีย์ให้อัตโนมัติด้วย `shuffleKeys` ทุกรีเควสต์และสลับคีย์สำรองทันทีเมื่อเจอ `429` เพียงใส่หลายคีย์คั่นด้วยเครื่องหมายจุลภาค `,` ใน Secret เดียวกันได้เลย)*

## ขั้นตอนที่ 2: สร้าง Worker ฟรีบน Cloudflare
1. สมัคร/เข้าสู่ระบบที่ https://dash.cloudflare.com (ฟรี ไม่ต้องผูกบัตร)
2. เลือกเมนู **Compute (Workers)** → **Create** → **Create Worker**
3. ตั้งชื่อ Worker (เช่น `ai-scout-club`) → กด **Deploy**
4. กด **Edit code** → ลบโค้ดตัวอย่างออกทั้งหมด แล้ววางโค้ดจากไฟล์ [`worker.js`](./worker.js) → กด **Deploy**

## ขั้นตอนที่ 3: ใส่ API Key เป็นความลับ (Secrets)
1. กลับไปที่หน้าของ Worker → เข้าแท็บ **Settings** → **Variables and Secrets**
2. กด **Add** → เลือก Type เป็น **Secret**:
   - Name: `GEMINI_API_KEY` | Value: วางคีย์ `AIza...` → กด **Deploy**
   - *(ไม่บังคับ)* กด Add อีกอัน: Name: `GROQ_API_KEY` | Value: วางคีย์ `gsk_...` → กด **Deploy**
   - *(ไม่บังคับ)* เพิ่มชั้นสำรองที่ 3 ด้วย `OPENROUTER_API_KEY` (จาก https://openrouter.ai/keys คั่นหลายคีย์ด้วย `,` ได้เหมือนกัน)
   - *(ไม่บังคับ — ขยายเพดาน GitHub เป็น 5,000 ครั้ง/ชม. สำหรับ Wi-Fi โรงเรียน)* ใส่ `GITHUB_TOKEN` (Read-only Public Repositories) เพื่อให้จุดพัก `/github-tree` แคชไฟล์สกิลให้ทั้งชมรมโดยไม่ติดโควตา 60 ครั้ง/ชม.
   - *(ไม่บังคับ — สำหรับแจ้งเตือน ntfy ข้ามเดือนแม้ปิดเครื่อง)* ในหน้า Worker → **Settings → Bindings → Add → KV Namespace** ตั้งชื่อ Variable name ว่า `SCOUT_KV` (หมายเหตุ: ถ้าไม่ได้ผูกไว้ แอปก็ยังบันทึกเตือนในเครื่องและตั้งคิวเข้ามือถือให้อัตโนมัติทันทีที่เปิดแอปภายใน 3 วันก่อนถึงกำหนดครับ)
   - *(ไม่บังคับ — แนะนำสำหรับปลุกบอท 24 ชม. ตรงเวลาเป๊ะทุก 2 ชม.)* ใส่ `GH_DISPATCH_TOKEN` (GitHub PAT ที่มีสิทธิ์ `Actions: Read & Write` บน repo นี้) แล้วไปที่ **Settings → Triggers → Cron Triggers** เพิ่ม `*/15 * * * *` Worker จะช่วยปลุก GitHub Actions `scout-24-7.yml` ให้ตรงเวลาแม้ช่วง GitHub คิวแน่นครับ

## ขั้นตอนที่ 4: ทดสอบและนำไปใช้
1. เปิด URL ของ Worker (เช่น `https://ai-scout-club.<your-name>.workers.dev`) ในเบราว์เซอร์
   - ถ้าขึ้น `{"ok":true,"service":"ai-scout-worker","geminiConfigured":true,...}` แปลว่าพร้อมใช้งาน 100%!
2. ส่ง URL นี้มาให้ผู้พัฒนาฝังเป็นค่าเริ่มต้นในโปรแกรม (หรือลองวางในช่อง **Cloudflare Worker URL** ในหน้า ⚙️ ตั้งค่า ของแอปเพื่อทดสอบก่อนได้เลยครับ!)
