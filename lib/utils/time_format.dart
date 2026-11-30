String formatClock(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final minute = value.minute.toString().padLeft(2, '0');
  final period = value.hour < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}

String formatStoredTime(String value) {
  final parts = value.trim().split(':');
  if (parts.length != 2) return '—';
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    return '—';
  }
  final date = DateTime(2000, 1, 1, hour, minute);
  return formatClock(date);
}

String formatDateTime(DateTime value) {
  final local = value.toLocal();
  final date = '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  return '$date • ${formatClock(local)}';
}
