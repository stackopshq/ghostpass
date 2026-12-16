import SwiftUI

/// Partager un secret une fois, sans l'écrire dans un message qui restera.
///
/// Le secret est scellé **sur ce Mac** ; le serveur n'en reçoit que le chiffre. La clé
/// vit dans le fragment du lien, que les navigateurs n'envoient jamais au serveur — ce
/// qui veut dire que le lien lui-même est le secret, et qu'il n'a pas à passer par un
/// canal qu'on ne contrôle pas.
///
/// L'écran fait aussi ce que l'iPhone fait : il montre les partages encore en vie et
/// permet de les rappeler. Un partage qu'on ne peut plus révoquer est un secret qui
/// traîne.
struct PartageMac: View {
    @EnvironmentObject private var store: VaultStore
    @Environment(\.dismiss) private var fermer

    @State private var secret = ""
    @State private var heures = 24
    @State private var consultations = 1
    @State private var lien: URL?
    @State private var copie = false

    /// Les durées que propose l'iPhone, aux mêmes valeurs : une heure, un jour, une
    /// semaine, trente jours.
    private let durees: [(LocalizedStringKey, Int)] = [
        ("1 heure", 1), ("1 jour", 24), ("1 semaine", 168), ("30 jours", 720),
    ]

    var body: some View {
        VStack(spacing: 0) {
            Form {
                if let lien {
                    sectionDuLien(lien)
                } else {
                    sectionDuSecret
                }
                if !store.partagesEnCours.isEmpty {
                    sectionDesPartagesEnCours
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if let erreur = store.errorMessage {
                    Text(verbatim: erreur)
                        .font(.footnote)
                        .foregroundStyle(Color.gpDanger)
                        .lineLimit(2)
                }
                Spacer()
                Button(lien == nil ? "Annuler" : "Terminer", role: .cancel) { fermer() }
                    .keyboardShortcut(.cancelAction)
                if lien == nil {
                    Button("Créer le lien") {
                        Task { lien = await store.partager(
                            secret, heures: heures, consultations: consultations,
                            nom: String(localized: "Secret partagé")) }
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(secret.isEmpty || store.isBusy)
                }
            }
            .padding(16)
        }
        .frame(width: 560, height: 520)
        .background(Color.gpBase)
        // Le serveur peut rendre un lien vers un domaine qui n'est pas le sien. La clé
        // n'est alors montrée à personne tant que l'utilisateur n'a pas dit que ce
        // domaine lui convient ; refuser révoque le partage déjà déposé.
        .alert(
            "Envoyer la clé à \(store.destinationAConfirmer ?? "") ?",
            isPresented: Binding(
                get: { store.destinationAConfirmer != nil },
                set: { if !$0 { store.destinationAConfirmer = nil } })
        ) {
            Button("Envoyer") { Task { lien = await store.confirmerLaDestination() } }
            Button("Annuler", role: .cancel) { Task { await store.refuserLaDestination() } }
        } message: {
            Text(
                "Votre serveur a rendu un lien vers un autre domaine. Quiconque ouvre ce lien lit le secret : ne l'acceptez que si ce domaine est bien le vôtre."
            )
        }
    }

    // ─── Créer ────────────────────────────────────────────────────────────────

    @ViewBuilder private var sectionDuSecret: some View {
        Section {
            TextField("", text: $secret, prompt: Text("Le texte à transmettre"), axis: .vertical)
                .lineLimit(5...12)
        } header: {
            Text("Le secret")
        } footer: {
            Text("Il est chiffré sur ce Mac. Le serveur n'en reçoit que le chiffre, jamais la clé.")
                .font(.caption)
                .foregroundStyle(Color.gpMuted)
        }

        Section("Durée de vie") {
            Picker("", selection: $heures) {
                ForEach(durees, id: \.1) { duree in
                    Text(duree.0).tag(duree.1)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }

        Section {
            Stepper(value: $consultations, in: 1...100) {
                Text("\(consultations) consultation(s)")
                    .foregroundStyle(Color.gpInk)
                    .monospacedDigit()
            }
        } header: {
            Text("Consultations")
        } footer: {
            Text(
                "Le lien s'efface une fois ce nombre atteint. Une seule consultation vous dit aussi que quelqu'un d'autre l'a lu avant vous."
            )
            .font(.caption)
            .foregroundStyle(Color.gpMuted)
        }
    }

    // ─── Le lien produit ──────────────────────────────────────────────────────

    @ViewBuilder private func sectionDuLien(_ lien: URL) -> some View {
        Section {
            Text(verbatim: lien.absoluteString)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .foregroundStyle(Color.gpInk)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Clipboard.copy(lien.absoluteString)
                copie = true
            } label: {
                Label(copie ? "Copié" : "Copier le lien", systemImage: "doc.on.doc")
            }
        } header: {
            Text("Le lien")
        } footer: {
            Text(
                "La clé est dans le lien lui-même : quiconque l'a lit le secret. Transmettez-le par un canal de confiance, et il s'effacera tout seul."
            )
            .font(.caption)
            .foregroundStyle(Color.gpMuted)
        }
    }

    // ─── Rappeler ─────────────────────────────────────────────────────────────

    @ViewBuilder private var sectionDesPartagesEnCours: some View {
        Section("Partages en cours") {
            ForEach(store.partagesEnCours) { partage in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: partage.name).foregroundStyle(Color.gpInk)
                        Text(echeance(partage))
                            .font(.caption)
                            .foregroundStyle(Color.gpMuted)
                    }
                    Spacer()
                    Button("Révoquer") {
                        Task { _ = await store.revoquerLePartage(partage) }
                    }
                    .buttonStyle(.link)
                    .foregroundStyle(Color.gpDanger)
                }
            }
        }
    }

    /// L'échéance telle que le serveur l'a rendue, en secondes depuis l'epoch — aucune
    /// conversion ici : deux clients qui convertiraient différemment afficheraient deux
    /// dates pour le même partage.
    private func echeance(_ partage: PartageEnCours) -> String {
        guard let fin = partage.expiresAt else {
            return String(localized: "Sans échéance")
        }
        let date = Date(timeIntervalSince1970: TimeInterval(fin))
        return String(
            localized: "Expire le \(date.formatted(date: .abbreviated, time: .shortened))")
    }
}
