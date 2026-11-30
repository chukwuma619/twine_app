//! Receipt photos are encrypted with a key derived from the per-trade chat key.
//!
//! A solver who was given that chat key derives the same file key and can open
//! the blob. The file key is not a signing key, and it is not the chat key:
//!
//! `K_file = HKDF-SHA256(ikm = trade chat key, info = "twine:chat:file:v1")`
//!
//! The blob is a 12-byte nonce, then ChaCha20-Poly1305 ciphertext and tag.

use anyhow::{anyhow, bail, Result};
use chacha20poly1305::aead::{Aead, KeyInit};
use chacha20poly1305::{ChaCha20Poly1305, Key, Nonce};
use hkdf::Hkdf;
use rand::RngCore;
use sha2::Sha256;

const FILE_INFO: &[u8] = b"twine:chat:file:v1";

/// Largest JPEG a receipt may be, before encryption.
pub const MAX_RECEIPT_BYTES: usize = 2 * 1024 * 1024;

/// Nonce (12) plus Poly1305 tag (16).
pub const AEAD_OVERHEAD: usize = 12 + 16;

pub const MAX_BLOB_BYTES: usize = MAX_RECEIPT_BYTES + AEAD_OVERHEAD;

pub fn file_key(trade_key: &[u8; 32]) -> [u8; 32] {
    let hk = Hkdf::<Sha256>::new(None, trade_key);
    let mut okm = [0u8; 32];
    hk.expand(FILE_INFO, &mut okm)
        .expect("file key is 32 bytes");
    okm
}

pub fn encrypt_file(key: &[u8; 32], plaintext: &[u8]) -> Result<Vec<u8>> {
    if plaintext.is_empty() {
        bail!("That picture could not be sent.");
    }
    if plaintext.len() > MAX_RECEIPT_BYTES {
        bail!("That picture is too large.");
    }
    let mut nonce = [0u8; 12];
    rand::rngs::OsRng.fill_bytes(&mut nonce);
    encrypt_file_with_nonce(key, plaintext, &nonce)
}

pub fn encrypt_file_with_nonce(
    key: &[u8; 32],
    plaintext: &[u8],
    nonce_bytes: &[u8; 12],
) -> Result<Vec<u8>> {
    let cipher = ChaCha20Poly1305::new(Key::from_slice(key));
    let ciphertext = cipher
        .encrypt(Nonce::from_slice(nonce_bytes), plaintext)
        .map_err(|_| anyhow!("That picture could not be sent."))?;
    let mut blob = Vec::with_capacity(nonce_bytes.len() + ciphertext.len());
    blob.extend_from_slice(nonce_bytes);
    blob.extend_from_slice(&ciphertext);
    Ok(blob)
}

pub fn decrypt_file(key: &[u8; 32], blob: &[u8]) -> Result<Vec<u8>> {
    if blob.len() < AEAD_OVERHEAD || blob.len() > MAX_BLOB_BYTES {
        bail!("The receipt could not be opened.");
    }
    let (nonce_bytes, ciphertext) = blob.split_at(12);
    let cipher = ChaCha20Poly1305::new(Key::from_slice(key));
    let plain = cipher
        .decrypt(Nonce::from_slice(nonce_bytes), ciphertext)
        .map_err(|_| anyhow!("The receipt could not be opened."))?;
    if plain.is_empty() || plain.len() > MAX_RECEIPT_BYTES {
        bail!("The receipt could not be opened.");
    }
    Ok(plain)
}

#[cfg(test)]
mod tests {
    use super::*;
    use nostr_sdk::prelude::{Keys, PublicKey};

    const SECRET: &str = "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364139";
    const PEER: &str = "0000000000000000000000000000000000000000000000000000000000000002";
    const TRADE_KEY: &str = "7936d15b70c381f762a7391fa6792682c09158e6ce05de1c3eee5f1d5f810fbc";
    const FILE_KEY: &str = "ca9687d67b25a3cf3abf2f12a14885eab16aa9b0586904127fef89ffc9d3a0be";

    #[test]
    fn the_file_key_is_bound_to_the_trade_chat_key() {
        let keys = Keys::parse(SECRET).unwrap();
        let peer = PublicKey::parse(PEER).unwrap();
        let trade = crate::chat_key::trade_key_bytes(keys.secret_key(), &peer, "trade-1").unwrap();
        assert_eq!(hex::encode(trade), TRADE_KEY);
        assert_eq!(hex::encode(file_key(&trade)), FILE_KEY);
        assert_ne!(hex::encode(file_key(&trade)), TRADE_KEY);
    }

    #[test]
    fn a_blob_round_trips_and_starts_with_its_nonce() {
        let key = file_key(&[7u8; 32]);
        let nonce = [1u8, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];
        let blob = encrypt_file_with_nonce(&key, b"receipt", &nonce).unwrap();
        assert_eq!(&blob[..12], &nonce);
        assert_eq!(decrypt_file(&key, &blob).unwrap(), b"receipt");
        let mut wrong = key;
        wrong[0] ^= 0xff;
        assert!(decrypt_file(&wrong, &blob).is_err());
        let mut tampered = blob.clone();
        let last = tampered.len() - 1;
        tampered[last] ^= 0x01;
        assert!(decrypt_file(&key, &tampered).is_err());
    }

    #[test]
    fn an_empty_picture_is_refused() {
        let key = file_key(&[1u8; 32]);
        assert!(encrypt_file(&key, b"").is_err());
        assert!(decrypt_file(&key, &[0u8; 20]).is_err());
    }
}
