import 'package:flutter_test/flutter_test.dart';
import 'package:myworkhourstracker/pay_rate_validation.dart';

void main() {
  test('pay rate validation accepts positive rates with two decimals', () {
    expect(payRateValidationErrors('18.50'), isEmpty);
  });

  test('pay rate validation rejects zero, malformed, and non-cent rates', () {
    expect(payRateValidationErrors('0.00'), isNotEmpty);
    expect(payRateValidationErrors('18.5'), isNotEmpty);
    final String enormousRate = '${List<String>.filled(400, '9').join()}.00';
    expect(payRateValidationErrors(enormousRate), isNotEmpty);
    expect(payRateValidationErrors('abc'), hasLength(2));
  });
}
