import UIKit
import XCTest

@testable import Runner

final class BankTextTests: XCTestCase {

  private func lines(_ rows: [(String, Double)]) -> [TextLine] {
    rows.map { TextLine(text: $0.0, height: $0.1) }
  }

  func testReceipt() {
    let reading = BankText.read(
      lines([
        ("МВАNК", 0.02), ("Оплата прошла успешно", 0.02), ("1 250,50 сом", 0.05),
        ("Получатель Народный", 0.015), ("Дата 25.12.2026 14:32", 0.015),
        ("Комиссия 0,00 сом", 0.015), ("Списано с •• 4521", 0.015),
      ]))
    XCTAssertEqual(reading.kind, .payment)
    XCTAssertEqual(reading.sum?.amount, 1250.5)
    XCTAssertEqual(reading.merchant, "Народный")
    XCTAssertEqual(reading.digits, "4521")
    XCTAssertEqual(reading.bank, "MBank")
    XCTAssertFalse(reading.isIncome)
  }

  func testMainScreenIsABalanceAndNotAnOffer() {
    let reading = BankText.read(
      lines([
        ("Кредит до 500 000 сом", 0.03), ("43 315,99 с", 0.04), ("Globus", 0.015),
        ("-650 с", 0.015), ("Главная", 0.01), ("Платежи", 0.01), ("История", 0.01),
      ]))
    XCTAssertEqual(reading.kind, .balance)
    XCTAssertEqual(reading.sum?.amount, 43315.99)
    XCTAssertNil(reading.bank)
  }

  func testAReceiptOverTheTabsIsNotABalance() {
    let reading = BankText.read(
      lines([
        ("Перевод отправлен", 0.02), ("−500 с", 0.05), ("Кому", 0.015), ("Айбек А.", 0.015),
        ("Комиссия", 0.015), ("0 с", 0.015), ("Главная", 0.01), ("Платежи", 0.01),
      ]))
    XCTAssertEqual(reading.kind, .payment)
    XCTAssertEqual(reading.sum?.amount, 500)
    XCTAssertEqual(reading.merchant, "Айбек А.")
    XCTAssertFalse(reading.isIncome)
  }

  func testAFormAndAFailureAreNotRecorded() {
    for word in ["Подтвердить", "Ошибка, перевод не выполнен"] {
      let reading = BankText.read(lines([("Перевод", 0.02), ("500 сом", 0.05), (word, 0.02)]))
      XCTAssertEqual(reading.kind, .unclear, word)
      XCTAssertEqual(reading.candidates, [500])
    }
  }

  func testMessages() {
    let paid = BankText.readMessage("Оплата 125 KGS. Кафе Фаиза. Баланс 4 469,20 KGS")
    XCTAssertEqual(paid.kind, .payment)
    XCTAssertEqual(paid.sum?.amount, 125)
    let got = BankText.readMessage("Вам перевели 1 500 сом от Айбек А.")
    XCTAssertEqual(got.sum?.amount, 1500)
    XCTAssertTrue(got.isIncome)
    XCTAssertNotEqual(BankText.readMessage("Код 4821 для входа. Никому не говорите").kind, .payment)
    XCTAssertNotEqual(BankText.readMessage("Возьмите кредит до 300 000 сом").kind, .payment)
  }

  func testAmountsOfWallet() {
    XCTAssertEqual(BankText.sums(in: "KGS 1,250.50").first?.amount, 1250.5)
    XCTAssertEqual(BankText.sums(in: "1\u{00A0}250,50\u{00A0}сом").first?.amount, 1250.5)
    XCTAssertEqual(BankText.sums(in: "$12.99").first?.currency, "USD")
    XCTAssertEqual(BankText.bareSum("650")?.amount, 650)
    XCTAssertTrue(BankText.sums(in: "+996 555 123 456 сом").isEmpty)
  }

  func testUndo() {
    PendingRecords.clearPayments()
    PendingRecords.addPayment(["id": "a", "amount": 5.0])
    XCTAssertTrue(PendingRecords.paymentsJson().contains("\"a\""))
    XCTAssertTrue(PendingRecords.removePayment(id: "a"))
    XCTAssertFalse(PendingRecords.removePayment(id: "a"))
    XCTAssertEqual(PendingRecords.paymentsJson(), "[]")
  }

  /// The whole way: letters drawn on a picture, read by the phone.
  @available(iOS 15.0, *)
  func testAPictureOfAReceipt() throws {
    for isDark in [false, true] {
      let data = picture(isDark: isDark)
      let found = try ScreenReader.lines(in: data)
      let reading = BankText.read(found)
      XCTAssertEqual(reading.kind, .payment, reading.text)
      XCTAssertEqual(reading.sum?.amount, 1250.5, reading.text)
      XCTAssertEqual(reading.merchant, "Народный", reading.text)
    }
  }

  private func picture(isDark: Bool) -> Data {
    let size = CGSize(width: 390, height: 600)
    let ink: UIColor = isDark ? .white : .black
    return UIGraphicsImageRenderer(size: size).pngData { context in
      (isDark ? UIColor(white: 0.08, alpha: 1) : .white).setFill()
      context.fill(CGRect(origin: .zero, size: size))
      func draw(_ text: String, _ x: CGFloat, _ y: CGFloat, _ font: CGFloat) {
        text.draw(
          at: CGPoint(x: x, y: y),
          withAttributes: [.font: UIFont.systemFont(ofSize: font, weight: .medium), .foregroundColor: ink])
      }
      draw("Оплата прошла успешно", 70, 90, 20)
      draw("1 250,50 сом", 80, 140, 36)
      draw("Получатель", 24, 240, 16)
      draw("Народный", 270, 240, 16)
      draw("Комиссия", 24, 280, 16)
      draw("0,00 сом", 270, 280, 16)
    }
  }
}
