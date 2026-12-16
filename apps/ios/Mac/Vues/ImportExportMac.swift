import SwiftUI
import UniformTypeIdentifiers

/// Faire entrer un coffre, et le faire sortir.
///
/// Les deux sens passent par le sélecteur du système : en bac à sable, l'application ne
/// voit que le fichier désigné, et rien d'autre du disque. C'est la raison d'être du
/// droit `files.user-selected.read-write`, et la seule forme d'accès au disque que cette
/// application ait.
struct ImportMac: View {
    @EnvironmentObject private var store: VaultStore
    @Environment(\.dismiss) private var fermer

    @State private var choisirUnFichier = false
    @State private var trouves: [VaultItem] = []
    @State private var importes: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Importer un coffre")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.gpInk)

            Text(
                "Un fichier CSV exporté depuis Bitwarden, 1Password, ou depuis GhostPass. Rien n'est envoyé tant que vous n'avez pas vu ce qu'il contient."
            )
            .font(.callout)
            .foregroundStyle(Color.gpMuted)
            .fixedSize(horizontal: false, vertical: true)

            if let importes {
                Label(
                    "\(importes) élément(s) importé(s)", systemImage: "checkmark.circle")
                    .foregroundStyle(Color.gpSuccess)
            } else if trouves.isEmpty {
                Button("Choisir un fichier…") { choisirUnFichier = true }
                    .buttonStyle(.borderedProminent)
            } else {
                apercu
            }

            if let erreur = store.errorMessage {
                Text(verbatim: erreur)
                    .font(.footnote)
                    .foregroundStyle(Color.gpDanger)
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button(importes == nil ? "Annuler" : "Terminer", role: .cancel) { fermer() }
                    .keyboardShortcut(.cancelAction)
                if !trouves.isEmpty && importes == nil {
                    Button("Importer \(trouves.count) élément(s)") {
                        Task {
                            importes = await store.importItems(trouves)
                            trouves = []
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isBusy)
                }
            }
        }
        .padding(20)
        .frame(width: 520, height: 420)
        .background(Color.gpBase)
        .fileImporter(
            isPresented: $choisirUnFichier,
            allowedContentTypes: [.commaSeparatedText, .plainText, .text]
        ) { resultat in
            lire(resultat)
        }
        // Le coffre ne doit pas se verrouiller pendant qu'un sélecteur est ouvert : on
        // reviendrait sur un écran de mot de passe, le fichier choisi perdu.
        .onChange(of: choisirUnFichier) { _, ouvert in
            store.unSelecteurDeFichiersEstOuvert = ouvert
        }
        .onDisappear { store.unSelecteurDeFichiersEstOuvert = false }
    }

    private var apercu: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(trouves.count) élément(s) lus dans le fichier")
                .font(.callout)
                .foregroundStyle(Color.gpInk)
            List(Array(trouves.prefix(50).enumerated()), id: \.offset) { _, item in
                HStack(spacing: 8) {
                    Text(verbatim: item.name).foregroundStyle(Color.gpInk)
                    Spacer()
                    if case .login(let connexion) = item.data, !connexion.username.isEmpty {
                        Text(verbatim: connexion.username)
                            .font(.caption)
                            .foregroundStyle(Color.gpMuted)
                    }
                }
            }
            .frame(minHeight: 180)
        }
    }

    private func lire(_ resultat: Result<URL, Error>) {
        store.unSelecteurDeFichiersEstOuvert = false
        switch resultat {
        case .failure(let erreur):
            store.errorMessage = erreur.localizedDescription
        case .success(let url):
            // Le sélecteur rend une URL hors du bac à sable : sans cette parenthèse, la
            // lecture échoue avec une erreur de permission qui ne dit pas pourquoi.
            let autorise = url.startAccessingSecurityScopedResource()
            defer { if autorise { url.stopAccessingSecurityScopedResource() } }
            guard let donnees = try? Data(contentsOf: url) else {
                store.errorMessage = String(localized: "Ce fichier n'a pas pu être lu.")
                return
            }
            trouves = CsvImport.items(String(decoding: donnees, as: UTF8.self))
            if trouves.isEmpty {
                store.errorMessage = String(
                    localized: "Aucune entrée reconnue dans ce fichier.")
            } else {
                store.errorMessage = nil
            }
        }
    }
}

/// Sortir le coffre en clair — et le dire franchement.
///
/// Le mot de passe maître est redemandé avant de préparer le fichier. Ce n'est pas une
/// formalité : un CSV de mots de passe est le document le plus dangereux que cette
/// application puisse produire, et il sort d'une fenêtre qu'on peut avoir laissée
/// ouverte.
struct ExportMac: View {
    @EnvironmentObject private var store: VaultStore
    @Environment(\.dismiss) private var fermer

    @State private var motDePasse = ""
    @State private var document: DocumentCsvMac?
    @State private var enregistrer = false
    @State private var refuse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Exporter le coffre")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.gpInk)

            Label {
                Text(
                    "Le fichier contiendra vos \(store.exportables.count) entrées, mots de passe compris, **en clair**. Il se relit dans n'importe quel gestionnaire — et par n'importe qui."
                )
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.callout)
            .foregroundStyle(Color.gpWarning)

            VStack(alignment: .leading, spacing: 6) {
                Text("Mot de passe maître")
                    .font(.caption)
                    .foregroundStyle(Color.gpMuted)
                    .textCase(.uppercase)
                SecureField("", text: $motDePasse)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(
                        Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radius)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: GP.radius)
                            .strokeBorder(Color.gpBorder, lineWidth: 1))
                    .onSubmit(preparer)
            }

            if refuse {
                Text("Mot de passe incorrect.")
                    .font(.footnote)
                    .foregroundStyle(Color.gpDanger)
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("Annuler", role: .cancel) { fermer() }
                    .keyboardShortcut(.cancelAction)
                Button("Préparer le fichier…", action: preparer)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(motDePasse.isEmpty || store.exportables.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520, height: 340)
        .background(Color.gpBase)
        .fileExporter(
            isPresented: $enregistrer, document: document, contentType: .commaSeparatedText,
            defaultFilename: CsvExport.nomDeFichier()
        ) { _ in
            store.unSelecteurDeFichiersEstOuvert = false
            fermer()
        }
        .onChange(of: enregistrer) { _, ouvert in
            store.unSelecteurDeFichiersEstOuvert = ouvert
        }
        .onDisappear { store.unSelecteurDeFichiersEstOuvert = false }
    }

    private func preparer() {
        guard store.verifyMasterPassword(motDePasse) else {
            refuse = true
            return
        }
        refuse = false
        motDePasse = ""
        document = DocumentCsvMac(texte: CsvExport.texte(store.exportables))
        enregistrer = true
    }
}

/// Le fichier tel que le voit `fileExporter`. Rien n'est écrit sur le disque tant que
/// l'utilisateur n'a pas choisi où : le texte en clair ne traverse aucun fichier
/// temporaire.
struct DocumentCsvMac: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    let texte: String

    init(texte: String) { self.texte = texte }

    init(configuration: ReadConfiguration) throws {
        texte = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(texte.utf8))
    }
}
