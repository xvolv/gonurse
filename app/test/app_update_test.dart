import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/features/update/app_update.dart';

void main() {
  test('a release is offered only when it is newer', () {
    expect(isNewer('v1.1.0', '1.0.0'), isTrue);
    expect(isNewer('1.0.1', '1.0.0'), isTrue);
    expect(isNewer('v2.0.0', '1.9.9'), isTrue);
    expect(isNewer('v1.10.0', '1.9.0'), isTrue, reason: 'numbers, not text');
    expect(isNewer('v1.0.0', '1.0.0'), isFalse);
    expect(isNewer('v1.0.0', '1.1.0'), isFalse);
    expect(isNewer('v1.1', '1.1.0'), isFalse);
    expect(isNewer('', '1.0.0'), isFalse);
  });
}
