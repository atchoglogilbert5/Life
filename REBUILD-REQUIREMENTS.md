# Rebuild 0.1.4 — specification audit

Sources: retrieved APP / life project context and available _ features, _ name and _ logo summaries. Full raw messages from every project chat were not available; additional undiscovered requirements may remain.

- Ops name: already in manifest and MaterialApp.
- AR / AP navigation labels with full Accounts Receivable / Accounts Payable headings: code updated, widget navigation tests.
- Existing custom navigation icons: retained.
- High-contrast headings: explicit onSurface color and monochrome theme; no decorative header glyph.
- Profile: photo, full name, country, age, birthplace, highest education; read-only UI with database select and private photo access. No edit/upload/save. Live Supabase instance not configured or verified. SQL included; external provisioning required.
- Legal & Compliance: filter within Accounts Payable with relevant matter categories and urgency.
- Existing shift/payment storage and calculation: retained.
- Logo: verified Android xxxhdpi launcher artwork matches the retrieved white loop/black background specification; other sizes not visually inspected.
- Availability: local date ranges, weekday repetition, daily time intervals, free/blocker type, urgency, edit/delete. Automated search integration and reminders not implemented.
- Android only. Existing package ID retained; signing compatibility not independently verified.
