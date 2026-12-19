import 'dart:math';

import 'package:blocade/core/bot_timing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Bots : délais humains, irréguliers, avec hésitations', () {
    final r = Random(42);
    final delays = [
      for (var i = 0; i < 400; i++)
        BotTiming.nextDelay(level: 1, random: r).inMilliseconds,
    ];
    final minDelay = delays.reduce(min);
    final maxDelay = delays.reduce(max);
    final quick = delays.where((d) => d <= 1000).length;
    final hesitation = delays.where((d) => d >= 1800).length;
    final deepPause = delays.where((d) => d >= 3000).length;

    expect(minDelay, greaterThanOrEqualTo(620));
    expect(maxDelay, lessThanOrEqualTo(6050));
    expect(delays.toSet().length, greaterThan(40));
    expect(quick, greaterThan(40), reason: 'des coups rapides naturels');
    expect(hesitation, greaterThan(40), reason: 'des hésitations visibles');
    expect(
      deepPause,
      greaterThan(5),
      reason: 'parfois une vraie prise de temps',
    );
  });

  test('Bots : un niveau plus fort réfléchit un peu plus longtemps', () {
    double average(int level) {
      final r = Random(7);
      var total = 0;
      const count = 1000;
      for (var i = 0; i < count; i++) {
        total += BotTiming.nextDelay(level: level, random: r).inMilliseconds;
      }
      return total / count;
    }

    final easy = average(0);
    final medium = average(1);
    final hard = average(3);
    expect(medium, greaterThan(easy));
    expect(hard, greaterThan(medium));
    expect(easy, greaterThan(450));
  });
}
