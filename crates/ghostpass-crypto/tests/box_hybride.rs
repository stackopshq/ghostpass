//! Box hybride post-quantique (v2) de GhostPass : X25519 + ML-KEM-768, émetteur authentifié.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use ghostpass_crypto::keys::{self, upgrade_to_hybrid};
use ghostpass_crypto::sharing::{
    box_open_from, box_seal_to, generate_keypair, RecipientKey, HYBRID_PUBLIC_LEN, HYBRID_TAG,
};
use ghostpass_crypto::KdfParams;

fn params() -> KdfParams {
    KdfParams::default()
}

fn compte(email: &str) -> (keys::AccountKeys, keys::RegistrationBlob) {
    keys::register(b"mot de passe", email, params()).unwrap()
}

#[test]
fn une_cle_classique_reste_en_v1() {
    let (admin, _) = compte("admin@exemple.ch");
    let (membre, _) = compte("membre@exemple.ch");
    let dest = RecipientKey::parse(&membre.public_key_bytes()).unwrap();
    assert!(!dest.is_hybrid());
    let box1 = box_seal_to(&admin.secret_key, &dest, b"org key").unwrap();
    assert_eq!(box1.len(), 24 + 7 + 16, "v1 : nonce, clair, tag");
    let clair = box_open_from(&membre.secret_key, None, &admin.public_key, &box1).unwrap();
    assert_eq!(clair, b"org key");
}

#[test]
fn vers_une_cle_hybride_la_box_est_v2_et_authentifiee() {
    let (admin, _) = compte("admin@exemple.ch");
    let (mut membre, _) = compte("membre@exemple.ch");
    upgrade_to_hybrid(&mut membre).unwrap();
    let publique = membre.public_key_bytes();
    assert_eq!(publique.len(), HYBRID_PUBLIC_LEN);
    let dest = RecipientKey::parse(&publique).unwrap();
    assert!(dest.is_hybrid());

    let box2 = box_seal_to(&admin.secret_key, &dest, &[7u8; 32]).unwrap();
    assert_eq!(box2[0], HYBRID_TAG);
    assert_eq!(box2.len(), 1 + 1088 + 24 + 32 + 16);
    let seed = membre.mlkem_seed.as_deref();
    let clair = box_open_from(&membre.secret_key, seed, &admin.public_key, &box2).unwrap();
    assert_eq!(clair, [7u8; 32]);

    // Un autre émetteur supposé : refusé. C'est l'authentification de la v1, gardée.
    let intrus = generate_keypair();
    assert!(box_open_from(&membre.secret_key, seed, &intrus.public, &box2).is_err());
    // Sans la moitié ML-KEM, la v2 ne s'ouvre pas.
    assert!(box_open_from(&membre.secret_key, None, &admin.public_key, &box2).is_err());
}

#[test]
fn passer_a_l_hybride_garde_les_boxes_deja_recues() {
    let (admin, _) = compte("admin@exemple.ch");
    let (mut membre, _) = compte("membre@exemple.ch");
    let avant = RecipientKey::parse(&membre.public_key_bytes()).unwrap();
    let ancienne = box_seal_to(&admin.secret_key, &avant, b"ancienne").unwrap();
    let x_avant = *membre.public_key.as_bytes();

    upgrade_to_hybrid(&mut membre).unwrap();
    assert_eq!(
        *membre.public_key.as_bytes(),
        x_avant,
        "moitié X25519 inchangée"
    );
    let seed = membre.mlkem_seed.as_deref();
    let clair = box_open_from(&membre.secret_key, seed, &admin.public_key, &ancienne).unwrap();
    assert_eq!(clair, b"ancienne");
}

#[test]
fn la_cle_hybride_survit_au_deverrouillage() {
    let (mut membre, blob) = compte("membre@exemple.ch");
    let maj = upgrade_to_hybrid(&mut membre).unwrap();
    let rouvert = keys::unlock(
        b"mot de passe",
        "membre@exemple.ch",
        params(),
        &blob.encrypted_user_key,
        &maj.encrypted_private_key,
    )
    .unwrap();
    assert!(rouvert.is_hybrid());
    assert_eq!(STANDARD.encode(rouvert.public_key_bytes()), maj.public_key);
    // Une seconde mise à niveau ne change pas la clé.
    let mut encore = rouvert;
    assert_eq!(
        upgrade_to_hybrid(&mut encore).unwrap().public_key,
        maj.public_key
    );
}

#[test]
fn une_cle_publique_mal_formee_est_refusee() {
    assert!(RecipientKey::parse(&[0u8; 31]).is_err());
    let mut fausse = vec![0x03u8; HYBRID_PUBLIC_LEN];
    assert!(RecipientKey::parse(&fausse).is_err());
    fausse[0] = HYBRID_TAG;
    assert!(RecipientKey::parse(&fausse).is_ok());
}
