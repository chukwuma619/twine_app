import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/phase.dart';
import 'package:twine_app/market/trade.dart';
import 'package:twine_app/nostr/order.dart';
import 'package:twine_app/pages/market_page.dart';

import '../support/desk.dart';

void main() {
  testWidgets('the book shows a post to take and hides taking your own', (
    tester,
  ) async {
    final market = deskMarket(
      pubkey: 'taker',
      orders: [
        deskOrder(maker: 'maker', paymentMethod: 'Bank transfer'),
        deskOrder(id: 'mine', maker: 'taker'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MarketPage(
          market: market,
          account: const SizedBox.shrink(),
          fiberNode: '02abc',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Take'), findsOneWidget);
    expect(find.text('Yours'), findsOneWidget);
    expect(find.text('Cancel post'), findsOneWidget);

    await tester.tap(find.text('Take'));
    await tester.pumpAndSettle();
    expect(find.text('Buy CKB'), findsWidgets);
    expect(
      find.text(
        'You pay by Bank transfer after the seller locks the CKB. They send the account in the trade chat.',
      ),
      findsOneWidget,
    );
    expect(find.text('Fiat amount'), findsOneWidget);
    expect(find.text('GTBank · bank'), findsNothing);
  });

  testWidgets('a post just published shows in the list', (tester) async {
    final market = deskMarket(pubkey: 'taker');
    market.pending.add(deskOrder(id: 'local-1', maker: 'taker'));

    await tester.pumpWidget(
      MaterialApp(
        home: MarketPage(market: market, account: const SizedBox.shrink()),
      ),
    );

    expect(find.text('10 CKB'), findsOneWidget);
    expect(find.text('Publishing'), findsOneWidget);
    expect(find.text('Cancel post'), findsNothing);
  });

  testWidgets('a canceled post cannot be taken or canceled again', (
    tester,
  ) async {
    final market = deskMarket(
      pubkey: 'taker',
      orders: [
        deskOrder(status: PostStatus.canceled),
        deskOrder(id: 'mine', maker: 'taker', status: PostStatus.canceled),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MarketPage(market: market, account: const SizedBox.shrink()),
      ),
    );

    expect(find.text('Canceled'), findsNothing);
    expect(find.text('Take'), findsNothing);

    await tester.tap(find.text('Show canceled'));
    await tester.pumpAndSettle();

    expect(find.text('Canceled', skipOffstage: false), findsNWidgets(2));
    expect(find.text('Take', skipOffstage: false), findsNothing);
    expect(find.text('Cancel post', skipOffstage: false), findsNothing);
  });

  testWidgets('a daemon refusal shows once and then leaves the list', (
    tester,
  ) async {
    final market = deskMarket(pubkey: 'taker');
    market.book.notice = 'this payout hash was already used';

    await tester.pumpWidget(
      MaterialApp(
        home: MarketPage(market: market, account: const SizedBox.shrink()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('this payout hash was already used'), findsOneWidget);
    expect(market.book.notice, isNull);

    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 750));
    expect(find.text('this payout hash was already used'), findsNothing);
  });

  testWidgets('the trade list filters by status, newest first', (tester) async {
    final market = deskMarket(
      pubkey: 'buyer',
      trades: [
        TwineTrade(
          id: 'old',
          orderId: 'order-old',
          phase: TradePhase.settled,
          updatedAt: DateTime.utc(2026, 10, 1),
          amountShannons: '200000000',
          fiatAmount: '3000',
          fiatCurrency: 'USD',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
        ),
        TwineTrade(
          id: 'new',
          orderId: 'order-new',
          phase: TradePhase.canceled,
          updatedAt: DateTime.utc(2026, 10, 8),
          sellerNostr: 'buyer',
          buyerNostr: 'seller',
        ),
        TwineTrade(
          id: 'mid',
          orderId: 'order-mid',
          phase: TradePhase.waitingFiat,
          updatedAt: DateTime.utc(2026, 10, 5),
          amountShannons: '100000000',
          fiatAmount: '2500',
          fiatCurrency: 'USD',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MarketPage(market: market, account: const SizedBox.shrink()),
      ),
    );
    await tester.tap(find.text('Trade'));
    await tester.pumpAndSettle();

    expect(find.text('Active 1'), findsOneWidget);
    expect(find.text('Settled 1'), findsOneWidget);
    expect(find.text('Closed 1'), findsOneWidget);
    expect(find.text('All 3'), findsOneWidget);
    expect(find.text('Newest'), findsOneWidget);
    expect(find.text('Pay the seller'), findsOneWidget);
    expect(find.text('2500 USD'), findsOneWidget);
    expect(find.text('Settled'), findsNothing);
    expect(find.text('Canceled'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('trade-status-all')));
    await tester.pumpAndSettle();
    expectTextAbove(tester, 'Canceled', 'Pay the seller');
    expectTextAbove(tester, 'Pay the seller', 'Settled');

    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect(find.text('Oldest'), findsOneWidget);
    expectTextAbove(tester, 'Settled', 'Pay the seller');
    expectTextAbove(tester, 'Pay the seller', 'Canceled');

    await tester.tap(find.byKey(const ValueKey('trade-status-settled')));
    await tester.pumpAndSettle();
    expect(find.text('3000 USD'), findsOneWidget);
    expect(find.text('Pay the seller'), findsNothing);
    expect(find.text('Canceled'), findsNothing);
  });
}
