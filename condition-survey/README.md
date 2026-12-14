# Condition Survey v0.1.0
Public development preview for Android 8+. Offline inspection records, camera, gallery, dictation and report exports. Generic report layouts based on section-by-section or photographic appendix workflow. No original customer reports, corporate logos or third-party templates are distributed. Not affiliated with or endorsed by those companies. AI is not integrated. Inspectors must review and verify findings. Debug build, not a production release. Camera and export must be tested on a real device.
Build: Java 17, Gradle 8.9, Android SDK 35. Run python3 prepare_templates.py then gradle assembleDebug.

## v0.2 visual AI
Camera/gallery from the survey overview queues images without section selection; original images are kept locally. Configure an authorized HTTPS service using the vision-server in the main branch (see its README). The token is in memory only. High-confidence supported areas and numbered holds are assigned automatically; uncertain areas are held for review. Review technical suggestions before export. Exact original corporate Word templates are not included; existing generic Delta/MS&S layouts remain. This update needs a deployed service and real-device validation.

Build candidate: 0.2.0. Android package unchanged. Do not treat unreviewed AI suggestions as certified findings.
