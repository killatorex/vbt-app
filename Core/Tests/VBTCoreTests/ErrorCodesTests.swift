import XCTest
@testable import VBTCore

final class ErrorCodesTests: XCTestCase {
    func testSingleError() {
        XCTAssertEqual(errorCodes(NSError(domain: "AVFoundationErrorDomain", code: -11800)),
                       "AVFoundationErrorDomain -11800")
    }

    func testIncludesUnderlyingErrors() {
        let cause = NSError(domain: "NSOSStatusErrorDomain", code: -16364)
        let error = NSError(domain: "AVFoundationErrorDomain", code: -11800, userInfo: [NSUnderlyingErrorKey: cause])
        XCTAssertEqual(errorCodes(error), "AVFoundationErrorDomain -11800 › NSOSStatusErrorDomain -16364")
    }
}
