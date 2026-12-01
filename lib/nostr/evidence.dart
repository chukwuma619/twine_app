import 'dart:convert';

import 'nip44.dart';

/// NIP-44 blob of this trade's chat key, encrypted to the solver.
String sealTradeChatKey({
  required String secretKey,
  required String peerPubkey,
  required String solverPubkey,
  required String tradeId,
  required String challenge,
}) {
  final plain = jsonEncode({
    'v': 1,
    'trade_id': tradeId,
    'chat_key': tradeChatKeyHex(secretKey, peerPubkey, tradeId),
    'challenge': challenge,
  });
  return nip44Encrypt(
    secretKey: secretKey,
    publicKey: solverPubkey,
    plaintext: plain,
  );
}

/// Decrypts one kind 4243 payload. Throws when [chatKeyHex] is not its key.
String readTradeMessage({required String chatKeyHex, required String payload}) {
  return nip44DecryptWithConversationKey(
    conversationKeyHex: chatKeyHex,
    payload: payload,
  );
}
