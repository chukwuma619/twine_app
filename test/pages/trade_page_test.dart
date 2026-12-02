import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/chat.dart';
import 'package:twine_app/market/phase.dart';
import 'package:twine_app/market/trade.dart';
import 'package:twine_app/nostr/account.dart';
import 'package:twine_app/pages/trade_page.dart';

import '../support/desk.dart';

void main() {
  testWidgets('a seller waiting on the hold sees the invoice to pay', (
    tester,
  ) async {
    final order = deskOrder(maker: 'seller');
    final market = deskMarket(
      pubkey: 'seller',
      orders: [order],
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: order.orderId,
          phase: TradePhase.waitingHold,
          updatedAt: DateTime.utc(2026, 10, 6),
          holdInvoice: 'hold-invoice',
          amountShannons: '100000000',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );

    expect(find.text('Lock the CKB'), findsOneWidget);
    expect(find.text('Payment details'), findsNothing);
    expect(
      find.text(
        'A buyer took this. Pay this invoice in your Fiber wallet. You cannot cancel after it locks.',
      ),
      findsOneWidget,
    );
    expect(find.text('hold-invoice'), findsOneWidget);
    expect(find.text('1 CKB'), findsOneWidget);
    expect(find.text('Cancel trade'), findsOneWidget);
    expect(find.text("I've sent the fiat"), findsNothing);
  });

  testWidgets('a buyer waiting on the hold is told the seller is locking', (
    tester,
  ) async {
    final order = deskOrder(maker: 'seller');
    final market = deskMarket(
      pubkey: 'buyer',
      orders: [order],
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: order.orderId,
          phase: TradePhase.waitingHold,
          updatedAt: DateTime.utc(2026, 10, 6),
          holdInvoice: 'hold-invoice',
          amountShannons: '100000000',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );

    expect(find.text('Waiting for the seller'), findsOneWidget);
    expect(
      find.text(
        'When the seller locks the CKB, they send the account in this chat.',
      ),
      findsOneWidget,
    );
    expect(find.text('hold-invoice'), findsNothing);
    expect(find.text('Cancel trade'), findsOneWidget);
  });

  testWidgets('the seller sends the account in chat and the buyer can pay', (
    tester,
  ) async {
    final order = deskOrder(maker: 'seller');
    TwineTrade trade(String id) {
      return TwineTrade(
        id: 'trade-1',
        orderId: order.orderId,
        phase: TradePhase.waitingFiat,
        updatedAt: DateTime.utc(2026, 10, 6),
        fiatAmount: '2500',
        fiatCurrency: 'USD',
        reference: 'trade-1',
        sellerNostr: 'seller',
        buyerNostr: 'buyer',
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(
          market: deskMarket(
            pubkey: 'seller',
            orders: [order],
            trades: [trade('seller')],
          ),
          tradeId: 'trade-1',
        ),
      ),
    );
    expect(find.text('Waiting for the buyer to pay'), findsOneWidget);
    expect(
      find.text('Send the buyer the account in this chat.'),
      findsOneWidget,
    );
    expect(find.text('Send'), findsNothing);
    expect(find.text("I've paid"), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(
          market: deskMarket(
            pubkey: 'buyer',
            orders: [order],
            trades: [trade('buyer')],
          ),
          tradeId: 'trade-1',
        ),
      ),
    );
    expect(find.text('Pay the seller'), findsOneWidget);
    expect(
      find.text('Pay the account the seller sends in this chat.'),
      findsOneWidget,
    );
    expect(find.text('Pay 2500 USD.'), findsOneWidget);
    expect(find.text("I've paid"), findsOneWidget);
  });

  testWidgets('the buyer marks the payment from the chat', (tester) async {
    final order = deskOrder(maker: 'seller');
    final market = deskMarket(
      pubkey: 'buyer',
      orders: [order],
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: order.orderId,
          phase: TradePhase.waitingFiat,
          updatedAt: DateTime.utc(2026, 10, 6),
          fiatAmount: '2500',
          fiatCurrency: 'USD',
          reference: 'trade-1',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );

    expect(
      find.text('Pay the account the seller sends in this chat.'),
      findsOneWidget,
    );
    expect(find.text('Pay here'), findsNothing);
    expect(find.text("I've paid"), findsOneWidget);
    final dispute = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Dispute'),
    );
    expect(dispute.onPressed, isNotNull);

    await tester.ensureVisible(find.text("I've paid"));
    await tester.tap(find.text("I've paid"));
    await tester.pumpAndSettle();

    expect(find.text('Mark the payment as sent?'), findsOneWidget);
    expect(
      find.textContaining('after the money has left your account'),
      findsOneWidget,
    );
    expect(find.text('Photo library'), findsNothing);
    expect(find.text('Camera'), findsNothing);
    expect(find.text('Bank reference'), findsNothing);
    expect(find.textContaining('Fiber invoice'), findsNothing);
  });

  testWidgets('a trade countdown uses the stored deadline', (tester) async {
    final order = deskOrder(maker: 'seller');
    final market = deskMarket(
      pubkey: 'buyer',
      orders: [order],
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: order.orderId,
          phase: TradePhase.waitingFiat,
          updatedAt: DateTime.utc(2026, 10, 6),
          fiatAmount: '2500',
          fiatCurrency: 'USD',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
          payBy: DateTime.now().toUtc().add(
            const Duration(hours: 2, minutes: 3),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );

    expect(find.textContaining('2h'), findsOneWidget);
    expect(find.textContaining('left'), findsOneWidget);
    expect(
      find.text('No dispute support. This instance has no solver.'),
      findsNothing,
    );
  });

  testWidgets('a settled trade names the outcome', (tester) async {
    final market = deskMarket(
      pubkey: 'buyer',
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: 'order-1',
          phase: TradePhase.settled,
          updatedAt: DateTime.utc(2026, 10, 6),
          amountShannons: '100000000',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );

    expect(
      find.text('The buyer received the CKB. Fiat was never held by this app.'),
      findsOneWidget,
    );
    expect(find.text('Message'), findsNothing);
  });

  testWidgets('dispute stays off the trade when the solver is null', (
    tester,
  ) async {
    final order = deskOrder(maker: 'seller');
    final market = deskMarket(
      pubkey: 'buyer',
      orders: [order],
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: order.orderId,
          phase: TradePhase.waitingFiat,
          updatedAt: DateTime.utc(2026, 10, 6),
          fiatAmount: '2500',
          fiatCurrency: 'USD',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(
          market: market,
          tradeId: 'trade-1',
          solverAvailable: false,
        ),
      ),
    );

    expect(find.text('Dispute'), findsNothing);
    expect(
      find.text('No dispute support. This instance has no solver.'),
      findsOneWidget,
    );
  });

  testWidgets('the solver thread shows the question and sends a reply', (
    tester,
  ) async {
    final account = TwineAccount.generate();
    final market = deskMarket(
      pubkey: account.publicKey,
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: 'order-1',
          phase: TradePhase.waitingFiat,
          updatedAt: DateTime.utc(2026, 10, 6),
          fiatAmount: '2500',
          fiatCurrency: 'USD',
          sellerNostr: 'seller',
          buyerNostr: account.publicKey,
          solver: 'solver-pk',
          disputeStatus: disputeInProgress,
          disputeBy: 'buyer',
        ),
      ],
    );
    market.ready = true;
    market.nostr.account = account;
    market.book.addSolverNote(
      TradeNote(
        id: 'ask',
        tradeId: 'trade-1',
        at: DateTime.utc(2026, 10, 6, 1),
        kind: TradeNoteKind.text,
        author: 'solver-pk',
        text: 'Did you send the fiat?',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );

    expect(find.text('Did you send the fiat?'), findsOneWidget);
    expect(
      find.text(
        'A solver is on this dispute. This trade\'s chat is sealed to them. The thread below stays between you and the solver.',
      ),
      findsOneWidget,
    );
    expect(find.text('Dispute'), findsNothing);
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Message the solver',
    );
    expect(field, findsOneWidget);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Yes, I sent it.');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Yes, I sent it.'), findsOneWidget);
    final sent = market.book.solverThread('trade-1');
    expect(sent, hasLength(2));
    expect(sent.last.text, 'Yes, I sent it.');
    expect(sent.last.author, account.publicKey);
  });

  testWidgets('a refusal on a trade leaves the chat', (tester) async {
    final market = deskMarket(
      pubkey: 'buyer',
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: 'order-1',
          phase: TradePhase.awaitingInvoice,
          updatedAt: DateTime.utc(2026, 10, 6),
          fiatAmount: '120',
          fiatCurrency: 'USD',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
          notice: 'this payout hash was already used',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('this payout hash was already used'), findsOneWidget);
    expect(market.book.trade('trade-1')?.notice, isNull);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('this payout hash was already used'), findsNothing);
  });

  testWidgets('the thread names the speaker and keeps the account once', (
    tester,
  ) async {
    final order = deskOrder(maker: 'seller');
    final market = deskMarket(
      pubkey: 'buyer',
      orders: [order],
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: order.orderId,
          phase: TradePhase.waitingFiat,
          updatedAt: DateTime.utc(2026, 10, 6),
          fiatAmount: '2500',
          fiatCurrency: 'USD',
          reference: 'trade-1',
          sellerNostr: 'seller',
          buyerNostr: 'buyer',
        ),
      ],
    );
    market.book.addNote(
      TradeNote(
        id: 'details',
        tradeId: 'trade-1',
        at: DateTime.utc(2026, 10, 6, 1),
        kind: TradeNoteKind.paymentDetails,
        author: 'seller',
        text: 'GTBank\nAda Lovelace\n0123456789',
      ),
    );
    market.book.addNote(
      TradeNote(
        id: 'hello',
        tradeId: 'trade-1',
        at: DateTime.utc(2026, 10, 6, 2),
        kind: TradeNoteKind.text,
        author: 'seller',
        text: 'Paid yet?',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TradePage(market: market, tradeId: 'trade-1'),
      ),
    );

    expect(find.text('Them', skipOffstage: false), findsOneWidget);
    expect(find.text('Paid yet?', skipOffstage: false), findsOneWidget);
    expect(find.text('Payment details', skipOffstage: false), findsOneWidget);
    expect(find.text('Pay here'), findsNothing);
    expect(
      find.textContaining('0123456789', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('No messages yet.'), findsNothing);
  });

  testWidgets(
    'the seller is told to send the account and either person can attach a photo',
    (tester) async {
      final order = deskOrder(maker: 'seller');
      final sellerMarket = deskMarket(
        pubkey: 'seller',
        orders: [order],
        trades: [
          TwineTrade(
            id: 'trade-1',
            orderId: order.orderId,
            phase: TradePhase.waitingFiat,
            updatedAt: DateTime.utc(2026, 10, 6),
            fiatAmount: '2500',
            fiatCurrency: 'USD',
            reference: 'trade-1',
            sellerNostr: 'seller',
            buyerNostr: 'buyer',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TradePage(market: sellerMarket, tradeId: 'trade-1'),
        ),
      );

      expect(
        find.text('Send the buyer the account in this chat.'),
        findsOneWidget,
      );
      expect(find.text('Update payment details'), findsNothing);
      expect(find.text('Send'), findsNothing);
      expect(find.byTooltip('Attach a photo'), findsOneWidget);

      await tester.tap(find.byTooltip('Trade details'));
      await tester.pumpAndSettle();
      expect(find.text('Steps'), findsOneWidget);
      expect(find.text('Fiat payment'), findsOneWidget);
      Navigator.of(tester.element(find.text('Steps'))).pop();
      await tester.pumpAndSettle();

      final buyerMarket = deskMarket(
        pubkey: 'buyer',
        orders: [order],
        trades: [
          TwineTrade(
            id: 'trade-1',
            orderId: order.orderId,
            phase: TradePhase.fiatSent,
            updatedAt: DateTime.utc(2026, 10, 6),
            fiatAmount: '2500',
            fiatCurrency: 'USD',
            reference: 'trade-1',
            sellerNostr: 'seller',
            buyerNostr: 'buyer',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TradePage(market: buyerMarket, tradeId: 'trade-1'),
        ),
      );

      expect(find.byTooltip('Attach a photo'), findsOneWidget);
    },
  );
}
