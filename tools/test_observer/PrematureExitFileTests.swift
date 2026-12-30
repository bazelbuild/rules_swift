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

import BazelTestObservation
import Foundation
import Testing

@Suite(.serialized)
struct PrematureExitFileTests {
  private let name = "TEST_PREMATURE_EXIT_FILE"

  @Test
  func `The file exists until it is deleted and children do not inherit its name`() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    setenv(name, url.path, 1)

    let file = try PrematureExitFile()
    #expect(FileManager.default.fileExists(atPath: url.path))
    #expect(ProcessInfo.processInfo.environment[name] == nil)

    try file.delete()
    #expect(!FileManager.default.fileExists(atPath: url.path))
  }

  @Test
  func `Nothing happens without the variable`() throws {
    unsetenv(name)
    try PrematureExitFile().delete()
  }
}
