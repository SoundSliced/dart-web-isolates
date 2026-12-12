import 'package:dwi/dwi.dart';
import 'package:test/test.dart';

void main() {
  test('recommendedMaxWorkers is at least 1 and at most the cap', () {
    final value = Dwi.recommendedMaxWorkers();
    expect(value, greaterThanOrEqualTo(1));
    expect(value, lessThanOrEqualTo(8));
  });

  test('a cap of 1 always gives 1 (ADR-040)', () {
    expect(Dwi.recommendedMaxWorkers(cap: 1), 1);
  });

  test('a cap below 1 is rejected (ADR-040)', () {
    expect(() => Dwi.recommendedMaxWorkers(cap: 0), throwsArgumentError);
  });
}
