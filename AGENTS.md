# Mandatory Ops rebuild instructions

Before EVERY rebuild (including requests such as Check, Build and Drop), review all other conversations in the APP / life project, particularly every chat whose title begins with an underscore: `_ features`, `_ logo`, `_ name` / `_ title`, and any additional specification chats. Retrieve the latest messages and corrections, not just old summaries. These are the authoritative requirements. Other project chats may also contain applicable updates.

1. Enumerate the current requirements and compare each against the actual repository source. Resolve conflicting requirements using the newest explicit user instruction. Never assume a feature is implemented because a build passed.
2. Implement all outstanding requirements, preserve existing data and installation compatibility, and verify each feature through tests or inspection. Document what was verified and any remaining limitations.
3. If any relevant project conversation, logo asset, configuration, or requirement cannot be accessed or verified, explicitly report the blocker. Do not mark the rebuild as complete or present an incomplete build as satisfying the requirements.
4. Commit to the AG5 GitHub repository. Build Android only; no Windows builds or updates. Run analysis and tests, then produce an APK.
5. Upload the actual APK (not a renamed ZIP) to AG5 Google Drive and verify upload metadata. Provide the link. Clearly distinguish build success from device installation testing and feature verification.

This file records the standing workflow, not a substitute for reading the latest project chats on every rebuild.

6. After verifying the new APK upload to AG5 Google Drive, move older Ops/Life Android APK builds on AG5 Drive to Trash. Keep only the newest verified APK active. Never trash the current APK, unrelated files, signing keys or source code. If cleanup is incomplete, report it.
