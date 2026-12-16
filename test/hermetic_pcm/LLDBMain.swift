import Foundation
import LLDBClang
import ToyModule

@inline(never)
func pcmBreakpoint(_ value: ToyValue, _ range: Range<Int>) {
    print(lldb_sum(value.squared(), NSRange(range).length))
}

@main
struct LLDBMain {
    static func main() {
        pcmBreakpoint(ToyValue(number: 6), 0..<6)
    }
}
