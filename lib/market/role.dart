import '../nostr/order.dart';
import 'outcome.dart';
import 'phase.dart';
import 'trade.dart';

enum TradeSide { seller, buyer }

bool isMaker(TwineOrder order, String pubkey) {
  return order.makerNostrPubkey.toLowerCase() == pubkey.toLowerCase();
}

TradeSide? sideOn(TwineTrade trade, String pubkey, TwineOrder? order) {
  final me = pubkey.toLowerCase();
  final seller = trade.sellerNostr?.toLowerCase();
  final buyer = trade.buyerNostr?.toLowerCase();
  if (seller != null && seller == me) return TradeSide.seller;
  if (buyer != null && buyer == me) return TradeSide.buyer;
  if (order == null) return null;
  return tradeSide(order, pubkey);
}

/// The other person on [trade], once the daemon has named both keys.
String? counterparty(TwineTrade trade, String pubkey) {
  final seller = trade.sellerNostr;
  final buyer = trade.buyerNostr;
  if (seller == null || buyer == null) return null;
  final me = pubkey.toLowerCase();
  if (seller.toLowerCase() == me) return buyer;
  if (buyer.toLowerCase() == me) return seller;
  return null;
}

/// The poster sells CKB. The person who takes the post buys it.
TradeSide tradeSide(TwineOrder order, String pubkey) {
  return isMaker(order, pubkey) ? TradeSide.seller : TradeSide.buyer;
}

class TradeActions {
  const TradeActions({
    required this.payHold,
    required this.submitInvoice,
    required this.sendFiat,
    required this.release,
    required this.dispute,
    required this.cancel,
  });

  final bool payHold;
  final bool submitInvoice;
  final bool sendFiat;
  final bool release;
  final bool dispute;
  final bool cancel;

  static TradeActions of({
    required TradePhase phase,
    required TradeSide? side,
    required bool hasHoldInvoice,
    bool? solverAvailable,
    DateTime? releaseBy,
    int? solverWindowSecs,
    String? record,
    DateTime? now,
    bool disputeOpen = false,
  }) {
    final releaseClosed = solverWindowClosed(
      releaseBy: releaseBy,
      solverWindowSecs: solverWindowSecs,
      record: record,
      now: now,
    );
    return TradeActions(
      payHold:
          side == TradeSide.seller &&
          phase == TradePhase.waitingHold &&
          hasHoldInvoice,
      submitInvoice:
          side == TradeSide.buyer &&
          (phase == TradePhase.waitingInvoice ||
              phase == TradePhase.awaitingRoute),
      sendFiat:
          side == TradeSide.buyer &&
          (phase == TradePhase.waitingFiat ||
              phase == TradePhase.awaitingInvoice),
      release:
          side == TradeSide.seller &&
          !releaseClosed &&
          (phase == TradePhase.fiatSent ||
              phase == TradePhase.awaitingInvoice ||
              (disputeOpen && phase == TradePhase.waitingFiat)),
      dispute:
          !disputeOpen &&
          _canDispute(phase) &&
          side != null &&
          solverAvailable != false,
      cancel:
          (phase == TradePhase.waitingInvoice ||
              phase == TradePhase.waitingHold) &&
          side != null,
    );
  }
}

bool solverWindowClosed({
  DateTime? releaseBy,
  int? solverWindowSecs,
  String? record,
  DateTime? now,
}) {
  if (record == recordUnresolved) return true;
  if (releaseBy == null) return false;
  final end = releaseBy.add(Duration(seconds: solverWindowSecs ?? 4 * 60 * 60));
  return !(now ?? DateTime.now().toUtc()).isBefore(end);
}

bool _canDispute(TradePhase phase) {
  switch (phase) {
    case TradePhase.awaitingRoute:
    case TradePhase.waitingFiat:
    case TradePhase.fiatSent:
    case TradePhase.awaitingInvoice:
      return true;
    case TradePhase.waitingInvoice:
    case TradePhase.waitingHold:
    case TradePhase.releasing:
    case TradePhase.refunding:
    case TradePhase.settled:
    case TradePhase.canceled:
    case TradePhase.expired:
      return false;
  }
}
