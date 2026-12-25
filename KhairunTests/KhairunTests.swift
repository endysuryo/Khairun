import XCTest
@testable import Khairun

final class KhairunTests: XCTestCase {
    func testProjectDecodingBackwardCompatibility() throws {
        let json = """
        {
            "name": "Demo",
            "path": "/tmp",
            "command": "echo ok"
        }
        """
        let data = Data(json.utf8)
        let project = try JSONDecoder().decode(Project.self, from: data)
        XCTAssertEqual(project.name, "Demo")
        XCTAssertEqual(project.env, [:])
        XCTAssertFalse(project.autoStart)
        XCTAssertNil(project.port)
    }
}
