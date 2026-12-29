import Foundation

@main
enum CSVSanitizerTests {
    static func main() {
        let dangerousPrefixes: [Character] = ["=", "+", "-", "@", "＝", "＋", "－", "＠"]
        for prefix in dangerousPrefixes {
            expect(CSVSanitizer.cell(String(prefix) + "1+1"), "'" + String(prefix) + "1+1")
        }

        expect(CSVSanitizer.cell(" =1+1"), "' =1+1")
        expect(CSVSanitizer.cell("\t=1+1"), "'\t=1+1")
        expect(CSVSanitizer.cell("\n=1+1"), "\"'\n=1+1\"")
        expect(CSVSanitizer.cell("\r=1+1"), "\"'\r=1+1\"")
        expect(CSVSanitizer.cell("=SUM(1,2)"), "\"'=SUM(1,2)\"")
        expect(CSVSanitizer.cell("a,b"), "\"a,b\"")
        expect(CSVSanitizer.cell("a\"b"), "\"a\"\"b\"")
        expect(CSVSanitizer.cell("普通备注"), "普通备注")
        print("CSV sanitizer tests passed")
    }

    private static func expect(_ actual: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        precondition(actual == expected, "Expected \(expected.debugDescription), got \(actual.debugDescription)", file: file, line: line)
    }
}
