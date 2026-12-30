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

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(WinSDK)
  import WinSDK
#else
  #error("Unsupported platform")
#endif

/// The file whose presence tells Bazel that the test ended before all of its tests had run.
///
/// Bazel names the file in `TEST_PREMATURE_EXIT_FILE` and fails a test that leaves it behind,
/// whatever its exit status. Without the variable, nothing is written.
public struct PrematureExitFile: Sendable {
  private let url: URL?

  /// Creates the file, and removes the variable from the environment so that a process started by a
  /// test does not write or delete the file of this one.
  public init() throws {
    let name = "TEST_PREMATURE_EXIT_FILE"
    guard let path = ProcessInfo.processInfo.environment[name], !path.isEmpty else {
      url = nil
      return
    }
    let url = URL(fileURLWithPath: path)
    try Data().write(to: url)
    self.url = url
    #if canImport(WinSDK)
      _ = name.withCString(encodedAs: UTF16.self) { SetEnvironmentVariableW($0, nil) }
    #else
      unsetenv(name)
    #endif
  }

  /// Deletes the file, once all tests have run.
  public func delete() throws {
    guard let url else {
      return
    }
    try FileManager.default.removeItem(at: url)
  }
}
