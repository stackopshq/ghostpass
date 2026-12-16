// Fabrique l'icône macOS à partir de l'icône iOS.
//
// Les deux systèmes ne veulent pas la même image. iOS prend un carré plein et le masque
// lui-même ; macOS attend une **tuile** aux coins arrondis, posée au centre d'une toile
// transparente avec une marge et une ombre portée. Donner le carré d'iOS à macOS produit
// un carré à angles vifs qui jure avec tout le Dock — et ne pas donner d'image du tout
// produit ce qu'on a eu : l'icône générique, celle d'une application sans identité.
//
// Les proportions sont celles de la grille d'Apple depuis Big Sur, et celles qu'emploie
// déjà GhostCal macOS : une tuile de 824 points sur une toile de 1024, coins de 185,4.
//
//   swift tools/macos/icone-mac.swift <source-1024.png> <dossier-de-sortie>
//
// Les fichiers produits portent les noms que référence `Contents.json` du catalogue.

import AppKit
import CoreGraphics
import ImageIO
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(
        Data("usage : icone-mac.swift <source-1024.png> <dossier-de-sortie>\n".utf8))
    exit(2)
}
let source = URL(fileURLWithPath: arguments[1])
let destination = URL(fileURLWithPath: arguments[2])

guard let origine = NSImage(contentsOf: source),
    let carre = origine.cgImage(forProposedRect: nil, context: nil, hints: nil)
else {
    FileHandle.standardError.write(Data("source illisible : \(source.path)\n".utf8))
    exit(1)
}

/// La toile complète, en points de la grille d'Apple.
let toile: CGFloat = 1024
/// La tuile elle-même, et son rayon. Tout le reste est de la marge.
let tuile: CGFloat = 824
let rayon: CGFloat = 185.4

func rendre(taille: Int) -> CGImage? {
    let echelle = CGFloat(taille) / toile
    guard
        let contexte = CGContext(
            data: nil, width: taille, height: taille, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }

    contexte.interpolationQuality = .high

    let marge = (toile - tuile) / 2 * echelle
    let cote = tuile * echelle
    // L'ombre est décalée vers le bas : sur un Dock, la lumière vient d'en haut, et une
    // ombre centrée donne l'impression d'une image qui flotte sans se poser.
    let rect = CGRect(x: marge, y: marge + 8 * echelle, width: cote, height: cote)

    contexte.saveGState()
    contexte.setShadow(
        offset: CGSize(width: 0, height: -10 * echelle), blur: 20 * echelle,
        color: CGColor(gray: 0, alpha: 0.28))
    let chemin = CGPath(
        roundedRect: rect, cornerWidth: rayon * echelle, cornerHeight: rayon * echelle,
        transform: nil)
    contexte.addPath(chemin)
    contexte.setFillColor(CGColor(gray: 1, alpha: 1))
    contexte.fillPath()
    contexte.restoreGState()

    // Le dessin est rogné par la tuile : l'icône d'iOS va jusqu'aux bords, et sans cette
    // découpe ses angles dépasseraient des coins arrondis.
    contexte.saveGState()
    contexte.addPath(chemin)
    contexte.clip()
    contexte.draw(carre, in: rect)
    contexte.restoreGState()

    return contexte.makeImage()
}

let tailles = [16, 32, 64, 128, 256, 512, 1024]
for taille in tailles {
    guard let image = rendre(taille: taille) else {
        FileHandle.standardError.write(Data("rendu impossible en \(taille)\n".utf8))
        exit(1)
    }
    let fichier = destination.appendingPathComponent("AppIcon-mac-\(taille).png")
    guard
        let sortie = CGImageDestinationCreateWithURL(
            fichier as CFURL, "public.png" as CFString, 1, nil)
    else {
        FileHandle.standardError.write(Data("écriture impossible : \(fichier.path)\n".utf8))
        exit(1)
    }
    CGImageDestinationAddImage(sortie, image, nil)
    guard CGImageDestinationFinalize(sortie) else {
        FileHandle.standardError.write(Data("écriture inachevée : \(fichier.path)\n".utf8))
        exit(1)
    }
    print("\(taille) px → \(fichier.lastPathComponent)")
}
