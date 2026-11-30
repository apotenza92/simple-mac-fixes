import Foundation

/// A value that the Zones window sets with a slider that snaps to named steps, in place of a
/// percentage (the owner's request: one kind of control, no %). The stored value stays a `Double`,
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

    /// Cover (`MainAndAround.overlap`): how much of each around window lies over the main windows.
    /// The value is the share of the around window that lies over the main window, so each name
    /// says the true share: Half is 0.5, and Most is the default, 0.7.
    public static let cover = NamedSteps([
        Step("Little", 0.4),
        Step("Some", 0.45),
        Step("Half", 0.5),
        Step("Most", 0.7),
        Step("Nearly all", 0.9),
    ], fallback: 3)

    /// Size (`MainAndAround.aroundShare`): the largest an around window can be, as a share of the
    /// main window. The names are the names of the app sizes. Medium is the default, 0.65.
    public static let aroundSize = NamedSteps([
        Step(ZoneWindowSize.extraSmall.title, 0.4),
        Step(ZoneWindowSize.small.title, 0.5),
        Step(ZoneWindowSize.medium.title, 0.65),
        Step(ZoneWindowSize.large.title, 0.72),
        Step(ZoneWindowSize.extraLarge.title, 0.8),
    ], fallback: 2)
}
