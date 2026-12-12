import 'package:dwi/dwi.dart';
import 'package:test/test.dart';

void main() {
  test('percentiles are null before any call settles with metrics on', () {
    final metrics = Dwi.metrics();
    expect(metrics.p50CallTime, isNull);
    expect(metrics.p99CallTime, isNull);
  });

  test('p50 and p99 are ordered and bounded by the maximum (ADR-041)', () async {
    await Dwi.configure(const DwiConfig(metrics: true));
    Dwi.registerTask('pct.echo', (Object? input) => input);
    for (var i = 0; i < 5; i++) {
      await Dwi.run<Object?>('pct.echo', i);
    }
    final metrics = Dwi.metrics();
    expect(metrics.p50CallTime, isNotNull);
    expect(metrics.p99CallTime, isNotNull);
    expect(metrics.p50CallTime!, lessThanOrEqualTo(metrics.p99CallTime!));
    expect(metrics.p99CallTime!, lessThanOrEqualTo(metrics.maxCallTime));
  });
}
