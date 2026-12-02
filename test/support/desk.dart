import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/book.dart';
import 'package:twine_app/market/trade.dart';
import 'package:twine_app/nostr/order.dart';
import 'package:twine_app/nostr/twine_nostr.dart';
import 'package:twine_app/session/market.dart';
import 'package:twine_app/store/book_store.dart';

TwineMarket deskMarket({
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

TwineOrder deskOrder({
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

Finder labeledField(String label) {
  return find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
}

void expectTextAbove(WidgetTester tester, String above, String below) {
  expect(
    tester.getTopLeft(find.text(above)).dy,
    lessThan(tester.getTopLeft(find.text(below)).dy),
  );
}
