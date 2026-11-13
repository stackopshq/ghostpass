# GhostPass pour Mac

L'application Mac se distribue **hors App Store** : une image disque signée Developer ID,
notariée par Apple, et un flux Sparkle pour les versions suivantes. C'est le même montage
que GhostCal macOS ; ce document note ce qui est propre à GhostPass et ce qui a coûté du
temps à trouver.

Le code vit dans `apps/ios/Mac/` et partage tout le reste avec l'application iOS — modèle,
services, thème. Seules les vues diffèrent : `Ghostpass/Views` est une interface de
téléphone, faite de piles d'écrans et de feuilles ; `Mac/Vues` est une fenêtre à trois
colonnes, avec des menus et des raccourcis.

## Ce qu'il faut sur la machine qui livre

| Quoi | Où |
| --- | --- |
| Certificat **Developer ID Application** | Trousseau de session. Il ne se crée pas par l'API : seul le titulaire du compte peut le demander, depuis Xcode. |
| Profil **GhostPass Mac Developer ID** | `~/Library/Developer/Xcode/UserData/Provisioning Profiles/<uuid>.provisionprofile` |
| Clé privée **Sparkle** | Trousseau de session, compte `ghostpass`. Copie dans OpenBao, `kv/ghostpass/sparkle`. |
| Clé d'API **App Store Connect** | `~/.appstoreconnect/private_keys/AuthKey_TR6QWX32HT.p8`, pour `notarytool`. |

Le profil se crée par l'API, lui :

```bash
POST /v1/profiles
{"data":{"type":"profiles",
  "attributes":{"name":"GhostPass Mac Developer ID","profileType":"MAC_APP_DIRECT"},
  "relationships":{"bundleId":{"data":{"type":"bundleIds","id":"6UTYWHLYWT"}},
                   "certificates":{"data":[{"type":"certificates","id":"<id du Developer ID>"}]}}}}
```

Un profil `MAC_APP_DIRECT` accorde `authentication-services.autofill-credential-provider`,
les groupes d'application et les groupes de trousseau, **sans imposer de clé de bac à
sable** — vérifié le 13 novembre 2026 sur le profil `ab6ee832`. C'est ce qui permet de
garder l'application sandboxée tout en étant fournisseur d'identifiants.

## Livrer

```bash
tools/macos/livrer.sh            # dépose dans build/macos/
```

Le script archive, exporte, fabrique l'image, la notarie, l'agrafe et signe l'appcast. Il
**ne publie rien** : la mise en ligne de l'image et de l'appcast sur `ghostsuite.cloud` est
un geste à part, fait depuis `suite-site`.

### Les trois pièges, dans l'ordre où on les rencontre

1. **Signature automatique.** Elle choisit un profil géré dans le nuage, qui ne contient
   pas le certificat Developer ID de cette machine. L'export échoue sur un message qui ne
   désigne pas sa cause. D'où `CODE_SIGN_STYLE=Manual` et le profil nommé.
2. **`destination` dans `ExportOptions-macos.plist`.** Sans `<string>export</string>`,
   `xcodebuild -exportArchive` essaie de *téléverser* l'archive.
3. **`com.apple.security.get-task-allow`.** Une compilation `Release` ordinaire le pose
   quand même ; le service de notarisation refuse tout paquet qui le porte. Seul
   `-exportArchive` le retire — copier le `.app` depuis l'archive ne suffit pas. Le script
   le vérifie avant de soumettre, pour ne pas découvrir la panne après l'envoi.

## Sparkle

`Mac/MisesAJour.swift` porte le contrôleur ; le menu « Rechercher les mises à jour… » est
sous « À propos », là où macOS le met. Vérification une fois par jour, et **proposition**
seulement : une application qui vend la confidentialité ne remplace pas son binaire sans
qu'on le lui demande (`SUEnableAutomaticChecks` vrai, `SUAutomaticallyUpdate` faux).

La paire Ed25519 est **propre à GhostPass**. L'outil de Sparkle propose d'en partager une
entre toutes les applications d'une maison ; ce serait faire d'une seule fuite le droit de
pousser un binaire à GhostPass *et* à GhostCal. Publique dans `Mac/Info.plist`, privée dans
le trousseau sous le compte `ghostpass` et dans OpenBao sous `kv/ghostpass/sparkle`.

En bac à sable, une application ne peut pas se remplacer elle-même : Sparkle passe par deux
services XPC embarqués dans son cadriciel, nommés dans les `.entitlements`
(`$(PRODUCT_BUNDLE_IDENTIFIER)-spks` et `-spki`) et déclenchés par
`SUEnableInstallerLauncherService`. Sans eux, la recherche marche, le téléchargement aussi,
et l'installation échoue à la fin — le pire ordre possible.

## État au 13 novembre 2026

- Version **1.0 (1)** construite, signée, **notariée et agrafée** : soumission
  `10bbdfba-7953-43d9-85aa-f4deb79abdf0`, acceptée. `spctl` rend
  `source=Notarized Developer ID` sur l'image comme sur l'application qu'elle contient.
- Appcast signé, prêt, **non publié**.
- Reste à faire : l'extension de remplissage `ASCredentialProvider` pour macOS, l'extension
  Safari, et la corbeille (`loadTrash` n'est pas câblée dans la fenêtre).
