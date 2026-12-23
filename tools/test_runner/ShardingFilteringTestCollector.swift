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

/// Types representing tests that can be processed by the test collector should implement this
/// protocol to provide the test identifier that will be checked against the `--test_filter`
/// regular expression.
package protocol Testable {
  /// The unique identifier for this test, which will be checked against the `--test_filter`
  /// regular expression.
  var testIdentifier: String { get }
}

/// A test collector that filters out tests that should not be run in the current shard and also
/// filters out tests that do not match the `--test_filter` regular expression.
package struct ShardingFilteringTestCollector<Test: Testable> {
  package struct Error: Swift.Error, CustomStringConvertible {
    package var message: String
    package var description: String { message }
  }

  package private(set) var testsInCurrentShard: [Test]

  private var shardCount: Int
  private var shardIndex: Int
  private var seenTestCount: Int
  private var filter: Regex<AnyRegexOutput>?

  /// Indicates whether the next test added to the collector should be included in the current
  /// shard.
  private var isCurrentShard: Bool {
    return shardCount == 0 || seenTestCount % shardCount == shardIndex
  }

  /// Indicates whether sharding or filtering was requested.
  ///
  /// This property can be used as a fast-path to avoid walking the test hierarchy if no
  /// sharding or filtering is requested.
  package var willShardOrFilter: Bool {
    shardCount != 0 || filter != nil
  }

  /// Creates the empty `TEST_SHARD_STATUS_FILE` required by Bazel to advertise sharding support, if
  /// that environment variable is set.
  ///
  /// - Parameter environment: The environment dictionary to read `TEST_SHARD_STATUS_FILE` from.
  ///   Defaults to the current process's environment.
  /// - Throws: If `TEST_SHARD_STATUS_FILE` is set but the file could not be created.
  package static func createShardStatusFile(
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) throws {
    // Bazel requires us to write out an empty file at this path to tell it that we support
    // sharding.
    if let statusPath = environment["TEST_SHARD_STATUS_FILE"] {
      guard FileManager.default.createFile(atPath: statusPath, contents: nil, attributes: nil)
      else {
        throw Error(message: "Could not create TEST_SHARD_STATUS_FILE (\(statusPath))")
      }
    }
  }

  /// Creates a new test collector.
  ///
  /// - Parameter environment: The environment dictionary to read sharding and filtering variables
  ///   from. Defaults to the current process's environment.
  /// - Throws: If the environment variables indicating sharding and/or filtering are invalid.
  package init(environment: [String: String] = ProcessInfo.processInfo.environment) throws {
    try Self.createShardStatusFile(environment: environment)

    self.shardCount = environment["TEST_TOTAL_SHARDS"].flatMap { Int($0, radix: 10) } ?? 0
    self.shardIndex = environment["TEST_SHARD_INDEX"].flatMap { Int($0, radix: 10) } ?? 0
    self.seenTestCount = 0
    self.testsInCurrentShard = []

    guard (shardCount == 0 && shardIndex == 0) || (shardCount > 0 && shardIndex < shardCount)
    else {
      throw Error(
        message: "Invalid shard count (\(shardCount)) and shard index (\(shardIndex))")
    }
    if let filterString = environment["TESTBRIDGE_TEST_ONLY"] {
      guard let maybeFilter = try? Regex(filterString) else {
        throw Error(
          message: """
            Could not parse '--test_filter' string as a regular expression: \(filterString)
            """)
      }
      self.filter = maybeFilter
    } else {
      self.filter = nil
    }
  }

  /// Adds a test to the collector.
  ///
  /// If the test does not match the `--test_filter` regular expression, it will be ignored. If it
  /// belongs in the current shard, it will be added to the list of tests to run in that shard.
  package mutating func addTest(_ test: Test) {
    guard isIncludedByFilter(test.testIdentifier) else {
      // Tests that are filtered out do not advance the shard.
      return
    }
    if isCurrentShard {
      self.testsInCurrentShard.append(test)
    }
    self.seenTestCount += 1
  }

  /// Adds the given tests to the collector in a deterministic order (sorted by test identifier).
  ///
  /// Shards are assigned by the position of each test in the order the tests are added, and each
  /// shard runs in its own process. Use this method instead of `addTest(_:)` when the order in
  /// which tests are discovered is not guaranteed to be the same in every process (for example,
  /// swift-testing's `Test.all` is backed by a `Set`); otherwise, different shards could disagree
  /// about which tests they own, causing some tests to run in several shards and others in none.
  package mutating func addTests(_ tests: some Sequence<Test>) {
    for test in tests.sorted(by: { $0.testIdentifier < $1.testIdentifier }) {
      addTest(test)
    }
  }

  /// Returns `true` if the given test identifier matches the `--test_filter` regular expression.
  private func isIncludedByFilter(_ testIdentifier: String) -> Bool {
    guard let filter = self.filter else { return true }
    do {
      return try filter.firstMatch(in: testIdentifier) != nil
    } catch {
      return false
    }
  }
}
