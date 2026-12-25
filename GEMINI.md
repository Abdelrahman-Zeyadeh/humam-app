# `humam_app` — Token-Efficient Code Map & Workflow

Use **Graphify** before reading large files or scanning `lib/`.
- **Repository:** `Abdelrahman-Zeyadeh/humam-app` (`repository_id`: `5cb26cb1-3679-4eb8-80a5-7c13cb516845`)
- **Graph lookup workflow:**
  1. `graphify_find` / `query_graph(skeleton: true)` to locate symbols cheaply.
  2. `graphify_file_neighbors` / `graphify_impact` before editing shared providers or services.
  3. `graphify_tests_for` to find relevant tests instead of running the whole suite blindly.
  4. Verify local file contents before editing (the Graphify index reflects the last pushed commit).

## Core Hubs (High Blast Radius)
- `lib/main.dart` — App startup, background init (Firebase, Audio, Adhan notifications, deep links), theme wiring.
- `lib/features/shell/root_shell.dart` — Bottom nav shell, mini audio player, global search, update check, widget sync, cloud sync triggers.
- `lib/core/data/quran/quran_providers.dart` — Central hub for Quran/Tafsir DB & repository (used by `mushaf`, `hifz`, `audio`, `tajweed`, `qiyam`, `story_maker`, `search`).
- `lib/core/data/user/user_providers.dart` — Central hub for User DB, repository, and `*_prefs.dart` (used by `home`, `groups`, `profile`, `auth`, `notifications`).
- `lib/core/data/hadith/hadith_providers.dart` — Central hub for Hadith DB registry & repository (used by `hadith`, `hifz`, `qiyam`, `search`).
- `lib/features/audio/services/app_audio_coordinator.dart` — Coordinates exclusive playback across Quran, Duroos, and Radio.

## Feature Routing (`lib/`)
| Area | Primary Path | Key Files |
|---|---|---|
| Theme & Shared UI | `lib/core/theme/` | `app_colors.dart`, `app_accent_colors.dart`, `app_theme.dart`, `app_card.dart` |
| User DB & Prefs | `lib/core/data/user/` | `user_database.dart`, `user_repository.dart`, `*_prefs.dart`, `backup_service.dart` |
| Quran & Tafsir DB | `lib/core/data/quran/` | `quran_database.dart`, `quran_repository.dart`, `tafsir_edition_registry.dart` |
| Hadith DB | `lib/core/data/hadith/` | `hadith_database.dart`, `hadith_db_registry.dart`, `hadith_repository.dart` |
| Mushaf Reader | `lib/features/mushaf/` | `mushaf_screen.dart`, `mushaf_page_provider.dart`, `mushaf_settings.dart`, `tafsir_reading_screen.dart` |
| Hifz & Recitation | `lib/features/hifz/` | `hifz_center_screen.dart`, `hifz_mushaf_screen.dart`, `quran_recitation_engine.dart` |
| Audio | `lib/features/audio/` | `app_audio_coordinator.dart`, `quran_audio_controller.dart`, `quran_audio_handler.dart` |
| Prayer & Qibla | `lib/features/prayer/` | `prayer_screen.dart`, `prayer_times_service.dart`, `prayer_location_controller.dart`, `qibla_screen.dart` |
| Notifications & Adhan | `lib/features/notifications/` | `adhan_notification_service.dart`, `smart_reminder_sync.dart`, `push_notification_service.dart` |
| Home Dashboard | `lib/features/home/` | `home_screen.dart`, `home_dashboard_data.dart`, `widgets/` |
| Azkar & Tasbih | `lib/features/azkar/` | `azkar_library_screen.dart`, `azkar_repository.dart`, `tasbih_screen.dart` |
| Hadith UI & Dorar | `lib/features/hadith/`, `lib/features/hadith_verification/` | `hadith_books_screen.dart`, `daily_hadith_screen.dart`, `dorar_search_service.dart` |
| Groups & Cloud Sync | `lib/features/groups/`, `lib/features/auth/` | `groups_hub_screen.dart`, `groups_service.dart`, `cloud_sync_service.dart` |
| Duroos / Radio / Qiyam | `lib/features/duroos/`, `radio/`, `qiyam/` | `duroos_audio_providers.dart`, `radio_audio_providers.dart`, `qiyam_screen.dart` |
| Profile / Settings / Search | `lib/features/profile/`, `settings/`, `search/` | `profile_stats_screen.dart`, `settings_screen.dart`, `unified_search_screen.dart` |
| Android Native | `android/app/src/main/kotlin/com/humam/humam_app/` | `MainActivity.kt`, `Adhan*.kt`, `FloatingDhikrService.kt`, `*WidgetProvider.kt` |

## Conventions
- State management: Riverpod providers (`*_providers.dart`).
- Databases: Drift SQLite (`*_database.dart` + generated `*.g.dart`). Do not hand-edit `.g.dart` files.
- Keep edits scoped to the target feature; run targeted `flutter test test/<name>_test.dart` instead of full scans.
