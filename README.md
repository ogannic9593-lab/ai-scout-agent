# 🚀 AI Scout Agent (24/7 Knowledge Watcher)

ระบบ AI Agent เฝ้าติดตามและสอดแนมการแจก AI Skill, Prompt, และเทคนิคใหม่ๆ ตลอด 24 ชม. แม้คุณจะปิดคอมพิวเตอร์ไปแล้ว พร้อมแอปพลิเคชันสำหรับมือถือ Android และโน้ตบุ๊ก Windows (งบ 0 บาทตลอดชีพ ไม่ต้องผูกบัตรเครดิต)

---

## 📁 โครงสร้างโปรเจกต์ (Clean Layered Architecture)

```text
ai-scout-agent/
├── .github/workflows/
│   ├── scout-24-7.yml         # ระบบตั้งเวลาทำงานอัตโนมัติทุก 2 ชม. บน GitHub Actions
│   └── build-apps.yml         # ระบบคอมไพล์ .apk และ .exe อัตโนมัติบน Cloud
├── backend/                   # สมอง AI หลังบ้าน
│   ├── scout_bot.py           # สคริปต์สอดแนม (GitHub + Reddit + Web/FB/IG) + กรองด้วย Gemini
│   ├── requirements.txt       # ไลบรารี Python
│   └── data/                  # ไฟล์บันทึกข้อมูลและประวัติการสอดแนม
└── app/                       # แอปพลิเคชัน Flutter (Android + Windows)
    ├── pubspec.yaml
    └── lib/
        ├── data/              # Data Layer (Models, Services, Repositories)
        └── ui/                # UI Layer (Responsive Shell, Feed, Bookmarks, Theme)
```

---

## ⚡ เริ่มต้นใช้งานใน 3 สเต็ป

### สเต็ปที่ 1: เตรียมคีย์ฟรี (ไม่ต้องผูกบัตร)
1. **Google Gemini API Key:** ไปที่ [Google AI Studio](https://aistudio.google.com/) กดสร้าง API Key ฟรี
2. **Firebase Project (ตัวเลือก):** ไปที่ [Firebase Console](https://console.firebase.google.com/) สร้างโปรเจกต์ฟรี และเปิดใช้งาน Cloud Firestore

### สเต็ปที่ 2: อัปโหลดขึ้น GitHub Repository
1. นำโฟลเดอร์นี้ไป Push ขึ้น GitHub (แนะนำตั้งเป็น **Private**)
2. ไปที่แท็บ **Settings** ➔ **Secrets and variables** ➔ **Actions**
3. เพิ่ม Secret ดังนี้:
   - `GEMINI_API_KEY`: คีย์จาก Google AI Studio
   - `FIREBASE_PROJECT_ID`: ID โปรเจกต์ Firebase ของคุณ

### สเต็ปที่ 3: รับไฟล์แอปพลิเคชัน (.apk และ .exe)
1. ไปที่แท็บ **Actions** บน GitHub
2. เลือกเวิร์กโฟลว์ **"Build Android APK & Windows App"** แล้วกด **"Run workflow"**
3. ระบบ Cloud ของ GitHub จะคอมไพล์และสร้างไฟล์ติดตั้งให้คุณดาวน์โหลดทันที:
   - 📱 **`ai-scout-agent-android-apk`**: ติดตั้งลงมือถือ Android ได้ทันที
   - 💻 **`ai-scout-agent-windows-zip`**: แตกไฟล์รันบนโน้ตบุ๊ก Windows ได้ทันที
