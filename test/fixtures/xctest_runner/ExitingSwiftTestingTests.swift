import Foundation
import Testing

@Test("A test that ends the process")
func anExitingTest() {
  exit(0)
}
