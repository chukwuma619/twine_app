import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/phase.dart';
import 'package:twine_app/market/role.dart';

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
}
