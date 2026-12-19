import 'package:intl/intl.dart';

class DateFormatters {
  const DateFormatters._();

  static final DateFormat _shortDate = DateFormat('MMM d, y');
  static final DateFormat _monthDay = DateFormat('MMM d');
  static final DateFormat _isoDate = DateFormat('yyyy-MM-dd');

  static String shortDate(DateTime? date) {
    if (date == null) return 'TBA';
    return _shortDate.format(date.toLocal());
  }

  static String isoDate(DateTime date) => _isoDate.format(date);

  static String relativeTime(DateTime? date) {
    if (date == null) return 'Never';
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return _monthDay.format(date.toLocal());
  }

  static String countdownLabel(DateTime? targetDate) {
    if (targetDate == null) return 'Release window TBA';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final days = target.difference(today).inDays;
    if (days < 0) return 'Released ${shortDate(targetDate)}';
    if (days == 0) return 'Releases today';
    if (days == 1) return '1 day left';
    if (days < 30) return '$days days left';
    final months = (days / 30).floor();
    return '$months mo (${days}d) left';
  }

  static String formatPlaytime(int? minutes) {
    if (minutes == null) return 'Unrecorded';
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    if (rem == 0) return '${hours}h';
    return '${hours}h ${rem}m';
  }

  /// Compact playtime format for tight mobile metric cells (never truncates).
  static String formatPlaytimeCompact(int? minutes) {
    if (minutes == null || minutes <= 0) return '—';
    if (minutes < 60) return '${minutes}m';
    final hours = minutes / 60;
    if (hours >= 10) return '${hours.round()}h';
    final rounded = (hours * 10).round() / 10;
    return rounded % 1 == 0 ? '${rounded.toInt()}h' : '${rounded}h';
  }
}
