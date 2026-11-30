//! Encrypted receipt blobs on Blossom servers.
//!
//! The ciphertext is uploaded with BUD-02 (`PUT /upload`) and fetched with
//! BUD-01 (`GET /<sha256>`). Each upload is authorized by a kind 24242 event
//! signed by a key generated for that upload alone. The app keeps two copies,
//! on two of the servers below, so one dead host does not drop the receipt.

use std::collections::HashSet;
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr};
use std::sync::OnceLock;
use std::time::Duration;

use anyhow::{anyhow, bail, Result};
use base64::engine::general_purpose::STANDARD;
use base64::Engine as _;
use futures_util::StreamExt;
use nostr_sdk::prelude::{EventBuilder, FinalizeEvent, Keys, Kind, Tag, Timestamp};
use sha2::Sha256;
use tracing::warn;

use crate::events::ReceiptUpload;
use crate::file::{AEAD_OVERHEAD, MAX_BLOB_BYTES};

/// Servers that store opaque ciphertext and keep it. A media-only server
/// sniffs the body and refuses these blobs.
pub const SERVERS: &[&str] = &[
    "https://cdn.hzrd149.com",
    "https://nostr.download",
    "https://blossom-01.uid.ovh",
    "https://files.sovbit.host",
    "https://blssm.us",
];

const COPIES: usize = 2;
const MAX_URLS: usize = 4;
const AUTH_TTL_SECS: u64 = 3600;
const AUTH_KIND: u16 = 24242;

pub async fn upload_blob(blob: &[u8]) -> Result<ReceiptUpload> {
    upload_to(SERVERS, blob, true).await
}

pub async fn download_blob(urls: &[String]) -> Result<Vec<u8>> {
    if urls.len() < COPIES || urls.len() > MAX_URLS {
        bail!("The receipt could not be opened.");
    }
    let mut parsed = Vec::with_capacity(urls.len());
    for url in urls {
        let Some(part) = parse_receipt_url(url) else {
            bail!("The receipt could not be opened.");
        };
        parsed.push(part);
    }
    let hash = parsed[0].hash.clone();
    let hosts: HashSet<&str> = parsed.iter().map(|part| part.host.as_str()).collect();
    if hosts.len() < COPIES || parsed.iter().any(|part| part.hash != hash) {
        bail!("The receipt could not be opened.");
    }
    for part in &parsed {
        if !host_is_public(&part.host).await {
            warn!(host = %part.host, "receipt host does not resolve to a public address");
            continue;
        }
        match fetch_blob(&part.url, &part.hash, true).await {
            Ok(bytes) => return Ok(bytes),
            Err(error) => warn!(%error, url = %part.url, "receipt download failed"),
        }
    }
    bail!("The receipt could not be opened.")
}

pub(crate) async fn upload_to(
    servers: &[&str],
    blob: &[u8],
    check_public: bool,
) -> Result<ReceiptUpload> {
    if blob.len() < AEAD_OVERHEAD || blob.len() > MAX_BLOB_BYTES {
        bail!("That picture is too large.");
    }
    let sha256 = sha256_hex(blob);
    let mut urls = Vec::new();
    for server in servers {
        if urls.len() == COPIES {
            break;
        }
        match put_blob(server, &sha256, blob, check_public).await {
            Ok(url) => urls.push(url),
            Err(error) => warn!(%error, server, "receipt upload failed"),
        }
    }
    if urls.len() < COPIES {
        bail!("The receipt could not be stored.");
    }
    Ok(ReceiptUpload { urls, sha256 })
}

struct ReceiptUrl {
    url: String,
    host: String,
    hash: String,
}

fn parse_receipt_url(url: &str) -> Option<ReceiptUrl> {
    let rest = url.strip_prefix("https://")?;
    if rest.contains('@') || rest.contains('?') || rest.contains('#') {
        return None;
    }
    let (host_port, path) = rest.split_once('/')?;
    if path.contains('/') {
        return None;
    }
    let host = host_port.strip_suffix(":443").unwrap_or(host_port);
    if host.is_empty() || host.contains(':') || !host_allowed(host) {
        return None;
    }
    if path.len() != 64 || !path.bytes().all(|byte| byte.is_ascii_hexdigit()) {
        return None;
    }
    Some(ReceiptUrl {
        url: url.to_string(),
        host: host.to_ascii_lowercase(),
        hash: path.to_ascii_lowercase(),
    })
}

fn host_allowed(host: &str) -> bool {
    SERVERS.iter().any(|server| {
        server
            .strip_prefix("https://")
            .is_some_and(|name| name.eq_ignore_ascii_case(host))
    })
}

pub(crate) fn ip_is_public(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(ip) => ipv4_is_public(ip),
        IpAddr::V6(ip) => {
            if let Some(v4) = ip.to_ipv4_mapped() {
                return ipv4_is_public(v4);
            }
            ipv6_is_public(ip)
        }
    }
}

fn ipv4_is_public(ip: Ipv4Addr) -> bool {
    let octet = ip.octets();
    if ip.is_loopback() || ip.is_unspecified() || ip.is_broadcast() || ip.is_multicast() {
        return false;
    }
    if octet[0] == 0 || octet[0] == 10 || octet[0] >= 224 {
        return false;
    }
    if octet[0] == 100 && octet[1] & 0xc0 == 64 {
        return false;
    }
    if octet[0] == 127 || (octet[0] == 169 && octet[1] == 254) {
        return false;
    }
    if octet[0] == 172 && (octet[1] & 0xf0) == 16 {
        return false;
    }
    if octet[0] == 192 && octet[1] == 168 {
        return false;
    }
    if octet[0] == 192 && octet[1] == 0 && octet[2] == 2 {
        return false;
    }
    if octet[0] == 198 && octet[1] == 51 && octet[2] == 100 {
        return false;
    }
    if octet[0] == 203 && octet[1] == 0 && octet[2] == 113 {
        return false;
    }
    true
}

fn ipv6_is_public(ip: Ipv6Addr) -> bool {
    if ip.is_loopback() || ip.is_unspecified() || ip.is_multicast() {
        return false;
    }
    let octet = ip.octets();
    if octet[0] & 0xfe == 0xfc {
        return false;
    }
    if octet[0] == 0xfe && octet[1] & 0xc0 == 0x80 {
        return false;
    }
    if octet[0] == 0x20 && octet[1] == 0x01 && octet[2] == 0x0d && octet[3] == 0xb8 {
        return false;
    }
    true
}

async fn host_is_public(host: &str) -> bool {
    let Ok(addrs) = tokio::net::lookup_host((host, 443u16)).await else {
        return false;
    };
    let mut any = false;
    for addr in addrs {
        any = true;
        if !ip_is_public(addr.ip()) {
            return false;
        }
    }
    any
}

async fn put_blob(server: &str, sha256: &str, blob: &[u8], check_public: bool) -> Result<String> {
    let origin = if check_public {
        let host = server_host(server).ok_or_else(|| anyhow!("receipt server was refused"))?;
        if !host_is_public(&host).await {
            bail!("receipt server does not resolve to a public address");
        }
        server.trim_end_matches('/')
    } else {
        server.trim_end_matches('/')
    };
    let response = http()?
        .put(format!("{origin}/upload"))
        .header("content-type", "application/octet-stream")
        .header("authorization", upload_auth(sha256)?)
        .body(blob.to_vec())
        .send()
        .await
        .map_err(|error| anyhow!("upload failed: {error}"))?;
    let status = response.status();
    if !status.is_success() {
        bail!("upload was refused ({status})");
    }
    let body = response
        .bytes()
        .await
        .map_err(|error| anyhow!("upload failed: {error}"))?;
    let sample = &body[..body.len().min(4096)];
    if let Ok(descriptor) = serde_json::from_slice::<serde_json::Value>(sample) {
        if let Some(stored) = descriptor.get("sha256").and_then(|value| value.as_str()) {
            if !stored.eq_ignore_ascii_case(sha256) {
                bail!("upload stored a different blob");
            }
        }
    }
    Ok(format!("{origin}/{sha256}"))
}

pub(crate) async fn fetch_blob(url: &str, expected: &str, check_public: bool) -> Result<Vec<u8>> {
    if check_public {
        let parsed = parse_receipt_url(url).ok_or_else(|| anyhow!("receipt url was refused"))?;
        if !parsed.hash.eq_ignore_ascii_case(expected) {
            bail!("receipt url does not name its blob");
        }
        if !host_is_public(&parsed.host).await {
            bail!("receipt host does not resolve to a public address");
        }
    }
    let response = http()?
        .get(url)
        .send()
        .await
        .map_err(|error| anyhow!("download failed: {error}"))?;
    if !response.status().is_success() {
        bail!("download was refused ({})", response.status());
    }
    if response
        .content_length()
        .is_some_and(|len| len > MAX_BLOB_BYTES as u64)
    {
        bail!("The receipt is too large.");
    }
    let mut bytes = Vec::new();
    let mut stream = response.bytes_stream();
    while let Some(chunk) = stream.next().await {
        let chunk = chunk.map_err(|error| anyhow!("download failed: {error}"))?;
        if bytes.len() + chunk.len() > MAX_BLOB_BYTES {
            bail!("The receipt is too large.");
        }
        bytes.extend_from_slice(&chunk);
    }
    if !sha256_hex(&bytes).eq_ignore_ascii_case(expected) {
        bail!("the blob does not match its hash");
    }
    Ok(bytes)
}

fn server_host(server: &str) -> Option<String> {
    let rest = server.trim_end_matches('/').strip_prefix("https://")?;
    if rest.contains('/') || rest.contains('@') || rest.contains('?') || rest.contains('#') {
        return None;
    }
    let host = rest.strip_suffix(":443").unwrap_or(rest);
    if host.is_empty() || host.contains(':') || !host_allowed(host) {
        return None;
    }
    Some(host.to_ascii_lowercase())
}

fn upload_auth(sha256: &str) -> Result<String> {
    let keys = Keys::generate();
    let expiration = Timestamp::now().as_secs().saturating_add(AUTH_TTL_SECS);
    let event = EventBuilder::new(Kind::from(AUTH_KIND), "Upload attachment")
        .tag(Tag::hashtag("upload"))
        .tag(Tag::custom("x", [sha256]))
        .tag(Tag::expiration(Timestamp::from_secs(expiration)))
        .finalize(&keys)?;
    Ok(format!("Nostr {}", STANDARD.encode(event.as_json())))
}

fn sha256_hex(bytes: &[u8]) -> String {
    hex::encode(<Sha256 as sha2::Digest>::digest(bytes))
}

fn http() -> Result<reqwest::Client> {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    if let Some(client) = CLIENT.get() {
        return Ok(client.clone());
    }
    let client = reqwest::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .connect_timeout(Duration::from_secs(10))
        .timeout(Duration::from_secs(45))
        .build()
        .map_err(|error| anyhow!("receipt client: {error}"))?;
    Ok(CLIENT.get_or_init(|| client).clone())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Read, Write};
    use std::net::TcpListener;
    use std::sync::{Arc, Mutex};
    use std::thread;

    #[test]
    fn servers_are_the_public_opaque_blob_hosts() {
        assert_eq!(
            SERVERS,
            [
                "https://cdn.hzrd149.com",
                "https://nostr.download",
                "https://blossom-01.uid.ovh",
                "https://files.sovbit.host",
                "https://blssm.us",
            ]
        );
    }

    #[test]
    fn a_receipt_url_names_an_allowlisted_blob() {
        let hash = "b1674191a88ec5cdd733e4240a81803105dc412d6c6708d53ab94fc248f4f553";
        let parsed = parse_receipt_url(&format!("https://cdn.hzrd149.com/{hash}")).unwrap();
        assert_eq!(parsed.host, "cdn.hzrd149.com");
        assert_eq!(parsed.hash, hash);
        assert!(parse_receipt_url(&format!("https://CDN.HZRD149.COM/{hash}")).is_some());
        assert!(parse_receipt_url(&format!("https://cdn.hzrd149.com:443/{hash}")).is_some());
        assert!(parse_receipt_url(&format!("http://cdn.hzrd149.com/{hash}")).is_none());
        assert!(parse_receipt_url(&format!("https://user@cdn.hzrd149.com/{hash}")).is_none());
        assert!(parse_receipt_url(&format!("https://cdn.hzrd149.com/{hash}?x=1")).is_none());
        assert!(parse_receipt_url(&format!("https://cdn.hzrd149.com/{hash}#x")).is_none());
        assert!(parse_receipt_url(&format!("https://cdn.hzrd149.com:8443/{hash}")).is_none());
        assert!(parse_receipt_url(&format!("https://localhost/{hash}")).is_none());
        assert!(parse_receipt_url(&format!("https://127.0.0.1/{hash}")).is_none());
        assert!(parse_receipt_url(&format!("https://cdn.hzrd149.com/{hash}.bin")).is_none());
        assert!(parse_receipt_url("https://cdn.hzrd149.com/abcd").is_none());
    }

    #[test]
    fn private_addresses_are_refused() {
        assert!(ip_is_public("1.1.1.1".parse().unwrap()));
        assert!(ip_is_public("2606:4700:4700::1111".parse().unwrap()));
        for ip in [
            "127.0.0.1",
            "10.1.2.3",
            "172.16.0.1",
            "192.168.1.1",
            "169.254.1.1",
            "100.64.0.1",
            "0.0.0.0",
            "255.255.255.255",
            "224.0.0.1",
            "192.0.2.1",
            "198.51.100.1",
            "203.0.113.1",
            "::1",
            "::",
            "fe80::1",
            "fc00::1",
            "fd12::1",
            "2001:db8::1",
            "::ffff:127.0.0.1",
        ] {
            assert!(!ip_is_public(ip.parse().unwrap()), "{ip}");
        }
    }

    struct Hit {
        method: String,
        path: String,
        content_type: String,
        authorization: String,
        body: Vec<u8>,
    }

    struct Server {
        base: String,
        hits: Arc<Mutex<Vec<Hit>>>,
    }

    fn serve(reply: impl Fn(&Hit) -> (u16, Vec<u8>) + Send + Sync + 'static) -> Server {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let base = format!("http://{}", listener.local_addr().unwrap());
        let hits = Arc::new(Mutex::new(Vec::new()));
        let recorded = hits.clone();
        thread::spawn(move || {
            let reply = Arc::new(reply);
            for _ in 0..8 {
                let Ok((mut socket, _)) = listener.accept() else {
                    break;
                };
                socket
                    .set_read_timeout(Some(Duration::from_secs(5)))
                    .unwrap();
                let mut buf = Vec::new();
                let mut tmp = [0u8; 8192];
                let (header_end, length) = loop {
                    let Ok(n) = socket.read(&mut tmp) else { return };
                    if n == 0 {
                        return;
                    }
                    buf.extend_from_slice(&tmp[..n]);
                    if let Some(pos) = buf.windows(4).position(|window| window == b"\r\n\r\n") {
                        let head = String::from_utf8_lossy(&buf[..pos]).to_string();
                        let length = head.lines().find_map(|line| {
                            let (name, value) = line.split_once(':')?;
                            name.eq_ignore_ascii_case("content-length")
                                .then(|| value.trim().parse::<usize>().ok())
                                .flatten()
                        });
                        break (pos + 4, length.unwrap_or(0));
                    }
                };
                while buf.len() < header_end + length {
                    let Ok(n) = socket.read(&mut tmp) else { return };
                    if n == 0 {
                        break;
                    }
                    buf.extend_from_slice(&tmp[..n]);
                }
                let head =
                    String::from_utf8_lossy(&buf[..header_end.saturating_sub(4)]).to_string();
                let mut lines = head.lines();
                let request = lines.next().unwrap_or("");
                let mut first = request.split(' ');
                let method = first.next().unwrap_or("").to_string();
                let path = first.next().unwrap_or("").to_string();
                let mut content_type = String::new();
                let mut authorization = String::new();
                for line in lines {
                    let Some((key, value)) = line.split_once(':') else {
                        continue;
                    };
                    if key.eq_ignore_ascii_case("content-type") {
                        content_type = value.trim().to_string();
                    } else if key.eq_ignore_ascii_case("authorization") {
                        authorization = value.trim().to_string();
                    }
                }
                let hit = Hit {
                    method,
                    path,
                    content_type,
                    authorization,
                    body: buf[header_end..header_end + length].to_vec(),
                };
                let (status, body) = reply(&hit);
                recorded.lock().unwrap().push(hit);
                let response = format!(
                    "HTTP/1.1 {status} X\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                    body.len()
                );
                let _ = socket.write_all(response.as_bytes());
                let _ = socket.write_all(&body);
            }
        });
        Server { base, hits }
    }

    fn stored_descriptor(hit: &Hit) -> (u16, Vec<u8>) {
        let stored = sha256_hex(&hit.body);
        (200, format!(r#"{{"sha256":"{stored}"}}"#).into_bytes())
    }

    fn decoded_auth(header: &str) -> nostr_sdk::prelude::Event {
        let json = STANDARD
            .decode(header.strip_prefix("Nostr ").unwrap())
            .unwrap();
        nostr_sdk::prelude::Event::from_json(json).unwrap()
    }

    #[tokio::test]
    async fn two_copies_are_uploaded_with_throwaway_keys() {
        let blob = b"ciphertext-0123456789abcdef!!".to_vec();
        let sha = sha256_hex(&blob);
        let first = serve(stored_descriptor);
        let second = serve(stored_descriptor);
        let third = serve(|_: &Hit| (500, b"media only".to_vec()));
        let uploaded = upload_to(
            &[
                third.base.as_str(),
                first.base.as_str(),
                second.base.as_str(),
            ],
            &blob,
            false,
        )
        .await
        .unwrap();
        assert_eq!(
            uploaded.urls,
            vec![
                format!("{}/{sha}", first.base),
                format!("{}/{sha}", second.base)
            ]
        );
        assert_eq!(uploaded.sha256, sha);
        assert!(third.hits.lock().unwrap().is_empty() || third.hits.lock().unwrap().len() == 1);
        let hits = first.hits.lock().unwrap();
        assert_eq!(hits[0].method, "PUT");
        assert_eq!(hits[0].path, "/upload");
        assert_eq!(hits[0].content_type, "application/octet-stream");
        assert_eq!(hits[0].body, blob);
        let auth = decoded_auth(&hits[0].authorization);
        auth.verify().unwrap();
        assert_eq!(auth.kind.as_u16(), AUTH_KIND);
        assert_eq!(auth.content, "Upload attachment");
        let tag = |name: &str| {
            auth.tags
                .iter()
                .find(|tag| tag.as_slice().first().map(String::as_str) == Some(name))
                .and_then(|tag| tag.as_slice().get(1).cloned())
        };
        assert_eq!(tag("t").as_deref(), Some("upload"));
        assert_eq!(tag("x").as_deref(), Some(sha.as_str()));
        let other = decoded_auth(&second.hits.lock().unwrap()[0].authorization);
        assert_ne!(auth.pubkey, other.pubkey);
    }

    #[tokio::test]
    async fn one_copy_is_not_enough_and_a_substituted_blob_is_refused() {
        let blob = b"ciphertext-0123456789abcdef!!".to_vec();
        let only = serve(stored_descriptor);
        assert!(upload_to(&[only.base.as_str()], &blob, false)
            .await
            .is_err());
        let wrong = "ab".repeat(32);
        let bad = serve(move |_: &Hit| (200, format!(r#"{{"sha256":"{wrong}"}}"#).into_bytes()));
        let good = serve(stored_descriptor);
        assert!(
            upload_to(&[bad.base.as_str(), good.base.as_str()], &blob, false)
                .await
                .is_err()
        );
    }

    #[tokio::test]
    async fn a_download_must_match_its_hash() {
        let blob = b"ciphertext-0123456789abcdef!!".to_vec();
        let sha = sha256_hex(&blob);
        let served = Arc::new(blob.clone());
        let server = serve(move |_: &Hit| (200, served.as_slice().to_vec()));
        let url = format!("{}/{sha}", server.base);
        assert_eq!(fetch_blob(&url, &sha, false).await.unwrap(), blob);
        let other = sha256_hex(b"something else");
        let url = format!("{}/{other}", server.base);
        assert!(fetch_blob(&url, &other, false).await.is_err());
    }
}
