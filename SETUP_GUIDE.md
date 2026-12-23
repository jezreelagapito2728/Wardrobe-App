# Porma - Setup Guide

## 1. Direct APK Download (Without App Store)

### Step 1: Build the APK
```bash
flutter build apk --release
```

The APK will be generated at: `build/app/outputs/apk/release/app-release.apk`

### Step 2: Host the APK

Choose one of these hosting options:

#### Option A: GitHub Releases (Recommended - Free)
1. Go to your GitHub repository
2. Click "Releases" → "Create a new release"
3. Upload `app-release.apk` file
4. Get the download URL from the asset
5. Update the URL in `lib/screens/download_page.dart`:
   ```dart
   static const String APK_DOWNLOAD_URL = 'https://github.com/yourusername/closet_mate/releases/download/v1.0.0/app-release.apk';
   ```

#### Option B: Your Web Server
1. Upload APK to your server
2. Update the URL in `lib/screens/download_page.dart`:
   ```dart
   static const String APK_DOWNLOAD_URL = 'https://yourdomain.com/downloads/Porma.apk';
   ```

### Step 3: Test the Download
- Build and run the app
- Go to Settings → Download App
- Scan the QR code or tap "Download APK Directly"
- The APK should start downloading

---

## 2. Local Background Removal

Background removal uses on-device processing. Clothing photos are not sent to an external image service.

---

## 3. Browse Page Transparency Fix

✅ **Already Done!**

The browse page cards now have:
- Transparent background (no grey placeholder)
- Clean minimal design
- Shadow effect for depth
- Only shows image content

---

## 4. Add Item Background Removal

When users add clothing items:
1. They select an image
2. The background is removed locally on the device
3. The image is stored with transparent background

---

## Quick Setup Checklist

- [ ] Build APK: `flutter build apk --release`
- [ ] Choose hosting option (GitHub or web server)
- [ ] Update APK URL in `download_page.dart`
- [ ] Run: `flutter pub get`
- [ ] Test the download page
- [ ] Test image upload with background removal

---

## Troubleshooting

### APK Download Not Working
- Verify URL is correct and accessible
- Check internet connection
- Ensure the APK file exists at the hosted location
- Test URL directly in browser

### Background Removal Not Working
- Try uploading a simpler image with a clear background
- Background removal runs locally and does not require an API key

---

## Additional Resources

- GitHub Releases: https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository
- Flutter url_launcher: https://pub.dev/packages/url_launcher
