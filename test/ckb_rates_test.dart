import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/book.dart';
import 'package:twine_app/nostr/ckb_rates.dart';
import 'package:twine_app/nostr/order.dart';
import 'package:twine_app/nostr/twine_nostr.dart';
import 'package:twine_app/session/market.dart';
import 'package:twine_app/session/market_page.dart';
import 'package:twine_app/session/post_page.dart';
import 'package:twine_app/store/book_store.dart';

void main() {
  final published = DateTime.utc(2026, 11, 29, 1);

  CkbRates rates({DateTime? at}) {
    final stamp = at ?? DateTime.now().toUtc();
    return CkbRates.tryParse('''
      {
        "published_at": ${stamp.millisecondsSinceEpoch ~/ 1000},
        "source": "coingecko",
        "rates": {"ngn": "6.4", "usd": 0.0028, "jpy": 0, "usdt": "1.2"}
      }
    ''')!;
  }

  test('a rate map keeps each priced currency and drops the rest', () {
    final parsed = rates(at: published);
    expect(
      parsed.quote('ngn', now: published)?.line,
      'Market 1 CKB = 6.40 NGN',
    );
    expect(
      parsed.quote('USD', now: published)?.line,
      'Market 1 CKB = 0.0028 USD',
    );
    expect(parsed.quote('JPY', now: published), isNull);
    expect(parsed.quote('USDT', now: published), isNull);
    expect(parsed.quote('EUR', now: published), isNull);
  });

  test('an older map does not replace a newer one', () {
    final current = rates(at: published);
    final older = CkbRates(
      publishedAt: published.subtract(const Duration(minutes: 5)),
      rates: const {'NGN': '1'},
    );
    expect(older.isNewerThan(current), isFalse);
    expect(current.isNewerThan(older), isTrue);
  });

  test('a map older than 15 minutes is still shown and marked outdated', () {
    final line = rates(
      at: published,
    ).quote('NGN', now: published.add(const Duration(minutes: 16)))?.line;
    expect(line, 'Market 1 CKB = 6.40 NGN · outdated');
  });

  test('a broken payload is ignored', () {
    expect(CkbRates.tryParse(''), isNull);
    expect(CkbRates.tryParse('{"published_at":0,"rates":{"NGN":"6"}}'), isNull);
    expect(CkbRates.tryParse('{"published_at":10,"rates":{}}'), isNull);
  });

  testWidgets('the post screen follows the currency the seller picks', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PostPage(rates: rates(), onSubmit: (draft) async => null),
      ),
    );

    expect(find.text('Market 1 CKB = 6.40 NGN'), findsOneWidget);
    expect(find.textContaining('0.0028'), findsNothing);

    await tester.tap(find.text('NGN · Nigeria Naira'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'United States');
    await tester.pumpAndSettle();
    await tester.tap(find.text('United States Dollar'));
    await tester.pumpAndSettle();

    expect(find.text('USD · United States Dollar'), findsOneWidget);
    expect(find.text('Market 1 CKB = 0.0028 USD'), findsOneWidget);
    expect(find.textContaining('6.40 NGN'), findsNothing);

    await tester.tap(find.text('USD · United States Dollar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Japanese');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Japanese Yen'));
    await tester.pumpAndSettle();

    expect(find.text('JPY · Japanese Yen'), findsOneWidget);
    expect(find.textContaining('Market 1 CKB'), findsNothing);
  });

  testWidgets('each post uses the rate for its own currency', (tester) async {
    Future<void> show(String currency) async {
      final market = TwineMarket(
        nostr: TwineNostr(),
        store: MemoryBookStore(),
        accountPubkey: 'taker',
        daemonPubkey: 'daemon',
        book: TwineBook(
          orders: [_order(id: currency, currency: currency)],
        ),
      );
      market.ckbRates = rates(at: DateTime.now().toUtc());
      await tester.pumpWidget(
        MaterialApp(
          home: MarketPage(market: market, account: const SizedBox.shrink()),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show('NGN');
    expect(find.text('Market 1 CKB = 6.40 NGN'), findsOneWidget);

    await show('USD');
    expect(find.text('Market 1 CKB = 0.0028 USD'), findsOneWidget);
    expect(find.textContaining('6.40 NGN'), findsNothing);

    await show('EUR');
    expect(find.text('1500 EUR'), findsOneWidget);
    expect(find.textContaining('Market 1 CKB'), findsNothing);
  });
}

TwineOrder _order({required String id, required String currency}) {
  return TwineOrder(
    orderId: id,
    makerNostrPubkey: 'maker',
    availableCkb: '10',
    fiatCurrency: currency,
    pricePerCkb: '1500',
    min: '1000',
    max: '5000',
    holdHours: 48,
    updatedAt: DateTime.utc(2026, 11, 29),
  );
}
