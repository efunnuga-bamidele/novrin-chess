/// Mates found by trying every move against every defence, without the engine's shortcuts.
extension Position {
    /// Every move that mates in at most `n` moves whatever the other side does.
    public func mates(in n: Int, isStopped: () -> Bool = { false }) -> [Move] { n < 1 ? [] : legalMoves.filter { !isStopped() && playing($0).isLost(in: n - 1, isStopped) } }
    /// The side to move is mated, or will be in at most `n` more moves of the other side.
    public func isLost(in n: Int, _ isStopped: () -> Bool = { false }) -> Bool {
        if n <= 0 { return isCheckInside && !hasLegalMove }
        let all = legalMoves
        if all.isEmpty { return isCheckInside }
        if isStopped() { return false }
        // Taking something is the most likely way out
        for m in all.sorted(by: { (isCapture($0) ? 1 : 0) > (isCapture($1) ? 1 : 0) }) where !playing(m).canMate(in: n, isStopped) { return false }
        return true
    }
    private func canMate(in n: Int, _ isStopped: () -> Bool) -> Bool {
        let all = legalMoves.map { ($0, playing($0)) }
        // Checks first; the last move must be one
        for (_, p) in all where p.isCheckInside && p.isLost(in: n - 1, isStopped) { return true }
        if n > 1 { for (_, p) in all where !p.isCheckInside && p.isLost(in: n - 1, isStopped) { return true } }
        return false
    }
}
