/// Calendrier de L'Arène du Vendredi : chaque vendredi à 20h30, heure de
/// Paris (Europe/Paris, heure d'été/hiver gérée), avec 3 manches puis une
/// Grande Finale.
class FridayArenaSchedule {
  FridayArenaSchedule._();

  static const int startHourParis = 20;
  static const int startMinuteParis = 30;
  static const int eventDurationHours = 3;

  /// Dernier dimanche (à minuit UTC) d'un mois donné.
  static DateTime _lastSundayUtc(int year, int month) {
    final lastDay = DateTime.utc(year, month + 1, 0);
    final daysSinceSunday = lastDay.weekday % 7;
    return DateTime.utc(year, month, lastDay.day - daysSinceSunday);
  }

  /// Décalage horaire de Paris à un instant UTC donné (+1 h hiver, +2 h été).
  static Duration parisOffsetAtUtc(DateTime utc) {
    final u = utc.toUtc();
    final y = u.year;
    // Changements à 01:00 UTC le dernier dimanche de mars / d'octobre.
    final start = _lastSundayUtc(y, 3).add(const Duration(hours: 1));
    final end = _lastSundayUtc(y, 10).add(const Duration(hours: 1));
    final summer = !u.isBefore(start) && u.isBefore(end);
    return Duration(hours: summer ? 2 : 1);
  }

  /// Heure murale de Paris (exprimée dans un DateTime UTC naïf) pour un
  /// instant UTC.
  static DateTime parisWallFromUtc(DateTime utc) {
    final u = utc.toUtc();
    return u.add(parisOffsetAtUtc(u));
  }

  /// Instant UTC correspondant à une heure murale de Paris.
  static DateTime parisWallToUtc(DateTime wall) {
    final y = wall.year;
    final start = _lastSundayUtc(y, 3).add(const Duration(hours: 2));
    final end = _lastSundayUtc(y, 10).add(const Duration(hours: 3));
    final summer = !wall.isBefore(start) && wall.isBefore(end);
    final offset = Duration(hours: summer ? 2 : 1);
    return DateTime.utc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
    ).subtract(offset);
  }

  /// Vendredi (date seule, à minuit) de la semaine ISO contenant [parisWall].
  static DateTime _fridayDate(DateTime parisWall) {
    final day = DateTime.utc(parisWall.year, parisWall.month, parisWall.day);
    final delta = DateTime.friday - day.weekday;
    return day.add(Duration(days: delta));
  }

  /// Début (UTC) du prochain creneau du vendredi 20h30 pour la semaine de
  /// [utc] (peut être déjà passé le vendredi soir ou le week-end).
  static DateTime eventStartUtcForWeek(DateTime utc) {
    final friday = _fridayDate(parisWallFromUtc(utc));
    return parisWallToUtc(
      DateTime.utc(
        friday.year,
        friday.month,
        friday.day,
        startHourParis,
        startMinuteParis,
      ),
    );
  }

  /// Prochain vendredi 20h30 strictement après [nowUtc].
  static DateTime nextEventUtc(DateTime nowUtc) {
    final now = nowUtc.toUtc();
    var candidate = eventStartUtcForWeek(now);
    if (!candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 7));
    }
    return candidate;
  }

  /// Vrai pendant le creneau en direct (vendredi 20h30–23h30, heure de Paris).
  static bool isLive(DateTime nowUtc) {
    final now = nowUtc.toUtc();
    final start = eventStartUtcForWeek(now);
    final end = start.add(const Duration(hours: eventDurationHours));
    return !now.isBefore(start) && now.isBefore(end);
  }

  /// Clé de semaine (date du vendredi, `AAAA-MM-JJ`) — identique à la RPC
  /// SQL `friday_arena_week_key()`.
  static String weekKey(DateTime nowUtc) {
    final friday = _fridayDate(parisWallFromUtc(nowUtc));
    final y = friday.year.toString().padLeft(4, '0');
    final m = friday.month.toString().padLeft(2, '0');
    final d = friday.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Format lisible d'un compte à rebours : « 3 j 04:12:05 » ou « 04:12:05 ».
  static String formatCountdown(Duration remaining) {
    final total = remaining.isNegative ? 0 : remaining.inSeconds;
    final days = total ~/ 86400;
    final hours = (total % 86400) ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final hms =
        '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
    return days > 0 ? '$days j $hms' : hms;
  }
}
