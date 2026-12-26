import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    setUpMagicStarterForTests();
  });

  final DateTime noon = DateTime.utc(2026, 10, 12, 12);

  test('without a resolver a time is shown in the device zone', () {
    expect(MagicStarter.inTimeZone(noon), noon.toLocal());
    expect(MagicStarter.inTimeZone(noon.toLocal()), noon.toLocal());
  });

  test('the resolver is handed the instant in UTC', () {
    final List<DateTime> asked = <DateTime>[];
    MagicStarter.useTimeZone((DateTime at) {
      asked.add(at);

      return at.add(const Duration(hours: 2));
    });

    expect(MagicStarter.inTimeZone(noon), DateTime.utc(2026, 10, 12, 14));
    MagicStarter.inTimeZone(noon.toLocal());

    expect(asked, <DateTime>[noon, noon]);
    expect(asked.every((DateTime at) => at.isUtc), isTrue);
  });

  test('a date without a time of day is not moved', () {
    MagicStarter.useTimeZone(
      (DateTime at) => at.subtract(const Duration(hours: 14)),
    );
    final DateTime date = DateTime.parse('2026-10-12');

    expect(MagicStarter.dateInTimeZone(date), date);
  });

  test('an instant at local midnight is still an instant', () {
    MagicStarter.useTimeZone((DateTime at) => at.add(const Duration(hours: 2)));
    final DateTime midnight = DateTime(2026, 10, 12);

    expect(
      MagicStarter.inTimeZone(midnight),
      midnight.toUtc().add(const Duration(hours: 2)),
    );
    expect(MagicStarter.dateInTimeZone(noon), DateTime.utc(2026, 10, 12, 14));
  });

  test('a reset goes back to the device zone', () {
    MagicStarter.useTimeZone((DateTime at) => at.add(const Duration(hours: 2)));
    MagicStarter.manager.reset();

    expect(MagicStarter.inTimeZone(noon), noon.toLocal());
  });
}
