# Phase 4: operational boundaries

## Renewal

The durable switch remains `fajr.settings.v1` → `alarmEnabled`. The optional
`fajr.window.end.utc` records the end of the last reconciliation without warnings,
not proof of future delivery. IDs 1001–1007 are exclusively managed by the app.
A normal slide keeps matching instants and recycles free IDs. Exact alarm-clock
slots, not the renewal job, deliver Fajr. The separate ten-minute reminder and
last-resort window-expiry notification retain their own notification IDs.

Android requests a half-day inexact elapsed-time wakeup. It enqueues a bounded
JobScheduler job, also requested on boot after unlock, package replacement,
clock/zone change and exact-access grant. The job runs the normal local Flutter
bootstrap without launching an Activity, or reuses the attached engine. Startup,
resume and ringing transitions independently reconcile. A single shared engine
avoids competing alarm plugin callbacks. Turning the switch off cancels the
wakeup and managed slots; any late job re-reads the saved state. The plugin's
own boot recovery remains installed. OS scheduling is best-effort: force-stop,
power loss, storage failures, restricted battery mode, Doze, revoked access or
an OEM killing jobs may require reopening the app. Never promise exact delivery.

## Geography, attribution and privacy

29 offline catalog entries plus explicit town-name search using Open-Meteo
Geocoding (https://open-meteo.com/en/docs/geocoding-api) based on GeoNames
(https://www.geonames.org/), attribution CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/). The public endpoint is for
noncommercial use subject to https://open-meteo.com/en/terms. Check eligibility
and aggregate quotas before distribution; use a self-hosted or licensed endpoint
for commercial use. One query per explicit submit, two-second client throttle,
32 in-memory queries. The typed name and IP reach the service; GPS coordinates
are not sent to it. Android reverse geocoding may itself use the network.
Up to 30 results before filtering to populated places with recognized IANA zones.
Country and admin filters narrow matches, not an exhaustive worldwide hierarchy.
Language, alternative names and region completeness depend on provider data.
No service is needed after selection. Manual coordinates require zone selection;
GPS proposes the device zone for explicit confirmation, not polygon lookup.
Legacy catalog records match exact coordinates; unmatched legacy GPS/manual
records keep device time until reconfirmed. Saved places do not follow travel.

## Prayer times

Use location civil date, Adhan UTC instants and bundled IANA timezone rules.
The user-selected method survives location changes. Seventh of night at |lat|
>=48°, middle of night otherwise, subject to Adhan method-specific behavior.
Reject unavailable sunrise, invalid/other-day results and adjustments at or after
sunrise. No synthetic polar times. Adjustments are -30…+30 minutes.
`VerifiedCache` accepts trusted, versioned snapshots only from a future verified
adapter. Exact coordinate, IANA zone, civil day, method, expiry and sunrise must
match. No authority or persistent official feed is integrated; production uses
local astronomical estimates. Test fixtures are synthetic, not references.

## Validation still required

Run Flutter analysis/tests and Android release build in CI. On devices, verify
cold start, headless startup, opening UI during a job, reboot, upgrade, denied
and restored exact access, clock/zone changes, offline mode, idle, both dismissals,
reminder delivery, switch-off and more than seven days without reopening. Inspect
`adb shell dumpsys alarm`, `adb shell dumpsys jobscheduler` and history; test the
12-hour trigger separately from job execution. The 35-day simulation tests the
planner, not Android, hardware, permissions dialogs or actual wakeups.
