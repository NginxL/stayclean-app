import Foundation

/// Finds many fixed byte strings in one pass over the input (Aho-Corasick).
///
/// Scanning a `node_modules` tree means reading tens of thousands of files, so the
/// cost per file must not grow with the number of indicators.
public struct ByteMatcher: Sendable {
    public let patternCount: Int
    /// `transitions[state * 256 + byte]` is the next state.
    private let transitions: [Int32]
    private let outputs: [[Int]]
    private let hasOutput: [Bool]

    public init(patterns: [[UInt8]]) {
        patternCount = patterns.count
        var table = [Int32](repeating: -1, count: 256)
        var outs: [[Int]] = [[]]

        for (index, pattern) in patterns.enumerated() where !pattern.isEmpty {
            var state = 0
            for byte in pattern {
                let slot = state * 256 + Int(byte)
                if table[slot] == -1 {
                    table[slot] = Int32(outs.count)
                    outs.append([])
                    table.append(contentsOf: repeatElement(-1, count: 256))
                }
                state = Int(table[slot])
            }
            outs[state].append(index)
        }

        // Breadth-first pass: fill the missing transitions from the failure state, so
        // matching never has to walk failure links.
        var failure = [Int](repeating: 0, count: outs.count)
        var queue: [Int] = []
        for byte in 0..<256 {
            if table[byte] == -1 {
                table[byte] = 0
            } else {
                queue.append(Int(table[byte]))
            }
        }
        var head = 0
        while head < queue.count {
            let state = queue[head]
            head += 1
            outs[state].append(contentsOf: outs[failure[state]])
            for byte in 0..<256 {
                let slot = state * 256 + byte
                let fallback = table[failure[state] * 256 + byte]
                if table[slot] == -1 {
                    table[slot] = fallback
                } else {
                    failure[Int(table[slot])] = Int(fallback)
                    queue.append(Int(table[slot]))
                }
            }
        }

        transitions = table
        outputs = outs
        hasOutput = outs.map { !$0.isEmpty }
    }

    public init(strings: [String]) {
        self.init(patterns: strings.map { Array($0.utf8) })
    }

    /// Start state for `advance`.
    public static let start = 0

    /// Feeds one byte and returns the patterns that end at it.
    @inline(__always)
    func advance(_ state: inout Int, _ byte: UInt8) -> [Int]? {
        state = Int(transitions[state * 256 + Int(byte)])
        return hasOutput[state] ? outputs[state] : nil
    }

    /// Indexes of every pattern that occurs in `bytes`.
    public func matches(in bytes: UnsafeRawBufferPointer) -> Set<Int> {
        var found = Set<Int>()
        var state = ByteMatcher.start
        for byte in bytes {
            if let ended = advance(&state, byte) {
                found.formUnion(ended)
                if found.count == patternCount { break }
            }
        }
        return found
    }

    public func matches(in data: Data) -> Set<Int> {
        data.withUnsafeBytes { matches(in: $0) }
    }
}
