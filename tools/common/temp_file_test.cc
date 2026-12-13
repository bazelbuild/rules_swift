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

#include "tools/common/temp_file.h"

#include <fcntl.h>
#include <unistd.h>

#include <filesystem>

#include "gtest/gtest.h"

namespace {

TEST(TempFileTest, ReleasesDescriptorWhileKeepingFileAvailable) {
  const int available_fd = ::dup(STDOUT_FILENO);
  ASSERT_GE(available_fd, 0);
  ASSERT_EQ(::close(available_fd), 0);

  auto file = TempFile::Create("temp_file_test.XXXXXX");
  ASSERT_NE(file, nullptr);
  const auto path = file->GetPath();
  const int fd = ::open(path.c_str(), O_RDWR);
  ASSERT_GE(fd, 0);
  EXPECT_EQ(fd, available_fd);
  EXPECT_EQ(::close(fd), 0);

  file.reset();
  EXPECT_FALSE(std::filesystem::exists(path));
}

}  // namespace
