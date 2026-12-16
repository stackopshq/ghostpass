import Foundation

/// Ce que l'application dépose à l'intention de l'extension de remplissage.
///
/// L'extension est un autre processus, avec son propre conteneur : elle ne voit que ce
/// qui a été posé dans le groupe d'applications. On y met ce qu'il faut pour **ouvrir**
/// le coffre — jamais de quoi le déverrouiller sans le mot de passe maître.
///
/// Les blobs ci-dessous ne sont pas des secrets au sens strict : le serveur les détient
/// déjà, et sans la dérivation Argon2id du mot de passe maître ils n'ouvrent rien. Le
/// jeton de session, lui, reste dans le trousseau : celui-là ouvre le compte côté serveur.
enum SharedStore {
    /// Doit correspondre au groupe déclaré dans les deux fichiers `.entitlements`.
    /// Suffixé `.coffre`, et ce n'est pas de la décoration.
    ///
    /// `group.ch.stackops.ghostpass` est **immobilisé** : les identifiants de groupe sont uniques
    /// chez Apple, toutes équipes confondues, et celui-ci a été pris par l'équipe
    /// personnelle lors d'un essai antérieur. Une équipe personnelle ne s'administre pas
    /// sur le portail : l'identifiant n'est pas récupérable, seulement contournable.
    ///
    /// Le symptôme, côté Xcode, était trompeur : « Communication with Apple failed. An
    /// Application Group with Identifier … is not available », suivi de « No profiles
    /// were found ». La première moitié fait croire à une panne de réseau — les serveurs
    /// d'Apple répondaient — et la seconde à un défaut de profil, alors que le profil ne
    /// pouvait pas naître tant que l'habilitation ne se provisionnait pas.
    ///
    /// **Sa forme change avec la plateforme.** macOS exige le préfixe d'équipe là où iOS
    /// veut `group.…`, et c'est le genre d'écart qui ne se voit pas : le conteneur n'est
    /// pas refusé, il est simplement introuvable, `containerURL` rend `nil`, et chacun
    /// travaille dans son coin — l'application dépose un coffre que l'extension ne voit
    /// jamais, et l'extension affiche « aucun identifiant » sur tous les sites.
    ///
    /// Le préfixe est écrit ici parce qu'il n'existe pas d'API pour le lire : les
    /// `.entitlements` l'obtiennent de `$(TeamIdentifierPrefix)`, que seule la compilation
    /// sait développer.
    #if os(macOS)
        static let appGroup = "9WHCJ5W7S6.ch.stackops.ghostpass.coffre"
    #else
        static let appGroup = "group.ch.stackops.ghostpass.coffre"
    #endif

    /// Racine partagée, ou le conteneur privé de l'application si le groupe n'est pas
    /// disponible — sans entitlement, l'application continue de fonctionner seule, et
    /// c'est l'extension qui ne verra rien.
    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first
    }

    /// Vrai quand le groupe est réellement accessible : l'extension ne peut travailler
    /// que dans ce cas, et le dire vaut mieux que de la laisser afficher un coffre vide.
    static var isShared: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil
    }

    /// De quoi rouvrir le coffre : l'adresse du serveur, le compte, et les blobs chiffrés.
    struct Session: Codable, Equatable {
        var serverURL: String
        var email: String
        var kdfParams: String
        var encryptedUserKey: String
        var encryptedPrivateKey: String
    }

    private static var sessionURL: URL? {
        guard let container else { return nil }
        try? FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        return container.appendingPathComponent("session.json")
    }

    static func save(_ session: Session) {
        guard let sessionURL, let data = try? JSONEncoder().encode(session) else { return }
        try? data.write(to: sessionURL, options: [.atomic, .completeFileProtection])
        exclureDesSauvegardes(sessionURL)
    }

    static func load() -> Session? {
        guard let sessionURL, let data = try? Data(contentsOf: sessionURL) else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
    }

    static func clear() {
        guard let sessionURL else { return }
        try? FileManager.default.removeItem(at: sessionURL)
    }
}

/// Écarte un fichier des sauvegardes iCloud et iTunes.
///
/// Le trousseau est en « cet appareil seulement » : la décision de ne rien laisser sortir
/// de l'appareil était donc déjà prise, mais elle ne valait que pour lui. Ces fichiers-ci
/// portent l'adresse du serveur, le compte, les paramètres de dérivation et le coffre
/// chiffré — de quoi attaquer le mot de passe maître hors ligne, sans limite de débit et
/// **sans jamais toucher l'appareil**, à partir d'une seule sauvegarde. Rien n'est perdu à
/// les exclure : ils se reconstituent depuis le serveur.
func exclureDesSauvegardes(_ url: URL) {
    var valeurs = URLResourceValues()
    valeurs.isExcludedFromBackup = true
    var mutable = url
    try? mutable.setResourceValues(valeurs)
}
