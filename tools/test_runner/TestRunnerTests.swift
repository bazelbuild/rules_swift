// Copyright 2026 The Bazel Authors. All rights reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//    http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import Foundation
import Testing
import XCTest
import tools_test_runner_test_runner

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#else
  #error("Unsupported platform")
#endif

#if os(Linux)
  class SampleBaseTestCase: XCTestCase {
    func testInheritedFromBase() {
      SampleDiscoveredTestCase.executedMethods.withLock {
        _ = $0.insert("\(type(of: self)).testInheritedFromBase")
      }
    }

    func testOverriddenBySubclass() {
      SampleDiscoveredTestCase.executedMethods.withLock {
        _ = $0.insert("\(type(of: self)).testOverriddenBySubclass:Base")
      }
    }
  }

  final class SampleDiscoveredTestCase: SampleBaseTestCase {
    static let executedMethods = Locked<Set<String>>([])

    func testSyncMethod() {
      Self.executedMethods.withLock { _ = $0.insert("testSyncMethod") }
    }

    func testSyncThrowsMethod() throws {
      Self.executedMethods.withLock { _ = $0.insert("testSyncThrowsMethod") }
    }

    func testAsyncMethod() async {
      Self.executedMethods.withLock { _ = $0.insert("testAsyncMethod") }
    }

    func testAsyncThrowsMethod() async throws {
      Self.executedMethods.withLock { _ = $0.insert("testAsyncThrowsMethod") }
    }

    override func testOverriddenBySubclass() {
      Self.executedMethods.withLock {
        _ = $0.insert("\(type(of: self)).testOverriddenBySubclass:Derived")
      }
    }

    func testWithParameter(_ value: Int) {
      XCTFail("Method with parameter should not be discovered: \(value)")
    }

    func testWithReturnValue() -> Int {
      XCTFail("Method with return value should not be discovered")
      return 0
    }

    private func testPrivateMethod() {
      XCTFail("Private method should not be discovered")
    }

    func helperNotATest() {
      XCTFail("Non-test method should not be discovered")
    }
  }

  extension SampleDiscoveredTestCase {
    func testExtensionMethod() {
      Self.executedMethods.withLock { _ = $0.insert("testExtensionMethod") }
    }

    func testExtensionAsyncMethod() async {
      Self.executedMethods.withLock { _ = $0.insert("testExtensionAsyncMethod") }
    }
  }

  class SampleGenericTestCase<T>: XCTestCase {
    func testGenericMethod() {
      XCTFail("Generic XCTestCase subclass should not be discovered")
    }
  }

  class SampleNonTestCase {
    func testNotAnXCTestCase() {}
  }
#endif

private struct DummyTestItem: Testable, Equatable {
  var testIdentifier: String
}

struct TestRunnerTests {
  @Test func `string interpolation XML escaping`() {
    let plain = "normal_identifier_123"
    #expect("\(xmlEscaping: plain)" == "normal_identifier_123")

    let special = #"a < b && c > d || "quoted" == 'single'"#
    #expect(
      "<msg attr=\"\(xmlEscaping: special)\"/>"
        == "<msg attr=\"a &lt; b &amp;&amp; c &gt; d || &quot;quoted&quot; == &apos;single&apos;\"/>"
    )

    let empty = ""
    #expect("\(xmlEscaping: empty)" == "")
  }

  @Test func `JSON encoding and decoding round-trip`() throws {
    let original: JSON = [
      "nullVal": nil,
      "boolTrue": true,
      "boolFalse": false,
      "intVal": 42,
      "minIntVal": .number(Int.min),
      "floatVal": 348956.52160425,
      "stringVal": "hello \"swift\"",
      "arrayVal": [1, "two", false, nil],
    ]

    let data = try original.encodedData
    let decoded = try JSON(byDecoding: data)

    guard case .object(let dict) = decoded else {
      Issue.record("Expected top-level JSON object")
      return
    }
    if case .null = dict["nullVal"] {} else { Issue.record("Expected nullVal to be .null") }
    if case .bool(true) = dict["boolTrue"] {} else { Issue.record("Expected boolTrue == true") }
    if case .bool(false) = dict["boolFalse"] {} else { Issue.record("Expected boolFalse == false") }
    if case .number(let n) = dict["intVal"] {
      #expect(n.intValue == 42)
    } else {
      Issue.record("Expected intVal number")
    }
    if case .number(let minN) = dict["minIntVal"] {
      #expect(minN.intValue == Int.min)
    } else {
      Issue.record("Expected minIntVal number")
    }
    if case .number(let d) = dict["floatVal"] {
      #expect(abs(d.doubleValue - 348956.52160425) < 1e-6)
    } else {
      Issue.record("Expected floatVal number")
    }
    if case .string(let s) = dict["stringVal"] {
      #expect(s == "hello \"swift\"")
    } else {
      Issue.record("Expected stringVal")
    }
    if case .array(let arr) = dict["arrayVal"] {
      #expect(arr.count == 4)
    } else {
      Issue.record("Expected arrayVal")
    }
  }

  @Test func `Locked mutates value safely`() {
    let locked = Locked([1, 2])
    #expect(locked.value == [1, 2])

    let count = locked.withLock { array -> Int in
      array.append(3)
      return array.count
    }
    #expect(count == 3)
    #expect(locked.value == [1, 2, 3])
  }

  @Test func `ShardingFilteringTestCollector default, sharded, and filtered behavior`() throws {
    let items = [
      DummyTestItem(testIdentifier: "SuiteA/test1"),
      DummyTestItem(testIdentifier: "SuiteA/test2"),
      DummyTestItem(testIdentifier: "SuiteB/test1"),
      DummyTestItem(testIdentifier: "SuiteA/test3"),
    ]

    var defaultCollector = try ShardingFilteringTestCollector<DummyTestItem>(environment: [:])
    #expect(!defaultCollector.willShardOrFilter)
    for item in items {
      defaultCollector.addTest(item)
    }
    #expect(defaultCollector.testsInCurrentShard == items)

    let statusFileURL = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString
    )
    defer { try? FileManager.default.removeItem(at: statusFileURL) }

    var shardedCollector = try ShardingFilteringTestCollector<DummyTestItem>(environment: [
      "TEST_TOTAL_SHARDS": "2",
      "TEST_SHARD_INDEX": "1",
      "TEST_SHARD_STATUS_FILE": statusFileURL.path,
      "TESTBRIDGE_TEST_ONLY": "^SuiteA/",
    ])
    #expect(shardedCollector.willShardOrFilter)
    #expect(FileManager.default.fileExists(atPath: statusFileURL.path))
    for item in items {
      shardedCollector.addTest(item)
    }
    // Matching items are SuiteA/test1 (idx 0 -> shard 0), SuiteA/test2 (idx 1 -> shard 1),
    // SuiteA/test3 (idx 2 -> shard 0). SuiteB/test1 is filtered out without advancing the shard!
    #expect(shardedCollector.testsInCurrentShard == [DummyTestItem(testIdentifier: "SuiteA/test2")])
  }

  @Test func `ShardingFilteringTestCollector.addTests assigns shards independently of input order`()
    throws
  {
    let items = (0..<20).map { DummyTestItem(testIdentifier: "Suite/test\($0)()") }
    let shardCount = 3
    var shardsByTest: [String: [Int]] = [:]
    for shardIndex in 0..<shardCount {
      // Each shard sees the tests in a different order, as happens when swift-testing lists them
      // from a `Set` in separate processes.
      var collector = try ShardingFilteringTestCollector<DummyTestItem>(environment: [
        "TEST_TOTAL_SHARDS": String(shardCount),
        "TEST_SHARD_INDEX": String(shardIndex),
      ])
      collector.addTests(items.shuffled())
      for item in collector.testsInCurrentShard {
        shardsByTest[item.testIdentifier, default: []].append(shardIndex)
      }
    }
    #expect(shardsByTest.count == items.count)
    #expect(shardsByTest.values.allSatisfy { $0.count == 1 })
  }

  @Test func `ShardingFilteringTestCollector rejects invalid environment variables`() {
    #expect(throws: (any Error).self) {
      try ShardingFilteringTestCollector<DummyTestItem>(environment: [
        "TEST_TOTAL_SHARDS": "2",
        "TEST_SHARD_INDEX": "2",
      ])
    }

    #expect(throws: (any Error).self) {
      try ShardingFilteringTestCollector<DummyTestItem>(environment: [
        "TESTBRIDGE_TEST_ONLY": "[unclosed_regex"
      ])
    }
  }

  @Test func `ShardingFilteringTestCollector.createShardStatusFile creates status file when set`()
    throws
  {
    // No-op when `TEST_SHARD_STATUS_FILE` is absent.
    try ShardingFilteringTestCollector<DummyTestItem>.createShardStatusFile(environment: [:])

    let statusFileURL = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString
    )
    defer { try? FileManager.default.removeItem(at: statusFileURL) }

    #expect(!FileManager.default.fileExists(atPath: statusFileURL.path))
    try ShardingFilteringTestCollector<DummyTestItem>.createShardStatusFile(environment: [
      "TEST_SHARD_STATUS_FILE": statusFileURL.path
    ])
    #expect(FileManager.default.fileExists(atPath: statusFileURL.path))
  }

  @Test(
    arguments: [
      // Schema < 6.3: `isKnown` is a required boolean and there is no `isFailure`.
      (["isKnown": false], false, true),
      (["isKnown": true], true, true),
      // Schema 6.3 and 6.4: `isFailure` and `severity` are present.
      (["isKnown": false, "severity": "error", "isFailure": true], false, true),
      (["isKnown": false, "severity": "warning", "isFailure": false], false, false),
      // Schema >= 6.5: `isKnown` is omitted for unknown issues and may be a comment string.
      (["severity": "error", "isFailure": true], false, true),
      (["isKnown": "flaky on Linux", "severity": "error", "isFailure": false], true, false),
      (["isKnown": true, "severity": "error", "isFailure": false], true, false),
    ] as [([String: JSON], Bool, Bool)]
  )
  func `SwiftTestingRunner classifies issues across JSON schema versions`(
    issue: [String: JSON], isKnown: Bool, isFailing: Bool
  ) {
    #expect(SwiftTestingRunner.isKnownIssue(issue) == isKnown)
    #expect(SwiftTestingRunner.isFailingIssue(issue) == isFailing)
  }

  @Test(
    arguments: [
      // Schema < 6.5: use the `fail` message that swift-testing prints to the console.
      (
        [
          "issue": ["isKnown": false],
          "messages": [
            ["symbol": "fail", "text": "Expectation failed: 1 == 2"],
            ["symbol": "details", "text": "1 == 2 \u{2192} false"],
          ],
        ],
        "Expectation failed: 1 == 2"
      ),
      // Schema >= 6.5: no `messages`, so build the reason from the structured fields.
      (
        [
          "issue": [
            "severity": "error",
            "isFailure": true,
            "expression": ["sourceCode": "1 == 2", "value": "false"],
          ],
          "sourceLocation": [
            "filePath": "foo/bar/FailingTest.swift",
            "fileID": "Module/FailingTest.swift",
            "line": 4,
            "column": 3,
          ],
          "comments": ["math is broken"],
        ],
        "Issue recorded at FailingTest.swift:4:3: Expectation failed: 1 == 2 - math is broken"
      ),
      (
        ["issue": ["severity": "error", "isFailure": true, "error": ["description": "MyError()"]]],
        "Issue recorded: Caught error: MyError()"
      ),
    ] as [([String: JSON], String)]
  )
  func `SwiftTestingRunner failure reasons across JSON schema versions`(
    payload: [String: JSON], expectedReason: String
  ) {
    #expect(SwiftTestingRunner.failureReason(for: payload) == expectedReason)
  }

  @Test(
    arguments: [
      // Schema < 6.5: the lines are the `difference` and `details` messages after the `fail`
      // message, nested by `_indentation` when the experimental field is present.
      (
        [
          "issue": ["isKnown": false],
          "messages": [
            ["symbol": "fail", "text": "Expectation failed: a == b"],
            ["symbol": "difference", "text": "inserted [3], removed [2]"],
            ["symbol": "details", "text": "arrays differ"],
            ["symbol": "details", "text": "a == b \u{2192} false"],
            ["symbol": "details", "text": "a \u{2192} [1, 2]", "_indentation": 1],
            ["symbol": "details", "text": "b \u{2192} [1, 3]", "_indentation": 1],
          ],
        ],
        [
          "  inserted [3], removed [2]",
          "  arrays differ",
          "  a == b \u{2192} false",
          "    a \u{2192} [1, 2]",
          "    b \u{2192} [1, 3]",
        ]
      ),
      // Messages before the `fail` message and with other symbols are not details, and a
      // multi-line message becomes one line per line of text.
      (
        [
          "issue": ["isKnown": false],
          "messages": [
            ["symbol": "details", "text": "not about this issue"],
            ["symbol": "fail", "text": "Expectation failed: s.isEmpty"],
            ["symbol": "default", "text": "not a detail"],
            ["symbol": "details", "text": "s \u{2192} line one\nline two"],
          ],
        ],
        ["  s \u{2192} line one", "  line two"]
      ),
      // `_indentation` is bounded so that a negative or huge value cannot crash the runner.
      (
        [
          "issue": ["isKnown": false],
          "messages": [
            ["symbol": "fail", "text": "Expectation failed: a == b"],
            ["symbol": "details", "text": "negative", "_indentation": -3],
            ["symbol": "details", "text": "huge", "_indentation": .number(Int.max)],
          ],
        ],
        [
          "  negative",
          String(repeating: "  ", count: 1 + SwiftTestingRunner.maximumDetailIndentation) + "huge",
        ]
      ),
      (
        [
          "issue": ["isKnown": false],
          "messages": [["symbol": "fail", "text": "Caught error: MyError()"]],
        ],
        []
      ),
      // Schema >= 6.5: no `messages`, so render the expression tree. Expressions whose value reads
      // the same as their source code are left out, and ones without a value were not evaluated.
      (
        [
          "issue": [
            "severity": "error",
            "isFailure": true,
            "expression": [
              "sourceCode": "a.count == 2 && b",
              "value": "false",
              "children": [
                [
                  "sourceCode": "a.count == 2",
                  "value": "false",
                  "children": [
                    [
                      "sourceCode": "a.count",
                      "value": "3",
                      "children": [["sourceCode": "a", "value": "[1, 2, 3]"]],
                    ],
                    ["sourceCode": "2", "value": "2"],
                  ],
                ],
                ["sourceCode": "b"],
              ],
            ],
          ],
          "comments": ["already in the reason"],
        ],
        [
          "  a.count == 2 && b \u{2192} false",
          "    a.count == 2 \u{2192} false",
          "      a.count \u{2192} 3",
          "        a \u{2192} [1, 2, 3]",
          "    b \u{2192} <not evaluated>",
        ]
      ),
      (
        ["issue": ["severity": "error", "isFailure": true, "error": ["description": "MyError()"]]],
        []
      ),
    ] as [([String: JSON], [String])]
  )
  func `SwiftTestingRunner failure details across JSON schema versions`(
    payload: [String: JSON], expectedDetails: [String]
  ) {
    #expect(SwiftTestingRunner.failureDetails(for: payload) == expectedDetails)
  }

  @Test func `XUnitTestRecorder tracks issues and writes XML`() throws {
    let recorder = XUnitTestRecorder()
    #expect(!recorder.didTestsRun)
    #expect(!recorder.hasFailure)

    let clock = ContinuousClock()
    let start = clock.now
    let end = start.advanced(by: .milliseconds(250))

    recorder.recordTestStarted(nameComponents: ["MySuite<1>", "testPass"], time: start)
    recorder.recordTestIssue(
      nameComponents: ["MySuite<1>", "testPass"],
      issue: RecordedIssue(kind: .skipped, reason: "skipped \"reason\"")
    )
    recorder.recordTestEnded(nameComponents: ["MySuite<1>", "testPass"], time: end)
    #expect(recorder.didTestsRun)
    #expect(!recorder.hasFailure)

    recorder.recordTestStarted(nameComponents: ["MySuite<1>", "testFail&Error"], time: start)
    recorder.recordTestIssue(
      nameComponents: ["MySuite<1>", "testFail&Error"],
      issue: RecordedIssue(kind: .failure, reason: "expected 1 < 2 & 'ok'")
    )
    recorder.recordTestEnded(nameComponents: ["MySuite<1>", "testFail&Error"], time: end)
    #expect(recorder.hasFailure)

    recorder.recordTestStarted(nameComponents: ["MySuite<1>", "testFailWithDetails"], time: start)
    recorder.recordTestIssue(
      nameComponents: ["MySuite<1>", "testFailWithDetails"],
      issue: RecordedIssue(
        kind: .failure,
        reason: "Expectation failed: a < b",
        details: ["  a < b \u{2192} false", "    a \u{2192} \"x\" & 'y'"])
    )
    recorder.recordTestEnded(nameComponents: ["MySuite<1>", "testFailWithDetails"], time: end)

    let xmlURL = FileManager.default.temporaryDirectory.appendingPathComponent(
      "\(UUID().uuidString).xml"
    )
    defer { try? FileManager.default.removeItem(at: xmlURL) }

    try recorder.writeXML(environment: ["XML_OUTPUT_FILE": xmlURL.path])

    let xml = try String(contentsOf: xmlURL, encoding: .utf8)
    #expect(xml.contains("<testsuite name=\"MySuite&lt;1&gt;\" status=\"run\""))
    #expect(
      xml.contains(
        "<testcase name=\"testPass\" status=\"run\" result=\"completed\" time=\"0.250\">")
    )
    #expect(xml.contains("<skipped message=\"skipped &quot;reason&quot;\"/>"))
    #expect(
      xml.contains(
        "<failure message=\"expected 1 &lt; 2 &amp; &apos;ok&apos;\"/>"
      )
    )
    // Details go in the element's text, below a copy of the reason and without added whitespace.
    #expect(
      xml.contains(
        """
        <failure message="Expectation failed: a &lt; b">Expectation failed: a &lt; b
          a &lt; b \u{2192} false
            a \u{2192} &quot;x&quot; &amp; &apos;y&apos;</failure>
        """
      )
    )
  }

  @Test func `XUnitTestRecorder writes escaped properties in sorted order`() throws {
    let recorder = XUnitTestRecorder()
    let clock = ContinuousClock()
    let start = clock.now
    let end = start.advanced(by: .milliseconds(100))

    // Properties recorded before `recordTestStarted` (e.g. during async Swift Testing runs)
    // must be preserved when `recordTestStarted` is processed.
    recorder.recordTestProperty(
      nameComponents: ["Suite", "testWithProps()"],
      name: "custom&key",
      value: "a < \"b\" & 'c'"
    )
    recorder.recordTestStarted(nameComponents: ["Suite", "testWithProps()"], time: start)
    recorder.recordTestProperty(
      nameComponents: ["Suite", "testWithProps()"],
      name: "line",
      value: "42"
    )
    recorder.recordTestProperty(
      nameComponents: ["Suite", "testWithProps()"],
      name: "file",
      value: "foo/bar/MyTests.swift"
    )
    recorder.recordTestEnded(nameComponents: ["Suite", "testWithProps()"], time: end)

    let xmlURL = FileManager.default.temporaryDirectory.appendingPathComponent(
      "\(UUID().uuidString).xml"
    )
    defer { try? FileManager.default.removeItem(at: xmlURL) }

    try recorder.writeXML(environment: ["XML_OUTPUT_FILE": xmlURL.path])

    let xml = try String(contentsOf: xmlURL, encoding: .utf8)
    let expectedProperties = """
            <properties>
              <property name="custom&amp;key" value="a &lt; &quot;b&quot; &amp; &apos;c&apos;"/>
              <property name="file" value="foo/bar/MyTests.swift"/>
              <property name="line" value="42"/>
            </properties>
      """
    #expect(xml.contains(expectedProperties))
  }

  @Test(
    arguments: [
      (
        [
          "sourceLocation": [
            "filePath": "devtools/swift/MyTests.swift",
            "line": 17,
          ]
        ],
        "devtools/swift/MyTests.swift",
        17
      ),
      (
        [
          "sourceLocation": [
            "_filePath": "devtools/swift/LegacyTests.swift",
            "line": 99,
          ]
        ],
        "devtools/swift/LegacyTests.swift",
        99
      ),
    ] as [([String: JSON], String, Int)]
  )
  func `SwiftTestingRunner extracts sourceLocation across schema versions`(
    payload: [String: JSON], expectedFile: String, expectedLine: Int
  ) {
    let location = SwiftTestingRunner.sourceLocation(for: payload)
    #expect(location?.file == expectedFile)
    #expect(location?.line == expectedLine)
  }

  @Test func `SwiftTestingRunner sourceLocation returns nil when missing or empty`() {
    #expect(SwiftTestingRunner.sourceLocation(for: [:]) == nil)
    #expect(
      SwiftTestingRunner.sourceLocation(for: [
        "sourceLocation": ["filePath": "", "line": 10]
      ]) == nil
    )
  }

  @Test func `SwiftTestingRunner extracts tags and parses SWIFT_TESTING_RUN_TAGS_ONLY`() {
    #expect(
      SwiftTestingRunner.tags(for: ["tags": ["alpha", "beta"]]) == ["alpha", "beta"]
    )
    #expect(
      SwiftTestingRunner.tags(for: ["_tags": [".fuzzTest", ".Suite.legacy", ".", ""]])
        == ["fuzzTest", "Suite.legacy"]
    )
    #expect(SwiftTestingRunner.tags(for: [:]).isEmpty)

    #expect(SwiftTestingRunner.requiredTags(from: [:]).isEmpty)
    #expect(SwiftTestingRunner.requiredTags(from: ["SWIFT_TESTING_RUN_TAGS_ONLY": ""]).isEmpty)
    #expect(
      SwiftTestingRunner.requiredTags(
        from: ["SWIFT_TESTING_RUN_TAGS_ONLY": " foo , .bar , .Suite.baz , . , "]
      ) == ["foo", "bar", "Suite.baz"]
    )

    guard
      case .object(let withoutTags) = SwiftTestingRunner.listTestsConfiguration(requireTags: false),
      case .object(let withTags) = SwiftTestingRunner.listTestsConfiguration(requireTags: true)
    else {
      Issue.record("Expected listTestsConfiguration to return a JSON object")
      return
    }
    #expect(withoutTags["eventStreamVersion"] == nil)
    #if compiler(<6.4)
      #expect(withTags["eventStreamVersion"] == .number(0))
    #else
      #expect(withTags["eventStreamVersion"] == nil)
    #endif
  }

  @Test func `swift_test_record_property C ABI symbol is dynamically resolvable`() throws {
    #if os(Linux)
      let rtldDefault = UnsafeMutableRawPointer(bitPattern: 0)
    #else
      let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
    #endif
    let symbol = try #require(dlsym(rtldDefault, "swift_test_record_property"))
    typealias RecordPropertyFn =
      @convention(c) (
        UnsafePointer<CChar>, UnsafePointer<CChar>, UnsafePointer<CChar>
      ) -> Void
    let recordProperty = unsafeBitCast(symbol, to: RecordPropertyFn.self)

    recordProperty(
      "DynamicSymbolSuite/dynamicSymbolTest()/Test.swift:1:1",
      "custom_key",
      "custom_value"
    )

    let properties = XUnitTestRecorder.shared.recordedProperties(
      for: ["DynamicSymbolSuite", "dynamicSymbolTest()"]
    )
    #expect(properties["custom_key"] == "custom_value")
  }

  #if os(Linux)
    @MainActor
    @Test func `LinuxXCTestRunner discovers and executes expected XCTest classes and methods`()
      throws
    {
      let entries = try LinuxXCTestRunner.discoverTests(environment: [:])
      let entriesByClass = Dictionary(
        uniqueKeysWithValues: entries.map {
          (String(describing: $0.testCaseClass), $0.allTests.map(\.0))
        }
      )

      #expect(
        entriesByClass["SampleBaseTestCase"] == [
          "testInheritedFromBase",
          "testOverriddenBySubclass",
        ]
      )
      #expect(
        entriesByClass["SampleDiscoveredTestCase"] == [
          "testAsyncMethod",
          "testAsyncThrowsMethod",
          "testExtensionAsyncMethod",
          "testExtensionMethod",
          "testInheritedFromBase",
          "testOverriddenBySubclass",
          "testSyncMethod",
          "testSyncThrowsMethod",
        ]
      )
      #expect(entriesByClass["SampleGenericTestCase"] == nil)
      #expect(entriesByClass["SampleNonTestCase"] == nil)

      // Verify that `XCTestRunner.run()` in `TestRunnerMain` actually executed all discovered
      // sync, throwing, async, extension, inherited, and overridden test methods before
      // `SwiftTestingRunner.run()`.
      let executed = SampleDiscoveredTestCase.executedMethods.value
      #expect(
        executed == [
          "SampleBaseTestCase.testInheritedFromBase",
          "SampleBaseTestCase.testOverriddenBySubclass:Base",
          "SampleDiscoveredTestCase.testInheritedFromBase",
          "SampleDiscoveredTestCase.testOverriddenBySubclass:Derived",
          "testSyncMethod",
          "testSyncThrowsMethod",
          "testAsyncMethod",
          "testAsyncThrowsMethod",
          "testExtensionMethod",
          "testExtensionAsyncMethod",
        ]
      )

      let filteredOut = try LinuxXCTestRunner.discoverTests(
        environment: ["SWIFT_TEST_DISCOVERY_MODULES": "NonExistentModule"]
      )
      #expect(filteredOut.isEmpty)
    }
  #endif

  @Test
  func `TestRunnerMain skips XCTest and allows zero tests when SWIFT_TESTING_RUN_TAGS_ONLY is set`()
  {
    #expect(TestRunnerMain.shouldRunXCTests(environment: [:]) == true)
    #expect(TestRunnerMain.shouldAllowZeroExecutedTests(environment: [:]) == false)

    #expect(
      TestRunnerMain.shouldRunXCTests(environment: ["SWIFT_TESTING_RUN_TAGS_ONLY": ""]) == true)
    #expect(
      TestRunnerMain.shouldAllowZeroExecutedTests(environment: ["SWIFT_TESTING_RUN_TAGS_ONLY": ""])
        == false
    )

    let tagFilteredEnv = ["SWIFT_TESTING_RUN_TAGS_ONLY": "fuzzTest"]
    #expect(TestRunnerMain.shouldRunXCTests(environment: tagFilteredEnv) == false)
    #expect(TestRunnerMain.shouldAllowZeroExecutedTests(environment: tagFilteredEnv) == true)
  }
}
