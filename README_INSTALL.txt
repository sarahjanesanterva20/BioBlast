BIOBLAST - CLIENT VIDEO REPLACEMENT (SESSIONS 1 TO 8)

WHAT IS INCLUDED
* Eight client-supplied instructional videos, converted to smaller Android-compatible
  H.264/AAC MP4 files (mostly 720p). Session 1 remains at its supplied resolution.
* lib/client_video_explore.dart - real MP4 player replacing scripted 120-second animation.
* install_bioblast_videos.ps1 - integrates with your existing code without replacing
  teacher_dashboard.dart, teacher_login.dart or your student records.

INSTALL IN WINDOWS / ANDROID STUDIO
1. Back up the folder C:\Projects\bioblast first.
2. Extract the CONTENTS of this ZIP directly into C:\Projects\bioblast.
   Expected example: C:\Projects\bioblast\assets\videos\session_1.mp4
   and C:\Projects\bioblast\lib\client_video_explore.dart
3. Open Android Studio Terminal at PS C:\Projects\bioblast>.
4. Type ONLY the command (do NOT type the "PS C:\Projects\bioblast>" prompt):
      powershell -ExecutionPolicy Bypass -File .\install_bioblast_videos.ps1
5. Then run:
      flutter pub get
      flutter analyze
      flutter run
6. Open Student > Learn > Session 1 > complete Learn > Explore > Play video.
   Watch until the end; Continue to Simulate should then unlock.
7. Test every session using an already-unlocked student profile, or test mode
   if explicitly enabled in your local source. Your app normally unlocks sessions
   sequentially.

IMPORTANT NOTES
* This patch does NOT include an APK. Android Studio is needed to rebuild.
* Video durations differ: S1 ~55s; S2 ~122s; S3 ~120s; S4 ~80s;
  S5 ~120s; S6 ~120s; S7 ~120s; S8 ~121s.
* The videos come from the user uploads. Their content is not re-written.
* This patch replaces the Explore video presentation and preserves the existing
  local Student progress data, Simulate flow, and Play screens.
* The Explore review panel now uses the existing per-session question and a
  Reveal answer button. Session 4's original multiple-choice selector is not used.
* Always validate on your own Flutter/Android emulator. This environment does
  not contain a Flutter SDK, so compilation/runtime testing was not possible here.
* The full original uploaded MP4 files remain unchanged; this patch ships
  smaller re-encoded copies, which may have reduced image sharpness.
* If your local gen_ui.dart / hub.dart differ substantially from the uploaded
  BioBlast source archive, the installer will stop with a message. Use the
  backups to restore. Do not delete your original project.
