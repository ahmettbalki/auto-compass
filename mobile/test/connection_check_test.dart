import 'package:auto_compass/connection_check.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rejectsInvalidResponses', () async {
    expect(acceptsResponse(200, '{"ready":true}'), isTrue);
    for (final body in [
      '',
      'null',
      '{',
      '[]',
      '{}',
      '{"ready":false,"ready":true}',
      '{"ready":true,"ready":false}',
      '{"ready":true,"ready":true}',
      r'{"ready":false,"re\u0061dy":true}',
      '{"ready":false}',
      '{"ready":"true"}',
      '{"ready":true,"x":1}',
    ]) {
      expect(acceptsResponse(200, body), isFalse, reason: body);
    }
    expect(acceptsResponse(503, '{"ready":true}'), isFalse);
    expect(await checkConnection(Uri.parse('http://localhost')), isFalse);
  });
}
