/// Raggio in punti di un disco alla distanza misurata, con l'immagine che riempie la vista.
/// Se la scala è corretta, il cerchio disegnato coincide con il bordo del disco.
public func discRadiusOnScreen(distanceMM: Double, fx: Double, imageWidth: Double, imageHeight: Double,
                               viewWidth: Double, viewHeight: Double, discDiameterMM: Double = 450) -> Double {
    let fill = max(viewWidth / imageWidth, viewHeight / imageHeight)
    return discDiameterMM / 2 / distanceMM * fx * fill
}
