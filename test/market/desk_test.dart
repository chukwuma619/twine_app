import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/phase.dart';
import 'package:twine_app/market/receipt.dart';
import 'package:twine_app/market/trade.dart';
import 'package:twine_app/nostr/account.dart';
import 'package:twine_app/nostr/envelope.dart';

import '../support/desk.dart';

void main() {
  test('a cant-do for a post removes the local card', () {
    final market = deskMarket(pubkey: 'taker');
    market.pending.add(deskOrder(id: 'local-1', maker: 'taker'));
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
    final market = deskMarket(
      pubkey: 'seller',
      orders: [deskOrder(maker: 'seller')],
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

  test('a receipt is posted as links and can be opened again', () async {
    final account = TwineAccount.generate();
    final market = deskMarket(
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

    final seller = deskMarket(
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

    final stranger = deskMarket(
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
