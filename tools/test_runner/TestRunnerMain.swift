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
import XCTest

@available(
  *,
  deprecated,
  message: """
    Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which \
    test deprecated functionality) without warnings.
    """
)
@main
package struct TestRunnerMain {
  /// Returns `true` if XCTest suites should execute for the given environment.
  ///
  /// XCTest does not support Swift Testing tags, so XCTest execution is skipped when
  /// `SWIFT_TESTING_RUN_TAGS_ONLY` restricts the run to specific tags.
  package static func shouldRunXCTests(environment: [String: String]) -> Bool {
    SwiftTestingRunner.requiredTags(from: environment).isEmpty
  }

  /// Returns `true` if exiting with zero executed tests should be treated as a passing run.
  ///
  /// When `SWIFT_TESTING_RUN_TAGS_ONLY` is set, a target may legitimately contain no tests matching
  /// the requested tag (or a shard may receive zero matching tests after tag filtering).
  package static func shouldAllowZeroExecutedTests(environment: [String: String]) -> Bool {
    !SwiftTestingRunner.requiredTags(from: environment).isEmpty
  }

  static func main() {
    let environment = ProcessInfo.processInfo.environment

    // These async shenanigans are necessary because `XCTestSuite.default.run()` doesn't like to be
    // called from an `async main()` (it crashes in the runtime's stack allocator if it tries to run
    // an async test method), but we have to do async work to run swift-testing tests. See
    // https://forums.swift.org/t/74010 for additional context.
    if shouldRunXCTests(environment: environment) {
      do {
        try XCTestRunner.run()
      } catch {
        print("Fatal error running XCTest tests: \(error)")
        exit(1)
      }
    }

    Task {
      do {
        try await SwiftTestingRunner.run()
      } catch {
        print("Fatal error running swift-testing tests: \(error)")
        exit(1)
      }

      let recorder = XUnitTestRecorder.shared
      guard shouldAllowZeroExecutedTests(environment: environment) || recorder.didTestsRun else {
        print("ERROR: No tests were discovered.")
        exit(1)
      }

      do {
        try recorder.writeXML()
      } catch {
        print("Fatal error writing test results to XML: \(error)")
        exit(1)
      }

      exit(recorder.hasFailure ? 1 : 0)
    }

    _asyncMainDrainQueue()
  }
}
