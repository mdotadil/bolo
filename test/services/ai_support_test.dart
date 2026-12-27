import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/services/ai_support.dart';

void main() {
  bool android(int? sdkInt, {bool arm64 = true}) => aiSupportedOn(
      isAndroid: true, isIOS: false, arm64: arm64, sdkInt: sdkInt);

  test('Android needs arm64 and Android 11 or newer', () {
    expect(android(30), isTrue);
    expect(android(29), isFalse);
    expect(android(34, arm64: false), isFalse);
    expect(android(null), isFalse);
  });

  test('iOS is supported, other platforms are not', () {
    bool other({required bool isIOS}) => aiSupportedOn(
        isAndroid: false, isIOS: isIOS, arm64: false, sdkInt: null);
    expect(other(isIOS: true), isTrue);
    expect(other(isIOS: false), isFalse);
  });
}
