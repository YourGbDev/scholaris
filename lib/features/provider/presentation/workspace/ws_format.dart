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

String wsGreeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

/// "₱1,250,000".
String wsPeso(num amount) {
  final whole = amount.round().toString().replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return '₱$whole';
}

String wsPlural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';
