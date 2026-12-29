import 'package:finance_management/services/quick_book.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The island is answered by Dart code without the window of the app. Nothing
/// is prepared here on purpose: the dates used to fail in exactly this case.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a transfer to a person is answered with a debt and its date', () async {
    SharedPreferences.setMockInitialValues({});
    final answer = await QuickBook.categoryOf({
      'id': '1',
      'eventId': '1',
      'source': 'iphone',
      'amount': 200,
      'currency': 'KGS',
      'isIncome': false,
      'body': 'Айбек Б.',
      'merchant': 'Айбек Б.',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    expect(answer?['title'], 'Айбек Б.');
    expect(answer?['debt'], isNotNull);
  });
}
