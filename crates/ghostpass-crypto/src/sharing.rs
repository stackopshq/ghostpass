//! Partage de secrets par chiffrement à clé publique X25519, **authentifié**.
//!
//! Pour distribuer une clé (p. ex. une Org Key) à un membre, l'admin la chiffre avec SA clé
//! privée vers la clé publique du membre (`crypto_box` / ChaChaBox). Le membre peut alors
//! vérifier que le message provient bien de l'admin : un tiers (ou un serveur actif) qui ne
//! possède pas la clé privée de l'admin ne peut pas forger une Org Key valide.
//! C'est la différence avec une *sealed box* anonyme (cf. audit de sécurité).

use crate::error::{CryptoError, Result};
use crate::rng::OsRng;
use crypto_box::aead::generic_array::GenericArray;
use crypto_box::aead::{Aead, AeadCore};
use crypto_box::{ChaChaBox, PublicKey, SecretKey};

const NONCE_LEN: usize = 24;

/// Paire de clés de partage d'un utilisateur.
pub struct KeyPair {
    pub secret: SecretKey,
    pub public: PublicKey,
}

/// Génère une nouvelle paire de clés X25519.
pub fn generate_keypair() -> KeyPair {
    let secret = SecretKey::generate(&mut OsRng);
    let public = secret.public_key();
    KeyPair { secret, public }
}

/// Chiffre `plaintext` de l'expéditeur (sa clé privée) vers un destinataire (sa clé publique).
/// Renvoie `nonce (24 o) || ciphertext`. Le destinataire pourra vérifier l'origine.
pub fn box_seal(
    sender_secret: &SecretKey,
    recipient_public: &PublicKey,
    plaintext: &[u8],
) -> Result<Vec<u8>> {
    let b = ChaChaBox::new(recipient_public, sender_secret);
    let nonce = ChaChaBox::generate_nonce(&mut OsRng);
    let ciphertext = b
        .encrypt(&nonce, plaintext)
        .map_err(|_| CryptoError::Encryption)?;
    let mut out = Vec::with_capacity(NONCE_LEN + ciphertext.len());
    out.extend_from_slice(nonce.as_slice());
    out.extend_from_slice(&ciphertext);
    Ok(out)
}

/// Ouvre un message produit par [`box_seal`], en vérifiant qu'il provient de `sender_public`.
pub fn box_open(
    recipient_secret: &SecretKey,
    sender_public: &PublicKey,
    data: &[u8],
) -> Result<Vec<u8>> {
    if data.len() < NONCE_LEN {
        return Err(CryptoError::Decryption);
    }
    let (nonce_bytes, ciphertext) = data.split_at(NONCE_LEN);
    let b = ChaChaBox::new(sender_public, recipient_secret);
    let nonce = GenericArray::from_slice(nonce_bytes);
    b.decrypt(nonce, ciphertext)
        .map_err(|_| CryptoError::Decryption)
}

// ─── Box hybride post-quantique (v2) ───────────────────────────────────────────
//
// La box ci-dessus protège l'Org Key et l'USK d'urgence par un échange X25519 : un
// adversaire qui enregistre aujourd'hui les blobs scellés pourrait les ouvrir le jour où
// un ordinateur quantique casse X25519. La v2 ajoute ML-KEM-768 (FIPS 203), comme le
// sceau `v: 2` de `zk` pour GhostCal, en gardant ce qui fait la box : l'authentification
// de l'émetteur.
//
// - **Clé publique hybride** : `0x02 ‖ X25519 (32) ‖ clé d'encapsulation ML-KEM (1184)`.
//   Une clé de 32 octets reste une clé classique.
// - **Clé privée hybride** (en clair, avant chiffrement par l'USK) :
//   `0x02 ‖ X25519 (32) ‖ graine ML-KEM (64)`. La moitié X25519 est **la même** que celle
//   d'une clé classique passée à l'hybride : les boxes v1 déjà reçues s'ouvrent encore.
// - **Box v2** : `0x02 ‖ chiffré ML-KEM (1088) ‖ nonce (24) ‖ XChaCha20-Poly1305`.
//   Clé AEAD = HKDF-SHA256(ss_ML-KEM ‖ X25519(émetteur, destinataire) ‖ pk_émetteur ‖
//   pk_destinataire ‖ chiffré ML-KEM, info `ghost-crypto/box/v2`). Le secret X25519
//   **statique-statique** garde l'authentification de la v1 : seul le détenteur de la clé
//   privée de l'émetteur peut produire une box qui s'ouvre avec sa clé publique. ML-KEM
//   apporte la confidentialité post-quantique : il faut casser les deux pour lire.
//
// On scelle en v2 vers une clé hybride, en v1 vers une clé classique. À l'ouverture, une
// box v2 n'est tentée qu'avec une clé hybride ; tout autre blob est lu en v1.

use crate::util::to_array_32;
use chacha20poly1305::aead::KeyInit;
use chacha20poly1305::{XChaCha20Poly1305, XNonce};
use hkdf::Hkdf;
use ml_kem::kem::{Decapsulate, KeyExport};
use ml_kem::{DecapsulationKey, EncapsulationKey, MlKem768};
use sha2::Sha256;
use zeroize::{Zeroize, Zeroizing};

/// Premier octet d'une clé ou d'une box hybride.
pub const HYBRID_TAG: u8 = 0x02;
const X25519_LEN: usize = 32;
const MLKEM_PUBLIC_LEN: usize = 1184;
const MLKEM_CIPHERTEXT_LEN: usize = 1088;
/// Graine d'une clé de décapsulation ML-KEM (d ‖ z, FIPS 203).
pub const MLKEM_SEED_LEN: usize = 64;
const XNONCE_LEN: usize = 24;
const TAG_LEN: usize = 16;
/// Longueur d'une clé publique hybride.
pub const HYBRID_PUBLIC_LEN: usize = 1 + X25519_LEN + MLKEM_PUBLIC_LEN;
/// Longueur d'une clé privée hybride, en clair.
pub const HYBRID_SECRET_LEN: usize = 1 + X25519_LEN + MLKEM_SEED_LEN;
const BOX_V2_HEADER: usize = 1 + MLKEM_CIPHERTEXT_LEN + XNONCE_LEN;
const BOX_V2_INFO: &[u8] = b"ghost-crypto/box/v2";

/// La clé publique d'un destinataire : classique (X25519) ou hybride (X25519 + ML-KEM).
pub enum RecipientKey {
    Classic(PublicKey),
    Hybrid(PublicKey, Box<[u8; MLKEM_PUBLIC_LEN]>),
}

impl RecipientKey {
    /// Lit une clé publique en octets : 32 octets, ou le format hybride.
    pub fn parse(bytes: &[u8]) -> Result<Self> {
        if bytes.len() == X25519_LEN {
            return Ok(Self::Classic(PublicKey::from(to_array_32(bytes.to_vec())?)));
        }
        if bytes.len() == HYBRID_PUBLIC_LEN && bytes[0] == HYBRID_TAG {
            let x = to_array_32(bytes[1..1 + X25519_LEN].to_vec())?;
            let mut ek = Box::new([0u8; MLKEM_PUBLIC_LEN]);
            ek.copy_from_slice(&bytes[1 + X25519_LEN..]);
            return Ok(Self::Hybrid(PublicKey::from(x), ek));
        }
        Err(CryptoError::InvalidLength)
    }

    /// La moitié X25519 : celle qui authentifie l'émetteur d'une box.
    pub fn x25519(&self) -> &PublicKey {
        match self {
            Self::Classic(p) | Self::Hybrid(p, _) => p,
        }
    }

    pub fn is_hybrid(&self) -> bool {
        matches!(self, Self::Hybrid(..))
    }
}

/// Une graine ML-KEM neuve, pour passer une clé de partage à l'hybride.
pub fn generate_mlkem_seed() -> Zeroizing<[u8; MLKEM_SEED_LEN]> {
    Zeroizing::new(crate::rng::random_array::<MLKEM_SEED_LEN>())
}

fn decapsulation_key(seed: &[u8; MLKEM_SEED_LEN]) -> DecapsulationKey<MlKem768> {
    DecapsulationKey::<MlKem768>::from_seed((*seed).into())
}

/// La clé publique à publier : 32 octets sans graine, le format hybride avec.
pub fn encode_public_key(public: &PublicKey, mlkem_seed: Option<&[u8; MLKEM_SEED_LEN]>) -> Vec<u8> {
    match mlkem_seed {
        None => public.as_bytes().to_vec(),
        Some(seed) => {
            let mut out = Vec::with_capacity(HYBRID_PUBLIC_LEN);
            out.push(HYBRID_TAG);
            out.extend_from_slice(public.as_bytes());
            out.extend_from_slice(&decapsulation_key(seed).encapsulation_key().to_bytes());
            out
        }
    }
}

/// La clé privée en clair, telle qu'elle est chiffrée par l'USK.
pub fn encode_secret_key(
    secret: &SecretKey,
    mlkem_seed: Option<&[u8; MLKEM_SEED_LEN]>,
) -> Zeroizing<Vec<u8>> {
    let mut out = Zeroizing::new(Vec::with_capacity(HYBRID_SECRET_LEN));
    if let Some(seed) = mlkem_seed {
        out.push(HYBRID_TAG);
        out.extend_from_slice(&secret.to_bytes());
        out.extend_from_slice(seed);
    } else {
        out.extend_from_slice(&secret.to_bytes());
    }
    out
}

/// Relit une clé privée en clair : 32 octets, ou le format hybride.
pub fn decode_secret_key(
    bytes: &[u8],
) -> Result<(SecretKey, Option<Zeroizing<[u8; MLKEM_SEED_LEN]>>)> {
    if bytes.len() == X25519_LEN {
        let x = Zeroizing::new(to_array_32(bytes.to_vec())?);
        return Ok((SecretKey::from(*x), None));
    }
    if bytes.len() == HYBRID_SECRET_LEN && bytes[0] == HYBRID_TAG {
        let x = Zeroizing::new(to_array_32(bytes[1..1 + X25519_LEN].to_vec())?);
        let mut seed = Zeroizing::new([0u8; MLKEM_SEED_LEN]);
        seed.copy_from_slice(&bytes[1 + X25519_LEN..]);
        return Ok((SecretKey::from(*x), Some(seed)));
    }
    Err(CryptoError::InvalidLength)
}

fn box_v2_key(
    ss_mlkem: &[u8],
    ss_x25519: &[u8; 32],
    sender: &PublicKey,
    recipient: &PublicKey,
    kem_ciphertext: &[u8],
) -> Zeroizing<[u8; 32]> {
    let mut ikm = Zeroizing::new(Vec::with_capacity(32 * 4 + MLKEM_CIPHERTEXT_LEN));
    ikm.extend_from_slice(ss_mlkem);
    ikm.extend_from_slice(ss_x25519);
    ikm.extend_from_slice(sender.as_bytes());
    ikm.extend_from_slice(recipient.as_bytes());
    ikm.extend_from_slice(kem_ciphertext);
    let mut key = Zeroizing::new([0u8; 32]);
    Hkdf::<Sha256>::new(None, &ikm)
        .expand(BOX_V2_INFO, key.as_mut())
        .expect("32 octets est une longueur valide pour HKDF-SHA256");
    key
}

fn static_dh(secret: &SecretKey, public: &PublicKey) -> Zeroizing<[u8; 32]> {
    let s = x25519_dalek::StaticSecret::from(secret.to_bytes());
    let p = x25519_dalek::PublicKey::from(*public.as_bytes());
    Zeroizing::new(*s.diffie_hellman(&p).as_bytes())
}

/// Scelle de façon authentifiée vers un destinataire : v2 si sa clé est hybride, v1 sinon.
pub fn box_seal_to(
    sender_secret: &SecretKey,
    recipient: &RecipientKey,
    plaintext: &[u8],
) -> Result<Vec<u8>> {
    let (recipient_x, ek) = match recipient {
        RecipientKey::Classic(p) => return box_seal(sender_secret, p, plaintext),
        RecipientKey::Hybrid(p, ek) => (p, ek),
    };
    let ek = EncapsulationKey::<MlKem768>::new(&(**ek).into())
        .map_err(|_| CryptoError::InvalidLength)?;
    let mut m = crate::rng::random_array::<32>();
    let (kem_ct, ss_mlkem) = ek.encapsulate_deterministic(&m.into());
    m.zeroize();

    let sender_public = sender_secret.public_key();
    let ss_x = static_dh(sender_secret, recipient_x);
    let key = box_v2_key(
        &ss_mlkem,
        &ss_x,
        &sender_public,
        recipient_x,
        kem_ct.as_slice(),
    );
    let nonce = crate::rng::random_array::<XNONCE_LEN>();
    let body = XChaCha20Poly1305::new(key.as_ref().into())
        .encrypt(XNonce::from_slice(&nonce), plaintext)
        .map_err(|_| CryptoError::Encryption)?;

    let mut out = Vec::with_capacity(BOX_V2_HEADER + body.len());
    out.push(HYBRID_TAG);
    out.extend_from_slice(kem_ct.as_slice());
    out.extend_from_slice(&nonce);
    out.extend_from_slice(&body);
    Ok(out)
}

/// Ouvre une box v1 ou v2 en vérifiant qu'elle vient de `sender_public` (sa moitié X25519).
///
/// Sans graine ML-KEM, seule la v1 s'ouvre. Avec, une box qui a la forme de la v2 est
/// d'abord lue en v2, puis en v1 si l'AEAD refuse : une v1 dont le nonce commencerait par
/// `0x02` et dont la taille tomberait juste reste lisible.
pub fn box_open_from(
    recipient_secret: &SecretKey,
    mlkem_seed: Option<&[u8; MLKEM_SEED_LEN]>,
    sender_public: &PublicKey,
    data: &[u8],
) -> Result<Vec<u8>> {
    if let Some(seed) = mlkem_seed {
        if data.len() >= BOX_V2_HEADER + TAG_LEN && data[0] == HYBRID_TAG {
            if let Ok(clair) = box_open_v2(recipient_secret, seed, sender_public, data) {
                return Ok(clair);
            }
        }
    }
    box_open(recipient_secret, sender_public, data)
}

fn box_open_v2(
    recipient_secret: &SecretKey,
    seed: &[u8; MLKEM_SEED_LEN],
    sender_public: &PublicKey,
    data: &[u8],
) -> Result<Vec<u8>> {
    let kem_ct = &data[1..1 + MLKEM_CIPHERTEXT_LEN];
    let nonce = &data[1 + MLKEM_CIPHERTEXT_LEN..BOX_V2_HEADER];
    let body = &data[BOX_V2_HEADER..];
    let ss_mlkem = decapsulation_key(seed)
        .decapsulate_slice(kem_ct)
        .map_err(|_| CryptoError::Decryption)?;
    let recipient_public = recipient_secret.public_key();
    let ss_x = static_dh(recipient_secret, sender_public);
    let key = box_v2_key(&ss_mlkem, &ss_x, sender_public, &recipient_public, kem_ct);
    XChaCha20Poly1305::new(key.as_ref().into())
        .decrypt(XNonce::from_slice(nonce), body)
        .map_err(|_| CryptoError::Decryption)
}
