import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/market/chat.dart';
import 'package:twine_app/nostr/chat.dart';

void main() {
  test('a thread message body round-trips', () {
    const body = ChatBody(
      tradeId: 'trade-1',
      kind: TradeNoteKind.paymentDetails,
      text: 'Ada\n0123456789',
    );
    final opened = ChatBody.tryDecode(body.encode());
    expect(opened?.tradeId, 'trade-1');
    expect(opened?.text, 'Ada\n0123456789');
    expect(opened?.kind, TradeNoteKind.paymentDetails);
    expect(opened?.file, isNull);
    expect(ChatBody.tryDecode('not-json'), isNull);
  });

  test('a receipt pointer round-trips and a bare proof does not', () {
    const hash =
        'b1674191a88ec5cdd733e4240a81803105dc412d6c6708d53ab94fc248f4f553';
    final file = ReceiptFile.tryParse({
      'urls': ['https://cdn.hzrd149.com/$hash', 'https://nostr.download/$hash'],
      'mime': 'image/jpeg',
      'bytes': 1200,
      'width': 800,
      'height': 600,
    });
    expect(file?.sha256, hash);
    final body = ChatBody(
      tradeId: 'trade-1',
      kind: TradeNoteKind.paymentProof,
      file: file,
    );
    final opened = ChatBody.tryDecode(body.encode());
    expect(opened?.file?.urls, file?.urls);
    expect(
      ChatBody.tryDecode('{"v":1,"trade_id":"trade-1","type":"payment-proof"}'),
      isNull,
    );
    expect(
      ChatBody.tryDecode(
        '{"v":1,"trade_id":"trade-1","type":"payment-proof","image":"aaaa"}',
      ),
      isNull,
    );
    expect(
      TradeNote.fromJson({
        'id': 'note-1',
        'trade_id': 'trade-1',
        'at': '2026-10-06T00:00:00.000Z',
        'kind': 'payment-proof',
        'image': 'aaaa',
      }),
      isNull,
    );
    expect(
      ReceiptFile.tryParse({
        'urls': ['https://cdn.hzrd149.com/$hash'],
        'mime': 'image/jpeg',
        'bytes': 1200,
        'width': 800,
        'height': 600,
      }),
      isNull,
    );
    expect(receiptUrl('http://cdn.hzrd149.com/$hash'), isNull);
    expect(receiptUrl('https://127.0.0.1/$hash'), isNull);
    expect(receiptHosts, [
      'cdn.hzrd149.com',
      'nostr.download',
      'blossom-01.uid.ovh',
      'files.sovbit.host',
      'blssm.us',
    ]);
  });
}
