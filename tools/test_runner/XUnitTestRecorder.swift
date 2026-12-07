// Copyright 2024 The Bazel Authors. All rights reserved.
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

/// An issue that occurred during a test.
public struct RecordedIssue: Sendable {
  /// The kind of issue that occurred.
  public enum Kind: String, Sendable {
    case failure
    case error
    case skipped
  }

  /// The kind of issue that occurred.
  public var kind: Kind

  /// A descriptive message that explains the issue.
  public var reason: String

  /// Additional lines that elaborate on `reason`, such as the runtime values of the subexpressions
  /// of a failed expectation. Each element is one line, already indented relative to `reason`.
  public var details: [String]

  public init(kind: Kind, reason: String, details: [String] = []) {
    self.kind = kind
    self.reason = reason
    self.details = details
  }
}

/// A recorder for test events that is agnostic to the test framework but emits output using the
/// [xUnit/JUnit test result schema](https://windyroad.com.au/dl/Open%20Source/JUnit.xsd).
///
/// This recorder treats tests as a tree structure, where tests occur at leaf nodes and those leaves
/// contain timing data and issues recorded during the test. This allows us to support both XCTest
/// tests (where each path through the tree is of length two -- the class name, then the test name)
/// as well as swift-testing (which supports top-level tests outside of suites and also arbitrarily
/// nested suites).
///
/// In an async-first world, it would make sense to make this an actor instead of using manual
/// locking. However, since XCTest delivers its events in a synchronous context, it's easier to use
/// old-fashioned locking.
public final class XUnitTestRecorder: Sendable {
  /// Context that is mutated by the test reader, protected by a lock.
  private struct Context: Sendable {
    /// The total number of tests that have run.
    var testCount: Int = 0

    /// A tree structure that contains all of the test results.
    var testData: TestTree = .init()

    /// Properties recorded for a test before `recordTestStarted` is processed (for example, when
    /// Swift Testing streams lifecycle events asynchronously after the test body executes).
    var pendingProperties: [[String]: [String: String]] = [:]

    /// Indicates whether any failures have been recorded.
    var hasFailure: Bool = false
  }

  /// The shared instance of the recorder.
  public static let shared = XUnitTestRecorder()

  /// The context that is mutated by the test reader, protected by a lock.
  private let context: Locked<Context> = Locked(.init())

  package init() {}

  /// Indicates whether any tests have run.
  public var didTestsRun: Bool {
    context.withLock { context in
      context.testCount > 0
    }
  }

  /// Indicates whether any failures have been recorded.
  public var hasFailure: Bool {
    context.withLock { context in
      context.hasFailure
    }
  }

  /// Writes the test results to the XML output file dictated by the environment variable passed by
  /// Bazel.
  ///
  /// - Parameter environment: The environment dictionary to read `XML_OUTPUT_FILE` from. Defaults
  ///   to the current process's environment.
  public func writeXML(
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) throws {
    guard let outputPath = environment["XML_OUTPUT_FILE"] else {
      return
    }
    let output = context.withLock { context in
      var output = #"""
        <?xml version="1.0" encoding="utf-8"?>
        <testsuites>

        """#

      writeTestTree(context.testData, indentation: "  ", to: &output)

      output += #"""
        </testsuites>

        """#
      return output
    }
    try output.write(to: URL(fileURLWithPath: outputPath), atomically: true, encoding: .utf8)
  }

  /// Recursively writes the information in the test tree to the given string.
  private func writeTestTree(_ tree: TestTree, indentation: String, to output: inout String) {
    for (name, child) in tree.children {
      if let testInfo = child.value {
        // This is a test case, so write the appropriate node and all of its issues.
        output += #"""
          \#(indentation)<testcase name="\#(xmlEscaping: name)" status="run" result="completed" \#
          time="\#(testInfo.durationInSeconds)">

          """#
        if !testInfo.properties.isEmpty {
          output += #"""
            \#(indentation)  <properties>

            """#
          for (propertyName, propertyValue) in testInfo.properties.sorted(by: { $0.key < $1.key }) {
            output += #"""
              \#(indentation)    <property name="\#(xmlEscaping: propertyName)" value="\#(xmlEscaping: propertyValue)"/>

              """#
          }
          output += #"""
            \#(indentation)  </properties>

            """#
        }
        for issue in testInfo.issues {
          let tag = issue.kind.rawValue
          if issue.details.isEmpty {
            output += #"""
              \#(indentation)  <\#(tag) message="\#(xmlEscaping: issue.reason)"/>

              """#
          } else {
            // XML parsers normalize line breaks in attribute values to spaces, so the details go in
            // the element's text instead. The text repeats the reason so that it reads like the
            // console output on its own. Whitespace in text is significant, so the text is neither
            // indented with the surrounding elements nor followed by a line break.
            let text = ([issue.reason] + issue.details).joined(separator: "\n")
            output += #"""
              \#(indentation)  <\#(tag) message="\#(xmlEscaping: issue.reason)">\#(xmlEscaping: text)</\#(tag)>

              """#
          }
        }
        output += #"""
          \#(indentation)</testcase>

          """#
      } else {
        // There's no test data, so it must be a suite. Write the structure and then traverse the
        // children.
        output += #"""
          \#(indentation)<testsuite name="\#(xmlEscaping: name)" status="run" result="completed">

          """#
        writeTestTree(child, indentation: indentation + "  ", to: &output)
        output += #"""
          \#(indentation)</testsuite>

          """#
      }
    }
  }

  /// Records that a test has started.
  public func recordTestStarted(nameComponents: [String], time: any InstantProtocol) {
    context.withLock { context in
      context.testCount += 1
      var info = TestInfo(startTime: time)
      if let pending = context.pendingProperties.removeValue(forKey: nameComponents) {
        info.properties = pending
      }
      context.testData[nameComponents] = info
    }
  }

  /// Records that a test has ended.
  public func recordTestEnded(nameComponents: [String], time: any InstantProtocol) {
    context.withLock { context in
      context.testData[nameComponents]?.endTime = time
    }
  }

  /// Records that an issue has occurred during a test.
  public func recordTestIssue(nameComponents: [String], issue: RecordedIssue) {
    context.withLock { context in
      context.testData[nameComponents]?.issues.append(issue)

      switch issue.kind {
      case .failure, .error:
        context.hasFailure = true
      default:
        break
      }
    }
  }

  /// Records a key-value property for the given test case.
  public func recordTestProperty(nameComponents: [String], name: String, value: String) {
    context.withLock { context in
      if context.testData[nameComponents] != nil {
        context.testData[nameComponents]?.properties[name] = value
      } else {
        context.pendingProperties[nameComponents, default: [:]][name] = value
      }
    }
  }

  /// Returns the properties recorded so far for the given test case.
  public func recordedProperties(for nameComponents: [String]) -> [String: String] {
    context.withLock { context in
      context.testData[nameComponents]?.properties
        ?? context.pendingProperties[nameComponents]
        ?? [:]
    }
  }
}

/// A tree structure that stores information about test suites, tests, and their results.
private struct TestTree: Sendable {
  /// The test information for this node, if it represents a test case.
  var value: TestInfo? = nil

  /// The child nodes of this node.
  var children: [String: TestTree] = [:]

  /// Gets or sets the test information for a node at the given path in the tree.
  subscript(keyPath: some Collection<String>) -> TestInfo? {
    get {
      if let key = keyPath.first {
        return children[key]?[keyPath.dropFirst()]
      } else {
        return self.value
      }
    }
    set {
      if let key = keyPath.first {
        var child = children[key] ?? TestTree()
        child[keyPath.dropFirst()] = newValue
        children[key] = child
      } else {
        self.value = newValue
      }
    }
  }
}

/// Information about a test case.
private struct TestInfo: Sendable {
  /// The time that the test started.
  var startTime: any InstantProtocol

  /// The time that the test ended.
  var endTime: (any InstantProtocol)?

  /// Issues that were recorded during the test.
  var issues: [RecordedIssue]

  /// Key-value properties recorded for the test.
  var properties: [String: String]

  /// The duration of the test, in seconds, as a string.
  var durationInSeconds: String {
    guard let endTime = endTime, let duration = startTime.duration(to: endTime) as? Duration else {
      return ""
    }
    let seconds =
      Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    return String(format: "%.3f", seconds)
  }

  /// Creates a new test that started at the given time.
  init(startTime: any InstantProtocol) {
    self.startTime = startTime
    self.endTime = nil
    self.issues = []
    self.properties = [:]
  }
}

extension InstantProtocol {
  /// Returns the duration between this instant and the given instant.
  ///
  /// The two instants must be of the same type.
  fileprivate func duration(to other: any InstantProtocol) -> Duration {
    guard let other = other as? Self else {
      preconditionFailure(
        """
        Internal error: Instant types must be the same, but got \
        \(type(of: self)) and \(type(of: other))
        """)
    }
    return self.duration(to: other)
  }
}
