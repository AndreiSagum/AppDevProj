# Class Scheduling System

A Flutter (Dart) app for college class scheduling, set up for a **BSIT** program: records for subjects (lecture and
lab units), instructors, rooms, block sections (BSIT 1-A, 2-B, ...) and students; schedule assignment with automatic
conflict detection; search and filters; students enlisting in classes from the instructors' schedules (with a unit-load
limit); and printable PDF reports. Data is stored in a Supabase (PostgreSQL) database, shared by every device running the app.

Targets: **Web**, **Android** and **Windows desktop**.

## Requirements

- Flutter SDK 3.47 or newer (`flutter doctor` should show Windows and/or Android as ready)
- Windows: Visual Studio with the "Desktop development with C++" workload, and **Developer Mode turned on**
  (Settings → System → For developers). Flutter needs it to link plugins such as printing. (Web and Android don't need it.)

## Run it

```powershell
flutter pub get
flutter run -d chrome      # or: -d windows, or an Android device
```

When the app finds the database empty, it loads the BSIT **starter data**: 18 1st-semester curriculum subjects, 9
rooms (computer labs, lecture rooms, gym, AVR) and 6 block sections (BSIT 1-A to 4-A). **People are entered by you**:
add your instructors (fixed room and working hours) on the Instructors page and your students on the Students page,
then build each instructor's time slots on Instructor Schedules and assign them to sections on Schedules.
**Dashboard → Data** refreshes, shows which database is used, reloads the starter data, or deletes everything.
(The tests use a fuller demo set with fictional instructors and students: `insertSampleData(withPeople: true)`.)

Other commands:

| Command | What it does |
| --- | --- |
| `flutter test` | Run the tests (data layer, conflict and picking rules, PDF reports, every screen) |
| `flutter analyze` | Static analysis |
| `flutter build windows` | Release build in `build\windows\x64\runner\Release` |
| `flutter run -d <android device>` | Run on an Android phone or emulator |

## Modules

| Module | Where |
| --- | --- |
| Subjects, Instructors, Rooms, Year Levels/Sections, Students — add, edit, delete, view, search | Sidebar → Records |
| Instructors' fixed schedules — each instructor's fixed room, working hours and weekly time slots (subject, day, period) | Instructor Schedules (room and hours: Instructors) |
| Schedules — a block section takes an instructor's available slots (subject, day, time and room come from the slot) | Schedules |
| Conflict detection — instructor, room and section conflicts | Conflicts (also live in the slot and class forms, and highlighted in lists/reports) |
| Search and filter by instructor, room, subject, section, day | Schedules toolbar |
| Students enlist in classes from each instructor's schedule, up to 26 units | Pick Schedule |
| Instructor / Room / Section / Student schedule reports, printable master schedule | Reports (print or save as PDF) |

### How conflicts are detected

Two schedules **overlap** when they are on the same day and `startA < endB` and `startB < endA`
(back-to-back classes such as 8:00–9:00 and 9:00–10:00 do not overlap). An overlap is a:

- **Instructor conflict** if both use the same instructor,
- **Room conflict** if both use the same room,
- **Section conflict** if both are for the same block section (e.g. BSIT 1-A).

Each instructor has a **fixed room** and **fixed working hours** (Instructors page) and a **fixed schedule** of time
slots, set on **Instructor Schedules**. Slot times aren't typed in: you pick one of the college periods (in
`lib/utils/time.dart`) that falls inside the instructor's hours — a **1.5-hour lecture** period (7:30–9:00, 9:00–10:30,
… 6:00–7:30 PM) or a **3-hour laboratory** block (7:30–10:30, 10:30–1:30, 1:30–4:30, 4:30–7:30). Days can be picked one
by one (M T W Th F S) or as a pattern (**MW**, **TTh**, **MWF**), and one slot is added per day. Typically,
lecture-only subjects meet MW or TTh, and subjects with a lab unit meet once for lecture and once for a 3-hour lab.
Hours can't be shortened past an existing slot. A slot that would put the instructor in two places at once
(instructor conflict) or put two instructors in the same room at once (room conflict) is refused, as is moving an
instructor to a room that is busy during their slots. When a class is added on **Schedules**, you choose the section
and the instructor, then tick one or more of the instructor's **available** slots. Day, time and room can't be typed
in: they come from the slot. A slot taken by one section isn't offered to another. The form shows section conflicts as
you choose. Saving one needs **Save anyway**, and every stored conflict is listed on the Conflicts page. Deleting a
subject, instructor, room or section that is still in use is refused.

### How students enlist

Students also choose from the instructors' schedules, never a time or room of their own. A *class* is one subject for
one block section (for example CC 101 with Angela Bautista, BSIT 1-A: M 7:30–9:00 AM lecture and F 7:30–10:30 AM lab,
Room CL 2). On **Pick Schedule** you choose a student and see every instructor's classes, filtered to the student's year
level by default (choose "All year levels" for irregular students). A class can be picked only if the student hasn't
already picked that subject, none of its times overlap a class they already picked, it keeps the student at or under
the **26-unit load** (`kMaxUnitLoad` in `lib/logic/enrollment.dart`), and it isn't full (capacity = the smallest room
the class meets in). If an instructor's schedule later changes so that two picked classes overlap, they are highlighted
on the student's schedule and report.

## Database

[Supabase](https://supabase.com) project `wiyneybkvbmkwrsdcddi` (PostgreSQL), reached through the `supabase`
Dart package. The project URL and **publishable** key are in `lib/config.dart`; to use another project, run
`supabase/schema.sql` in its SQL Editor and pass `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...`.
Never put the secret / service_role key in the app.

Every device running the app shares the same data. Changes made on one device show up on the others within a
few seconds (Supabase Realtime). If the database can't be reached, a red bar with **Retry** appears at the top.

**Security:** the app has no sign-in, so the access policies in `schema.sql` let anyone who has the app (or the
publishable key) read and change the data. Add Supabase Auth and narrow the policies before storing real student
records.

Tables: `subjects` (code, descriptive title, `lec_units`, `lab_units`, `year_level`), `rooms`, `teachers` (the
instructors, with their fixed `room_id` and working hours), `sections` (`program`, `year_level`, `name`, shown as
BSIT 1-A), `teacher_slots` (instructor + subject + `day`, `start_time`, `end_time`), `schedules` (a section taking a
slot; each slot at most once), `students` (with `program` and `year_level`), `enrollments` (student + subject +
instructor + section) and `settings` (college name / semester for report headers). The view `v_schedules` joins one
row per class with every required field: Subject Code, Subject Name, Instructor Name, Room Number, Year Level/Section,
Day, Start Time, End Time.

`schema.sql` upgrades a database made by the earlier (high-school) version in place: it renames `grade_level` to
`year_level` and `units` to `lec_units`, and adds `program`, `lab_units` and the subject `year_level`. To swap the old
records for the BSIT starter data, use **Dashboard → Data → Reload starter data** (this deletes the current records).
A database created before instructors had fixed schedules needs `supabase/reset.sql` (deletes all data) and then
`supabase/schema.sql`; the app reloads the starter data on its next start.

## Project layout

```
lib/main.dart                 Connects to Supabase, loads the starter data into an empty database, starts the app
lib/app.dart                  App shell: theme, sidebar navigation, page routing
lib/config.dart               Supabase project URL and publishable key
lib/data/backend.dart         Storage interface, plus an in-memory version used by the tests
lib/data/supabase_backend.dart  Supabase implementation (REST API + realtime change events)
supabase/schema.sql           Tables, indexes, view, access policies — run once in the SQL Editor
lib/data/entities.dart        Field definitions for the record types (drives validation and forms)
lib/data/models.dart          Data classes
lib/data/repository.dart      All database access: CRUD, search, conflicts, picking, settings
lib/data/seed.dart            Starter data (subjects, rooms, sections) and the demo people used by the tests
lib/logic/conflicts.dart      Conflict detection module (pure Dart)
lib/logic/enrollment.dart     Student picking rules (pure Dart)
lib/reports/                  Report content, PDF layout and preview
lib/ui/                       Screens: dashboard, instructor schedules, schedules + form, conflicts, pick schedule,
                              reports, records
test/                         Unit, PDF and widget tests
```
