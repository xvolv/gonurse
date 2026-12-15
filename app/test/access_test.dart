import 'package:flutter_test/flutter_test.dart';
import 'package:gonurse/features/access/access.dart';

// Made with `dart run tool/unlock.dart TEST0-00000`; it only unlocks that
// made-up device.
const testCode =
    'nNSjLyQz3It7tLE203AbG1l9G_2DtEV8QZyxZ8XskfZjtd3k7v4-WAJodXYfBrJ8A5XaijZ4cK9IRqSVbdg7Cg';

void main() {
  test('a code from the tool unlocks its device', () async {
    expect(await Access.verify('TEST0-00000', testCode), isTrue);
  });

  test('dashes, spaces and case in the device code do not matter', () async {
    expect(await Access.verify('test0 00000', testCode), isTrue);
  });

  test('the same code does not unlock another device', () async {
    expect(await Access.verify('TEST0-00001', testCode), isFalse);
  });

  test('a changed or junk code is refused', () async {
    final changed = 'A${testCode.substring(1)}';
    expect(await Access.verify('TEST0-00000', changed), isFalse);
    expect(await Access.verify('TEST0-00000', 'hello'), isFalse);
    expect(await Access.verify('TEST0-00000', ''), isFalse);
  });
}
