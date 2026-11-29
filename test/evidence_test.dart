import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:twine_app/nostr/evidence.dart';
import 'package:twine_app/nostr/keys.dart';
import 'package:twine_app/nostr/nip44.dart';

void main() {
  const secret =
      'fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364139';
  const peer =
      '0000000000000000000000000000000000000000000000000000000000000002';
  const tradeKey =
      '7936d15b70c381f762a7391fa6792682c09158e6ce05de1c3eee5f1d5f810fbc';
  const rustPayload =
      'AgcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHtq4gCRO4LKZE+JfGwd/0diW4X4rEVgX/tWF0GSqamrt0RsMLCYs6ndpGxWfZTwKDTTgxZ95lJlxl4LtiMtAL+Bdw';

  test('the trade key matches the rust derivation and opens its messages', () {
    expect(tradeChatKeyHex(secret, peer, 'trade-1'), tradeKey);
    expect(tradeChatKeyHex(secret, peer, 'trade-2'), isNot(tradeKey));
    expect(
      () => tradeChatKeyHex(secret, peer, ''),
      throwsA(isA<Nip44Exception>()),
    );
    expect(
      readTradeMessage(chatKeyHex: tradeKey, payload: rustPayload),
      'paid',
    );
    final pair = nip44ConversationKeyHex(secret, peer);
    expect(pair, isNot(tradeKey));
    expect(
      () => readTradeMessage(chatKeyHex: pair, payload: rustPayload),
      throwsA(isA<Nip44Exception>()),
    );
  });

  test('a dispute seals this trade key and not the transcript', () {
    final sender = TwineKeys.generate();
    final solver = TwineKeys.generate();
    final counterparty = TwineKeys.generate();
    final blob = sealTradeChatKey(
      secretKey: sender.privateKey,
      peerPubkey: counterparty.publicKey,
      solverPubkey: solver.publicKey,
      tradeId: 'trade-1',
    );
    expect(blob.contains('paid'), isFalse);
    expect(blob.contains(sender.privateKey), isFalse);

    final opened = openSealedTradeChat(
      solverSecret: solver.privateKey,
      partyPubkey: sender.publicKey,
      payload: blob,
      tradeId: 'trade-1',
    );
    expect(
      opened.chatKeyHex,
      tradeChatKeyHex(sender.privateKey, counterparty.publicKey, 'trade-1'),
    );
    expect(
      () => openSealedTradeChat(
        solverSecret: solver.privateKey,
        partyPubkey: sender.publicKey,
        payload: blob,
        tradeId: 'trade-2',
      ),
      throwsA(isA<Nip44Exception>()),
    );
    expect(
      () => openSealedTradeChat(
        solverSecret: counterparty.privateKey,
        partyPubkey: sender.publicKey,
        payload: blob,
        tradeId: 'trade-1',
      ),
      throwsA(isA<Nip44Exception>()),
    );

    final message = nip44EncryptWithConversationKey(
      conversationKeyHex: opened.chatKeyHex,
      plaintext: jsonEncode({
        'v': 1,
        'trade_id': 'trade-1',
        'type': 'text',
        'text': 'paid',
      }),
    );
    final read = jsonDecode(
      readTradeMessage(chatKeyHex: opened.chatKeyHex, payload: message),
    );
    expect(read['text'], 'paid');
    expect(
      () => nip44Decrypt(
        secretKey: solver.privateKey,
        publicKey: sender.publicKey,
        payload: message,
      ),
      throwsA(isA<Nip44Exception>()),
    );
  });
}
