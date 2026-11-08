// Small formatting helpers for workspace screens (no intl dependency).

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];

/// "Nov 6" (adds the year when it differs from now).
String wsShortDate(DateTime d, {DateTime? now}) {
  final local = d.toLocal();
  final ref = now ?? DateTime.now();
  final base = '${_months[local.month - 1]} ${local.day}';
  return local.year == ref.year ? base : '$base, ${local.year}';
}

/// "Friday, November 6".
String wsLongDate(DateTime d) {
  final local = d.toLocal();
  return '${_weekdays[local.weekday - 1]}, ${_monthsLong[local.month - 1]} ${local.day}';
}

/// "9:42 AM", "Yesterday", "3 days ago", or a short date.
String wsRelative(DateTime d, {DateTime? now}) {
  final local = d.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  final today = DateTime(ref.year, ref.month, ref.day);
  final day = DateTime(local.year, local.month, local.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) {
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m ${local.hour < 12 ? 'AM' : 'PM'}';
  }
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '$diff days ago';
  return wsShortDate(local, now: ref);
}

const _leadingTitles = {
  'dr', 'dra', 'engr', 'atty', 'arch', 'prof', //
  'mr', 'mrs', 'ms', 'hon', 'rev', 'fr', 'sr',
};

/// The name to address someone by: their first given name, skipping a
/// leading title ("Dr.", "Engr.", "Atty.") and keeping the Filipino "Ma."
/// (Maria) with the name it abbreviates. "Ma. Kristine Joy dela Cruz" is
/// "Ma. Kristine" — never just "Ma.", which reads as "Mom".
String wsFirstName(String fullName) {
  final parts = fullName
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '';
  var i = 0;
  while (i < parts.length - 1 &&
      _leadingTitles.contains(parts[i].toLowerCase().replaceAll('.', ''))) {
    i++;
  }
  final first = parts[i];
  if (first.toLowerCase() == 'ma.' && i + 1 < parts.length) {
    return '$first ${parts[i + 1]}';
  }
  return first;
}

String wsGreeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

/// "1,250,000" — counts use the same grouping as amounts.
String wsCount(num n) => n.round().toString().replaceAllMapped(
  RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
  (m) => '${m[1]},',
);

/// Groups a bare integer value ("1284" → "1,284"); other text passes through.
String wsDisplayValue(String value) =>
    RegExp(r'^\d{4,}$').hasMatch(value) ? wsCount(int.parse(value)) : value;

/// "₱1,250,000".
String wsPeso(num amount) => '₱${wsCount(amount)}';

String wsPlural(int n, String one, [String? many]) =>
    '${wsCount(n)} ${n == 1 ? one : (many ?? '${one}s')}';
