import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';

/// The server tags each scene `api` (one model call) or `agent` (a coding
/// agent that could test and revise its page); banners show which.
void main() {
  AiBenchmark parse(Map<String, dynamic> extra) => AiBenchmark.fromJson({
        'id': 'pagoda_demo',
        'kind': 'pagoda',
        'model': 'Demo',
        ...extra,
      });

  test('agent runs are tagged agent', () {
    final b = parse({'harness': 'agent'});
    expect(b.harness, 'agent');
    expect(b.isAgentRun, isTrue);
  });

  test('untagged and unknown tags count as api', () {
    expect(parse({}).harness, 'api');
    expect(parse({'harness': 'api'}).isAgentRun, isFalse);
    expect(parse({'harness': 'robot'}).harness, 'api');
  });
}
