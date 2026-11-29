import 'dart:convert';

import 'nip44.dart';

/// NIP-44 blob of this trade's chat key, encrypted to the solver.
String sealTradeChatKey({
  required String secretKey,
  required String peerPubkey,
  required String solverPubkey,
  required String tradeId,
}) {
  final plain = jsonEncode({
    'v': 1,
    'trade_id': tradeId,
    'chat_key': tradeChatKeyHex(secretKey, peerPubkey, tradeId),
  });
  return nip44Encrypt(
    secretKey: secretKey,
    publicKey: solverPubkey,
    plaintext: plain,
  );
}

class SealedTradeChat {
  const SealedTradeChat({required this.tradeId, required this.chatKeyHex});

  final String tradeId;
  final String chatKeyHex;
}

/// Opens a seal addressed to the solver. Rejects a key for a different trade.
SealedTradeChat openSealedTradeChat({
  required String solverSecret,
  required String partyPubkey,
  required String payload,
  required String tradeId,
}) {
  final plain = nip44Decrypt(
    secretKey: solverSecret,
    publicKey: partyPubkey,
    payload: payload,
  );
  final Object? decoded;
  try {
    decoded = jsonDecode(plain);
  } catch (_) {
    throw Nip44Exception('sealed chat key is not valid');
  }
  if (decoded is! Map) throw Nip44Exception('sealed chat key is not valid');
  final map = decoded.map((key, item) => MapEntry('$key', item));
  if (map['v'] != 1) throw Nip44Exception('sealed chat key is not valid');
  if (map['trade_id'] != tradeId) {
    throw Nip44Exception('sealed chat is for another trade');
  }
  final chatKey = map['chat_key'];
  if (chatKey is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(chatKey)) {
    throw Nip44Exception('sealed chat key is not valid');
  }
  return SealedTradeChat(tradeId: tradeId, chatKeyHex: chatKey);
}

/// Decrypts one kind 4243 payload. Throws when [chatKeyHex] is not its key.
String readTradeMessage({required String chatKeyHex, required String payload}) {
  return nip44DecryptWithConversationKey(
    conversationKeyHex: chatKeyHex,
    payload: payload,
  );
}
