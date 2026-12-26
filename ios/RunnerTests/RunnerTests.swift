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

  /// A table of a statement: every word with its place, the top left is zero.
  func testWordsOfAPdf() throws {
    let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
    let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
      for page in 0..<2 {
        context.beginPage()
        func draw(_ text: String, _ x: CGFloat, _ y: CGFloat) {
          text.draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: 10)])
        }
        draw("Дата", 40, 100)
        draw("Расход", 400, 100)
        draw("05.12.2026", 40, 130)
        draw("Кафе Фаиза", 150, 130)
        draw("1 250,50", 400, 130)
        draw("0\(page + 6).12.2026", 40, 160)
        draw("Такси", 150, 160)
        draw("187,00", 400, 160)
      }
    }
    let words = try PdfReader.words(in: data)
    XCTAssertEqual(words.filter { $0.page == 1 }.count, 11, "\(words.map(\.text))")
    XCTAssertEqual(words.filter { $0.page == 2 }.count, 11)
    for (text, x, y) in [("Расход", 400.0, 100.0), ("Фаиза", 178.0, 130.0), ("187,00", 400.0, 160.0)] {
      let word = try XCTUnwrap(words.first { $0.text == text }, text)
      XCTAssertEqual(word.box.minX, x, accuracy: 6, text)
      XCTAssertEqual(word.box.minY, y, accuracy: 6, text)
    }
    let map = try PdfReader.describe(data)["words"] as? [String: Any]
    XCTAssertEqual((map?["boxes"] as? [Double])?.count, 22 * 5)
    XCTAssertThrowsError(try PdfReader.words(in: Data("text".utf8)))
  }

  func testOldCopiesOfOursOnlyAreRemoved() {
    let names = [
      "arc-finance-2026-12-01-0900.json", "arc-finance-2026-12-03-0900.json", "photo.jpg",
      "arc-finance-2026-12-02-0900.json", "arc-finance-2026-11-01.json",
    ]
    XCTAssertEqual(BackupFolder.surplus(names, keep: 2), ["arc-finance-2026-12-01-0900.json"])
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
