import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/bank_reading_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> screen(String result) => {
    'bank': 'Simbank',
    'package': 'com.doscredo.simbank',
    'result': result,
    'texts': ['Баланс', '00 000 с'],
    'timestamp': 0,
  };

  test('every reason has its own explanation', () {
    final all = {
      BankReadingCheck.explain('off', []),
      BankReadingCheck.explain('stuck', []),
      BankReadingCheck.explain('on', []),
      for (final r in ['balance', 'receipt', 'hidden', 'empty', 'no_balance', 'other'])
        BankReadingCheck.explain('on', [screen(r)]),
    };
    expect(all, hasLength(9));
    expect(
      BankReadingCheck.explain('on', [screen('other'), screen('balance')]),
      'Баланс Simbank прочитан.',
    );
    expect(BankReadingCheck.report('on', [screen('no_balance')]), contains('| 00 000 с'));
  });

  test('a refused drop can be confirmed by the person', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = FinanceController();
    await controller.loadFromStorage();
    controller.updateScrapedBankBalance('MBank', 50000);

    expect(controller.updateScrapedBankBalance('MBank', 300), isFalse);
    expect(controller.isRefusedAsDrop(300), isTrue);
    expect(controller.updateScrapedBankBalance('MBank', 300, isTrusted: true), isTrue);
    expect(controller.accounts.first.balance, 300);
    expect(controller.isRefusedAsDrop(300), isFalse);
    controller.dispose();
  });
}
