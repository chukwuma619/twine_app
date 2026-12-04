import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/nostr/fiber_node.dart';
import 'package:twine_app/nostr/order.dart';
import 'package:twine_app/pages/take_page.dart';

import '../support/desk.dart';

void main() {
  testWidgets('warns immediately when hub has zero open channels', (
    tester,
  ) async {
    final market = deskMarket(
      pubkey: 'taker',
      orders: [deskOrder(maker: 'maker', available: '1000')],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TakePage(
          market: market,
          orderId: 'order-1',
          hubCapacity: HubCapacity(
            maxOutboundShannons: BigInt.zero,
            totalOutboundShannons: BigInt.zero,
            maxInboundShannons: BigInt.zero,
            totalInboundShannons: BigInt.zero,
            openChannels: 0,
          ),
        ),
      ),
    );

    expect(
      find.text(
        'This hub reports no outbound CKB capacity right now. Taking may wait in awaiting-route until the hub adds liquidity.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('warns when entered payout exceeds max outbound channel', (
    tester,
  ) async {
    final market = deskMarket(
      pubkey: 'taker',
      orders: [
        TwineOrder(
          orderId: 'order-1',
          makerNostrPubkey: 'maker',
          makerFiberPubkey: 'fiber',
          availableCkb: '1000',
          fiatCurrency: 'USD',
          pricePerCkb: '1000',
          min: '100000',
          max: '1000000',
          holdHours: 48,
          updatedAt: DateTime.utc(2026, 12, 4),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TakePage(
          market: market,
          orderId: 'order-1',
          hubCapacity: HubCapacity(
            maxOutboundShannons: BigInt.from(20000000000), // 200 CKB
            totalOutboundShannons: BigInt.from(30000000000),
            maxInboundShannons: BigInt.from(10000000000),
            totalInboundShannons: BigInt.from(10000000000),
            openChannels: 2,
          ),
        ),
      ),
    );

    // 100000 fiat at 1000/CKB = 100 CKB <= 200 CKB -> no warning.
    await tester.enterText(find.byType(TextField).first, '100000');
    await tester.pump();
    expect(find.textContaining('exceeds the hub\'s largest'), findsNothing);

    // 300000 fiat at 1000/CKB = 300 CKB > 200 CKB -> warning shown.
    await tester.enterText(find.byType(TextField).first, '300000');
    await tester.pump();
    expect(
      find.text(
        'This payout (300 CKB) exceeds the hub\'s largest outbound channel (200 CKB). It may wait in awaiting-route until the hub has enough liquidity.',
      ),
      findsOneWidget,
    );
  });
}
