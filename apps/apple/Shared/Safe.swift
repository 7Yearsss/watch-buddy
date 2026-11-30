extension Array {
    /// The element at `i`, or nil past either end.
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
