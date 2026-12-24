import XCTest
@testable import VBTCore

final class RingTests: XCTestCase {
    /// Immagine verticale 1440x1920 che riempie una vista 402x874: comanda l'altezza, 874/1920 = 0,45521.
    /// Raggio nell'immagine: 225/3140*1326,9 = 95,08 px, quindi 43,28 punti.
    func testRingFollowsAspectFillOnTallScreen() {
        let r = discRadiusOnScreen(distanceMM: 3140, fx: 1326.9, imageWidth: 1440, imageHeight: 1920,
                                   viewWidth: 402, viewHeight: 874)
        XCTAssertEqual(r, 43.28, accuracy: 0.01)
    }

    /// Vista piu' larga dell'immagine: comanda la larghezza, 1440/1440 = 1.
    func testRingFollowsAspectFillOnWideScreen() {
        let r = discRadiusOnScreen(distanceMM: 3140, fx: 1326.9, imageWidth: 1440, imageHeight: 1920,
                                   viewWidth: 1440, viewHeight: 1000)
        XCTAssertEqual(r, 95.08, accuracy: 0.01)
    }
}
