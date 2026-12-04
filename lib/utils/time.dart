/// Time helpers. Times are stored as zero-padded 24-hour "HH:MM" strings,
/// so plain string comparison orders them correctly.
library;

const List<String> kDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

final RegExp kTimePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

int dayOrder(String day) => kDays.indexOf(day) + 1;

String shortDay(String day) => day.length >= 3 ? day.substring(0, 3) : day;

/// "13:05" -> "1:05 PM"
String fmtTime(String hhmm) {
  final parts = hhmm.split(':');
  final h = int.parse(parts[0]);
  final m = int.parse(parts[1]);
  final h12 = ((h + 11) % 12) + 1;
  return '$h12:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
}

String fmtRange(String start, String end) => '${fmtTime(start)} – ${fmtTime(end)}';

int minutesOf(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

String hhmm(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

String hoursLabel(int minutes) {
  final h = minutes / 60;
  final text = h == h.roundToDouble() ? h.toStringAsFixed(0) : h.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');
  return '$text hr${minutes == 60 ? '' : 's'}';
}

/// Two time ranges on the same day overlap when aStart < bEnd and bStart < aEnd.
/// Back-to-back ranges (08:00-09:00 and 09:00-10:00) do not overlap.
bool timesOverlap(String aStart, String aEnd, String bStart, String bEnd) =>
    aStart.compareTo(bEnd) < 0 && bStart.compareTo(aEnd) < 0;

/// College class periods. Lectures meet in 1.5-hour periods (usually twice a week, MW or TTh);
/// laboratories meet in 3-hour blocks. An instructor's time slots are chosen from the periods
/// that fall inside the instructor's working hours, so times are never typed in.
const List<(String start, String end)> kLecturePeriods = [
  ('07:30', '09:00'),
  ('09:00', '10:30'),
  ('10:30', '12:00'),
  ('12:00', '13:30'),
  ('13:30', '15:00'),
  ('15:00', '16:30'),
  ('16:30', '18:00'),
  ('18:00', '19:30'),
];

const List<(String start, String end)> kLabBlocks = [
  ('07:30', '10:30'),
  ('10:30', '13:30'),
  ('13:30', '16:30'),
  ('16:30', '19:30'),
];

const List<(String start, String end)> kPeriods = [...kLecturePeriods, ...kLabBlocks];

/// The periods of [periods] that fit inside working hours [from]-[to].
List<(String, String)> periodsWithin(String from, String to, [List<(String, String)> periods = kPeriods]) =>
    [for (final p in periods) if (p.$1.compareTo(from) >= 0 && p.$2.compareTo(to) <= 0) p];

/// College day abbreviations: M T W Th F S.
const Map<String, String> kDayCodes = {
  'Monday': 'M',
  'Tuesday': 'T',
  'Wednesday': 'W',
  'Thursday': 'Th',
  'Friday': 'F',
  'Saturday': 'S',
};

/// Common college meeting patterns, for quick selection.
const Map<String, List<String>> kDayPatterns = {
  'MW': ['Monday', 'Wednesday'],
  'TTh': ['Tuesday', 'Thursday'],
  'MWF': ['Monday', 'Wednesday', 'Friday'],
};

/// ["Monday", "Wednesday"] -> "MW"; ["Tuesday", "Thursday"] -> "TTh".
String dayPattern(Iterable<String> days) {
  final set = days.toSet();
  return [for (final d in kDays) if (set.contains(d)) kDayCodes[d]!].join();
}
