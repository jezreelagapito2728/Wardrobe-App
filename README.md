# Porma

Porma is a stylish and user-friendly **digital closet and outfit planner app** built with **Flutter**. It allows users to manage their wardrobe, add clothing items with details, and create outfits from saved clothes. Designed for fashion lovers and everyday users alike!

---

## ✨ Features

- 📸 **Add Items**  
  Upload clothing images from your gallery or camera and fill in details like category, color, brand, size, tags, and date of purchase.

- 🧥 **Organized Wardrobe**  
  View your clothes sorted by category (Tops, Bottoms, Footwear, Accessories).

- 👗 **Outfit Builder**  
  Mix and match items to create your own outfits with visual previews.

- 💾 **On-device storage**
  Wardrobe items, outfits, plans, photos, and profile settings are kept locally on your device.

---

## 🛠 Tech Stack

| Layer         | Technology               |
|---------------|--------------------------|
| Frontend      | Flutter (Dart)           |
| Local Storage | SQLite (`sqflite`)       |
| Image Picker  | `image_picker` plugin    |

Web builds use `sqflite_common_ffi_web`; keep `web/sqlite3.wasm` and
`web/sqflite_sw.js` with the app. Regenerate them after updating that package
with `dart run sqflite_common_ffi_web:setup`.

---

## 📸 Screenshots

> _Add your screenshots here_  
> _Example: Home page, Add Item form, Outfit preview_

---

## 🚀 Getting Started

### Prerequisites

- Flutter SDK (3.x or newer)
- Dart
- Android Studio / VS Code
### Installation

```bash
git clone https://github.com/your-username/closet_mate.git
cd closet_mate
flutter pub get
cp .env.example .env
flutter run
```

### Groq AI chat

Add your Groq key to `.env`:

```dotenv
GROQ_API_KEY=your-groq-api-key
GROQ_MODEL=openai/gpt-oss-20b
GROQ_VISION_MODEL=qwen/qwen3.8-27b
```

The app loads `.env` at startup; restart the app after editing it. The file is
ignored by Git. Item photos are sent to the configured vision model for automatic
labeling. Flutter web includes `.env` in the client bundle, so this local setup
is not safe for a public deployment. Production builds should call Groq through
a server-side proxy instead.
