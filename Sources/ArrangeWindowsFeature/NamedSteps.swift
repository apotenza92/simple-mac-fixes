import Foundation

/// A value that the Zones window sets with a slider that snaps to steps, each with a name that
/// shows beside the slider (a percentage). The stored value stays a `Double`,
/// so saved setups and the golden plans do not change. A saved value between two steps shows as
/// the nearest step. A move of the slider stores the value of a step.
public struct NamedSteps: Equatable, Sendable {
    public struct Step: Equatable, Sendable {
        public let name: String
        public let value: Double

        public init(_ name: String, _ value: Double) {
            self.name = name
            self.value = value
        }
    }

    /// The steps, from the smallest value to the largest.
    public let steps: [Step]
    /// The step that a value that is not a number shows.
    public let fallback: Int

    public init(_ steps: [Step], fallback: Int) {
        precondition(!steps.isEmpty && steps.indices.contains(fallback))
        self.steps = steps
        self.fallback = fallback
    }

    /// The step nearest to the value. When the value is exactly between two steps, the smaller step.
    public func nearestIndex(to value: Double) -> Int {
        guard value.isFinite else { return fallback }
        var best = 0
        for index in steps.indices where abs(steps[index].value - value) < abs(steps[best].value - value) {
            best = index
        }
        return best
    }

    /// The name of the step nearest to the value.
    public func name(for value: Double) -> String {
        steps[nearestIndex(to: value)].name
    }

    /// Steps every 5% from `low` to `high`, each named by its percentage ("70%"). The values are
    /// rounded to two places, so the defaults 0.7 and 0.65 are exact steps.
    static func percentages(from low: Int, to high: Int, fallback value: Int) -> NamedSteps {
        let percents = Array(stride(from: low, through: high, by: 5))
        return NamedSteps(percents.map { Step("\($0)%", Double($0) / 100) },
                          fallback: percents.firstIndex(of: value) ?? 0)
    }

    /// Every Overlap menu (`MainAndAround.overlap`, stored as Cover; Boat overlap; Diagonal
    /// overlap): the share of the window behind that the window in front hides, 0% to 100%
    /// (`WindowLayout.shareEachWay`). The fallback is the oars' default, 50% (`WindowLayout.overlap`).
    /// The owner found named steps ("Most") not clear and asked for numbers.
    public static let cover = percentages(from: 0, to: 100, fallback: 50)

    /// Size (`MainAndAround.aroundShare`): the largest an around window can be, as a share of the
    /// main window, 5% to 100%. The default is 75%.
    public static let aroundSize = percentages(from: 5, to: 100, fallback: 75)
}
