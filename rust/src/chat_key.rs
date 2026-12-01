//! Per-trade chat key.
//!
//! The NIP-44 conversation key of the two account keys is the input. HKDF binds
//! a copy of it to one trade id, and kind 4243 messages open only with that
//! trade key. The account conversation key does not open them, so a dispute
//! can hand the solver this trade without handing them the account key or any
//! other trade. The trade key is not a signing key.

use anyhow::{anyhow, bail, Context, Result};
use base64::engine::general_purpose::STANDARD;
use base64::Engine as _;
use hkdf::Hkdf;
use nostr::nips::nip44::v2::ConversationKey;
use nostr_sdk::prelude::{Keys, PublicKey, SecretKey};
use rand::RngCore;
use sha2::Sha256;

const TRADE_CHAT_INFO: &str = "twine:chat:v1:";
const MAX_TRADE_ID: usize = 128;

pub fn encrypt_direct(keys: &Keys, peer: &PublicKey, plaintext: &str) -> Result<String> {
    nostr::nips::nip44::encrypt(
        keys.secret_key(),
        peer,
        plaintext,
        nostr::nips::nip44::Version::V2,
    )
    .map_err(|error| anyhow!("solver chat: {error}"))
}

pub fn decrypt_direct(keys: &Keys, author: &PublicKey, payload: &str) -> Result<String> {
    nostr::nips::nip44::decrypt(keys.secret_key(), author, payload)
        .map_err(|error| anyhow!("solver chat: {error}"))
}

pub fn encrypt_message(
    keys: &Keys,
    peer: &PublicKey,
    trade_id: &str,
    plaintext: &str,
) -> Result<String> {
    let key = trade_conversation_key(keys.secret_key(), peer, trade_id)?;
    encrypt_key(&key, plaintext, random_nonce())
}

pub fn decrypt_message(
    keys: &Keys,
    author: &PublicKey,
    trade_ids: &[String],
    payload: &str,
) -> Result<String> {
    let pair = ConversationKey::derive(keys.secret_key(), author)?;
    for trade_id in trade_ids {
        let Ok(key) = expand_trade_key(&pair, trade_id) else {
            continue;
        };
        if let Ok(plain) = decrypt_key(&key, payload) {
            return Ok(plain);
        }
    }
    bail!("chat")
}

pub fn trade_chat_key_hex(secret: &SecretKey, peer: &PublicKey, trade_id: &str) -> Result<String> {
    Ok(hex::encode(trade_key_bytes(secret, peer, trade_id)?))
}

pub(crate) fn trade_key_bytes(
    secret: &SecretKey,
    peer: &PublicKey,
    trade_id: &str,
) -> Result<[u8; 32]> {
    let key = trade_conversation_key(secret, peer, trade_id)?;
    let bytes: [u8; 32] = key.as_bytes().try_into().context("trade chat key")?;
    Ok(bytes)
}

fn trade_conversation_key(
    secret: &SecretKey,
    peer: &PublicKey,
    trade_id: &str,
) -> Result<ConversationKey> {
    let pair = ConversationKey::derive(secret, peer)?;
    expand_trade_key(&pair, trade_id)
}

fn expand_trade_key(pair: &ConversationKey, trade_id: &str) -> Result<ConversationKey> {
    require_trade_id(trade_id)?;
    let hk = Hkdf::<Sha256>::new(None, pair.as_bytes());
    let mut okm = [0u8; 32];
    let mut info = Vec::with_capacity(TRADE_CHAT_INFO.len() + trade_id.len());
    info.extend_from_slice(TRADE_CHAT_INFO.as_bytes());
    info.extend_from_slice(trade_id.as_bytes());
    hk.expand(&info, &mut okm)
        .map_err(|_| anyhow!("trade chat key"))?;
    Ok(ConversationKey::new(okm))
}

fn require_trade_id(trade_id: &str) -> Result<()> {
    if trade_id.is_empty()
        || trade_id.len() > MAX_TRADE_ID
        || trade_id.chars().any(char::is_whitespace)
    {
        bail!("trade id is invalid");
    }
    Ok(())
}

fn random_nonce() -> [u8; 32] {
    let mut nonce = [0u8; 32];
    rand::rngs::OsRng.fill_bytes(&mut nonce);
    nonce
}

fn encrypt_key(key: &ConversationKey, plaintext: &str, nonce: [u8; 32]) -> Result<String> {
    let payload =
        nostr::nips::nip44::v2::encrypt_to_bytes_with_nonce(key, plaintext.as_bytes(), nonce)
            .context("encrypt chat")?;
    Ok(STANDARD.encode(payload))
}

fn decrypt_key(key: &ConversationKey, payload: &str) -> Result<String> {
    let bytes = STANDARD.decode(payload.trim()).context("chat payload")?;
    let plain = nostr::nips::nip44::v2::decrypt_to_bytes(key, &bytes).context("decrypt chat")?;
    String::from_utf8(plain).context("chat plaintext")
}

#[cfg(test)]
pub(crate) fn encrypt_message_with_nonce(
    keys: &Keys,
    peer: &PublicKey,
    trade_id: &str,
    plaintext: &str,
    nonce: [u8; 32],
) -> Result<String> {
    let key = trade_conversation_key(keys.secret_key(), peer, trade_id)?;
    encrypt_key(&key, plaintext, nonce)
}

#[cfg(test)]
mod tests {
    use super::*;
    use nostr::nips::nip44::{self, Version};

    const SECRET: &str = "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364139";
    const PEER: &str = "0000000000000000000000000000000000000000000000000000000000000002";
    const TRADE_KEY: &str = "7936d15b70c381f762a7391fa6792682c09158e6ce05de1c3eee5f1d5f810fbc";

    #[test]
    fn a_trade_key_is_bound_to_that_trade() {
        let keys = Keys::parse(SECRET).unwrap();
        let peer = PublicKey::parse(PEER).unwrap();
        assert_eq!(
            trade_chat_key_hex(keys.secret_key(), &peer, "trade-1").unwrap(),
            TRADE_KEY
        );
        let other = trade_chat_key_hex(keys.secret_key(), &peer, "trade-2").unwrap();
        assert_ne!(other, TRADE_KEY);
        let pair = ConversationKey::derive(keys.secret_key(), &peer).unwrap();
        assert_ne!(hex::encode(pair.as_bytes()), TRADE_KEY);
        assert!(trade_chat_key_hex(keys.secret_key(), &peer, "").is_err());
        assert!(trade_chat_key_hex(keys.secret_key(), &peer, "trade 1").is_err());
    }

    #[test]
    fn a_message_opens_only_with_its_trade_key() {
        let alice = Keys::parse(SECRET).unwrap();
        let bob = Keys::generate();
        let account_key = nip44::encrypt(
            alice.secret_key(),
            &bob.public_key(),
            r#"{"v":1,"trade_id":"trade-1","type":"text","text":"old"}"#,
            Version::V2,
        )
        .unwrap();
        assert!(decrypt_message(
            &bob,
            &alice.public_key(),
            &["trade-1".to_string()],
            &account_key
        )
        .is_err());

        let fresh = encrypt_message(
            &alice,
            &bob.public_key(),
            "trade-1",
            r#"{"v":1,"trade_id":"trade-1","type":"text","text":"paid"}"#,
        )
        .unwrap();
        let read =
            decrypt_message(&bob, &alice.public_key(), &["trade-1".to_string()], &fresh).unwrap();
        assert!(read.contains("paid"));
        assert!(
            nip44::decrypt(bob.secret_key(), &alice.public_key(), &fresh).is_err(),
            "the account conversation key must not open a per-trade message"
        );
        assert!(
            decrypt_message(&bob, &alice.public_key(), &["trade-2".to_string()], &fresh).is_err()
        );
    }

    #[test]
    fn a_fixed_nonce_matches_the_dart_solver() {
        let alice = Keys::parse(SECRET).unwrap();
        let bob = PublicKey::parse(PEER).unwrap();
        let payload =
            encrypt_message_with_nonce(&alice, &bob, "trade-1", "paid", [7u8; 32]).unwrap();
        let key = ConversationKey::from_slice(&hex::decode(TRADE_KEY).unwrap()).unwrap();
        assert_eq!(decrypt_key(&key, &payload).unwrap(), "paid");
        assert_eq!(
            payload,
            "AgcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHtq4gCRO4LKZE+JfGwd/0diW4X4rEVgX/tWF0GSqamrt0RsMLCYs6ndpGxWfZTwKDTTgxZ95lJlxl4LtiMtAL+Bdw"
        );
    }
}
