import AppKit
import AuthenticationServices
import SwiftUI

/// Le remplissage automatique sur un Mac.
///
/// Depuis macOS 14, Safari — et les navigateurs qui passent par le système — vont
/// chercher les identifiants auprès des **fournisseurs** déclarés, exactement comme sur
/// un iPhone. Sans cette cible, GhostPass n'apparaît nulle part dans
/// Réglages Système › Mots de passe, et l'utilisateur recopie ses mots de passe à la
/// main dans l'application d'à côté — ce qui les fait passer par le presse-papiers, soit
/// le seul endroit que ce produit existe pour éviter.
///
/// L'extension est un processus séparé, à durée de vie courte. Elle ne parle pas au
/// serveur : elle lit le coffre déposé dans le groupe d'applications et les clés rangées
/// au trousseau, et redemande le mot de passe maître — ou Touch ID. C'est le même
/// `AutoFillStore` que sur l'iPhone, qui ne dépend d'aucun cadriciel d'interface.
final class FournisseurDIdentifiants: ASCredentialProviderViewController {
    private let store = AutoFillStore()

    /// L'utilisateur a choisi GhostPass dans le menu de remplissage.
    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        store.domains = serviceIdentifiers.map(\.identifier)
        presenter()
    }

    /// Le système espère un identifiant sans rien afficher. Le coffre est verrouillé :
    /// il faut du monde à l'écran, et le dire vaut mieux qu'échouer sans motif.
    override func provideCredentialWithoutUserInteraction(
        for credentialRequest: any ASCredentialRequest
    ) {
        extensionContext.cancelRequest(
            withError: NSError(
                domain: ASExtensionErrorDomain,
                code: ASExtensionError.userInteractionRequired.rawValue))
    }

    /// Le pendant de `prepareCredentialList` pour un champ de code à usage unique.
    override func prepareOneTimeCodeCredentialList(
        for serviceIdentifiers: [ASCredentialServiceIdentifier]
    ) {
        store.demande = .codeAUsageUnique
        store.domains = serviceIdentifiers.map(\.identifier)
        presenter()
    }

    /// Après le refus ci-dessus : cette fois l'interface a le droit de paraître.
    ///
    /// Le type de l'identité désigne la nature de la demande — s'y tromper ferait
    /// répondre un mot de passe à un champ de code.
    override func prepareInterfaceToProvideCredential(
        for credentialRequest: any ASCredentialRequest
    ) {
        if let identite = credentialRequest.credentialIdentity as? ASPasswordCredentialIdentity {
            store.demande = .motDePasse
            store.requested = identite.recordIdentifier
            store.domains = [identite.serviceIdentifier.identifier]
        } else if let identite = credentialRequest.credentialIdentity
            as? ASOneTimeCodeCredentialIdentity
        {
            store.demande = .codeAUsageUnique
            store.requested = identite.recordIdentifier
            store.domains = [identite.serviceIdentifier.identifier]
        }
        presenter()
    }

    private func presenter() {
        store.onCancel = { [weak self] in
            self?.extensionContext.cancelRequest(
                withError: NSError(
                    domain: ASExtensionErrorDomain,
                    code: ASExtensionError.userCanceled.rawValue))
        }
        store.onPick = { [weak self] identifiant, motDePasse in
            self?.extensionContext.completeRequest(
                withSelectedCredential: ASPasswordCredential(
                    user: identifiant, password: motDePasse))
        }
        store.onPickCode = { [weak self] code in
            // Une autre méthode de complétion, pas la même que pour un mot de passe :
            // `completeRequest(withSelectedCredential:)` laisserait la requête sans
            // réponse, et le champ vide.
            self?.extensionContext.completeOneTimeCodeRequest(
                using: ASOneTimeCodeCredential(code: code))
        }

        // L'extension est un autre processus : elle relit les mêmes préférences pour ne
        // pas surgir en plein Safari dans un thème ou une langue que l'utilisateur a
        // justement écartés.
        let prefs = Preferences.shared
        let racine = NSHostingController(
            rootView: RemplissageMac()
                .environmentObject(store)
                .environmentObject(prefs)
                .preferredColorScheme(prefs.colorScheme)
                .environment(\.locale, prefs.locale ?? Locale.autoupdatingCurrent))

        addChild(racine)
        racine.view.frame = view.bounds
        racine.view.autoresizingMask = [.width, .height]
        view.addSubview(racine.view)
    }
}
