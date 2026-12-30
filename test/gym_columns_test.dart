import 'package:flutter_test/flutter_test.dart';
import 'package:fourteen_november/features/gym/data/gym_repository.dart';

void main() {
  test('gym rows retain calendar days and only cache known fields', () {
    final day = GymRepository.day(DateTime(2026, 12, 31, 23));
    expect(day, '2026-12-31');
    final term = {
      'userId': 'u',
      'start': day,
      'end': '2027-01-30',
      'total': 12,
      'weekly': 3,
    };
    expect(
      GymRepository.cacheEntry('term', 'k', 'r', {...term, 'extra': true}),
      {...term, 'id': 'k', 'rowId': 'r', 'type': 'term'},
    );
    expect(
      GymRepository.cacheEntry('log', 'k', 'r', {
        'userId': 'u',
        'date': day,
      })['date'],
      day,
    );
    expect(
      () => GymRepository.cacheEntry('term', 'k', 'r', {...term, 'total': 0}),
      throwsFormatException,
    );
  });
}
