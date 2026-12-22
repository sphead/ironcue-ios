/// Which exercise you're on: your own choice while it has sets left, then the next one after it, then the first one left.
public enum CurrentExercise {
    /// `open`: the order numbers of exercises that still have sets to do. `on`: the one you chose or logged last.
    public static func pick(open: [Int], on: Int?) -> Int? {
        let o = open.sorted()
        guard let on else { return o.first }
        return o.first { $0 >= on } ?? o.first
    }
}
