import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/book.dart';
import 'package:twine_app/market/chat.dart';
import 'package:twine_app/market/phase.dart';
import 'package:twine_app/market/receipt.dart';
import 'package:twine_app/market/role.dart';
import 'package:twine_app/market/trade.dart';
import 'package:twine_app/nostr/account.dart';
import 'package:twine_app/nostr/envelope.dart';
import 'package:twine_app/nostr/order.dart';
import 'package:twine_app/nostr/request.dart';
import 'package:twine_app/nostr/twine_nostr.dart';
import 'package:twine_app/session/market.dart';
import 'package:twine_app/session/market_page.dart';
import 'package:twine_app/session/post_page.dart';
import 'package:twine_app/session/trade_page.dart';
import 'package:twine_app/store/book_store.dart';

void main() {
  test('the seller pays the hold and the buyer sends fiat', () {
    final seller = TradeActions.of(
      phase: TradePhase.waitingHold,
      side: TradeSide.seller,
      hasHoldInvoice: true,
    );
    expect(seller.payHold, isTrue);
    expect(seller.sendFiat, isFalse);

    final buyer = TradeActions.of(
      phase: TradePhase.waitingFiat,
      side: TradeSide.buyer,
      hasHoldInvoice: true,
    );
    expect(buyer.sendFiat, isTrue);
    expect(buyer.payHold, isFalse);
    expect(buyer.dispute, isTrue);
  });

  testWidgets('the book shows a post to take and hides taking your own', (
    tester,
  ) async {
    final market = _market(
      pubkey: 'taker',
      orders: [
        _order(maker: 'maker', paymentMethod: 'Bank transfer'),
        _order(id: 'mine', maker: 'taker'),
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
    final market = _market(pubkey: 'taker');
    market.pending.add(_order(id: 'local-1', maker: 'taker'));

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
    final market = _market(
      pubkey: 'taker',
      orders: [
        _order(status: PostStatus.canceled),
        _order(id: 'mine', maker: 'taker', status: PostStatus.canceled),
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

  testWidgets('a seller waiting on the hold sees the invoice to pay', (
    tester,
  ) async {
    final order = _order(maker: 'seller');
    final market = _market(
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
    final order = _order(maker: 'seller');
    final market = _market(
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
    final order = _order(maker: 'seller');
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
          market: _market(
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
          market: _market(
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
    final order = _order(maker: 'seller');
    final market = _market(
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

  testWidgets('posting sends the draft and stays when the draft is refused', (
    tester,
  ) async {
    NewOrderDraft? sent;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => PostPage(
                      onSubmit: (draft) async {
                        sent = draft;
                        return draft.validate();
                      },
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Post'));
    await tester.tap(find.text('Post'));
    await tester.pump();
    expect(find.text('Enter how much CKB this post covers.'), findsOneWidget);
    expect(sent, isNull);

    await tester.enterText(_field('CKB available'), '200');
    await tester.pump();
    expect(find.text('Enter how much CKB this post covers.'), findsNothing);

    await tester.enterText(_field('Price per CKB'), '1500');
    await tester.pump();
    expect(find.text('Total offer value: 300000 USD'), findsOneWidget);
    expect(find.text('At least 100 CKB (150000 USD).'), findsOneWidget);

    await tester.tap(find.text('Min 100 CKB'));
    await tester.tap(find.text('Full amount'));
    await tester.pump();
    expect(find.text('≈ 100 CKB'), findsOneWidget);
    expect(find.text('≈ 200 CKB'), findsOneWidget);

    await tester.ensureVisible(find.text('Post'));
    await tester.tap(find.text('Post'));
    await tester.pump();
    expect(find.text('Name the payment method.'), findsOneWidget);
    expect(sent, isNull);

    await tester.enterText(_field('Payment method'), 'Bank transfer');
    await tester.ensureVisible(find.text('Post'));
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(sent?.fiatCurrency, 'USD');
    expect(sent?.min, '150000');
    expect(sent?.max, '300000');
    expect(sent?.paymentMethod, 'Bank transfer');
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('the currency picker can choose any currency', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PostPage(onSubmit: (draft) async => draft.validate())),
    );

    expect(find.text('USD · United States Dollar'), findsOneWidget);

    await tester.tap(find.text('USD · United States Dollar'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'Japanese');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Japanese Yen'));
    await tester.pumpAndSettle();

    expect(find.text('JPY · Japanese Yen'), findsOneWidget);
    expect(find.text('Japanese Yen'), findsNothing);
  });

  test('release closes once the solver window or unresolved record exists', () {
    final open = TradeActions.of(
      phase: TradePhase.fiatSent,
      side: TradeSide.seller,
      hasHoldInvoice: true,
      releaseBy: DateTime.utc(2026, 11, 8, 1),
      solverWindowSecs: 4 * 60 * 60,
      now: DateTime.utc(2026, 11, 8, 2),
    );
    expect(open.release, isTrue);

    final closed = TradeActions.of(
      phase: TradePhase.fiatSent,
      side: TradeSide.seller,
      hasHoldInvoice: true,
      releaseBy: DateTime.utc(2026, 11, 8, 1),
      solverWindowSecs: 4 * 60 * 60,
      now: DateTime.utc(2026, 11, 8, 6),
    );
    expect(closed.release, isFalse);

    final recorded = TradeActions.of(
      phase: TradePhase.fiatSent,
      side: TradeSide.seller,
      hasHoldInvoice: true,
      record: 'unresolved',
      disputeOpen: true,
      now: DateTime.utc(2026, 11, 8, 2),
    );
    expect(recorded.release, isFalse);

    final during = TradeActions.of(
      phase: TradePhase.waitingFiat,
      side: TradeSide.seller,
      hasHoldInvoice: true,
      disputeOpen: true,
      now: DateTime.utc(2026, 11, 8, 2),
    );
    expect(during.release, isTrue);
    expect(during.dispute, isFalse);
  });

  test('dispute is hidden when the solver is absent', () {
    final hidden = TradeActions.of(
      phase: TradePhase.waitingFiat,
      side: TradeSide.buyer,
      hasHoldInvoice: true,
      solverAvailable: false,
    );
    expect(hidden.dispute, isFalse);

    final shown = TradeActions.of(
      phase: TradePhase.waitingFiat,
      side: TradeSide.buyer,
      hasHoldInvoice: true,
      solverAvailable: null,
    );
    expect(shown.dispute, isTrue);
  });

  testWidgets('a trade countdown uses the stored deadline', (tester) async {
    final order = _order(maker: 'seller');
    final market = _market(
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
    final market = _market(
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
    final order = _order(maker: 'seller');
    final market = _market(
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
    final market = _market(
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

  test('a cant-do for a post removes the local card', () {
    final market = _market(pubkey: 'taker');
    market.pending.add(_order(id: 'local-1', maker: 'taker'));
    market.awaitingPost = true;
    market.applyDaemonReply(
      const TwineEnvelope(
        action: 'cant-do',
        payload: {'reason': 'that post is too small'},
      ),
      DateTime.utc(2026, 10, 6),
    );
    expect(market.pending, isEmpty);
    expect(market.book.notice, 'that post is too small');
    expect(market.lastRelayAt, isNotNull);
  });

  test('a hold invoice shows the trade on the seller phone', () {
    final market = _market(
      pubkey: 'seller',
      orders: [_order(maker: 'seller')],
    );
    market.applyDaemonReply(
      const TwineEnvelope(
        action: 'pay-invoice',
        tradeId: 'trade-1',
        payload: {
          'invoice': 'hold-invoice',
          'amount_shannons': '100000000',
          'order_id': 'order-1',
          'seller_nostr': 'seller',
          'buyer_nostr': 'buyer',
        },
      ),
      DateTime.utc(2026, 10, 6),
    );
    final trade = market.book.trade('trade-1');
    expect(trade?.phase, TradePhase.waitingHold);
    expect(trade?.buyerNostr, 'buyer');
    expect(market.lastRelayAt, isNotNull);
  });

  testWidgets('the post form is ready without a payment catalog', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: PostPage(onSubmit: (draft) async => null)),
    );

    expect(find.text('Waiting for payment methods.'), findsNothing);
    expect(find.text('Payment method'), findsOneWidget);
    expect(find.text('USD · United States Dollar'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Post'),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('a daemon refusal shows once and then leaves the list', (
    tester,
  ) async {
    final market = _market(pubkey: 'taker');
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

  testWidgets('a refusal on a trade leaves the chat', (tester) async {
    final market = _market(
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
    final order = _order(maker: 'seller');
    final market = _market(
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

  testWidgets('the trade list filters by status, newest first', (tester) async {
    final market = _market(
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
    _expectAbove(tester, 'Canceled', 'Pay the seller');
    _expectAbove(tester, 'Pay the seller', 'Settled');

    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect(find.text('Oldest'), findsOneWidget);
    _expectAbove(tester, 'Settled', 'Pay the seller');
    _expectAbove(tester, 'Pay the seller', 'Canceled');

    await tester.tap(find.byKey(const ValueKey('trade-status-settled')));
    await tester.pumpAndSettle();
    expect(find.text('3000 USD'), findsOneWidget);
    expect(find.text('Pay the seller'), findsNothing);
    expect(find.text('Canceled'), findsNothing);
  });

  testWidgets(
    'the seller is told to send the account and either person can attach a photo',
    (tester) async {
      final order = _order(maker: 'seller');
      final sellerMarket = _market(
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

      final buyerMarket = _market(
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

  test('a receipt is posted as links and can be opened again', () async {
    final account = TwineAccount.generate();
    final market = _market(
      pubkey: account.publicKey,
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: 'order-1',
          phase: TradePhase.fiatSent,
          updatedAt: DateTime.utc(2026, 10, 6),
          sellerNostr: 'seller',
          buyerNostr: account.publicKey,
        ),
      ],
    );
    market.ready = true;
    market.nostr.account = account;
    final picture = ReceiptDraft(
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      width: 2,
      height: 2,
    );

    expect(await market.sendReceipt('trade-1', picture), isNull);

    final proof = market.book.paymentProof('trade-1');
    expect(proof?.file?.urls, hasLength(2));
    expect(market.cachedReceipt(proof!.file!.sha256), picture.bytes);
    expect(await market.openReceipt('trade-1', proof.file!), picture.bytes);

    final seller = _market(
      pubkey: 'seller',
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: 'order-1',
          phase: TradePhase.fiatSent,
          updatedAt: DateTime.utc(2026, 10, 6),
          sellerNostr: 'seller',
          buyerNostr: account.publicKey,
        ),
      ],
    );
    seller.ready = true;
    seller.nostr.account = account;
    expect(await seller.sendReceipt('trade-1', picture), isNull);

    final stranger = _market(
      pubkey: 'stranger',
      trades: [
        TwineTrade(
          id: 'trade-1',
          orderId: 'order-1',
          phase: TradePhase.fiatSent,
          updatedAt: DateTime.utc(2026, 10, 6),
          sellerNostr: 'seller',
          buyerNostr: account.publicKey,
        ),
      ],
    );
    stranger.ready = true;
    stranger.nostr.account = account;
    expect(
      await stranger.sendReceipt('trade-1', picture),
      'Only the two people on this trade can send a photo.',
    );
  });
}

void _expectAbove(WidgetTester tester, String above, String below) {
  expect(
    tester.getTopLeft(find.text(above)).dy,
    lessThan(tester.getTopLeft(find.text(below)).dy),
  );
}

TwineMarket _market({
  required String pubkey,
  List<TwineOrder> orders = const [],
  List<TwineTrade> trades = const [],
}) {
  return TwineMarket(
    nostr: TwineNostr(),
    store: MemoryBookStore(),
    accountPubkey: pubkey,
    daemonPubkey: 'daemon',
    book: TwineBook(orders: orders, trades: trades),
  );
}

TwineOrder _order({
  String id = 'order-1',
  String maker = 'maker',
  PostStatus status = PostStatus.open,
  String available = '10',
  String paymentMethod = '',
}) {
  return TwineOrder(
    orderId: id,
    makerNostrPubkey: maker,
    makerFiberPubkey: 'fiber',
    availableCkb: available,
    fiatCurrency: 'USD',
    pricePerCkb: '1500',
    min: '1000',
    max: '5000',
    holdHours: 36,
    updatedAt: DateTime.utc(2026, 10, 6),
    status: status,
    paymentMethod: paymentMethod,
  );
}

Finder _field(String label) {
  return find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
}
