/// A function handed to views through the environment. SwiftUI cannot tell whether a closure changed, so views that
/// read one there may be evaluated at every update; this is equal to itself alone. Make it once, never in a view's
/// `body`, and keep the default of an `@Entry` in a constant, since `@Entry` evaluates its default at every read.
final class EnvironmentFunction<Input, Output>: Equatable, Sendable {
    private let function: @MainActor (Input) -> Output

    init(_ function: @escaping @MainActor (Input) -> Output) {
        self.function = function
    }

    @MainActor func callAsFunction(_ input: Input) -> Output {
        function(input)
    }

    static func == (left: EnvironmentFunction, right: EnvironmentFunction) -> Bool {
        left === right
    }
}

extension EnvironmentFunction where Input == Void {
    @MainActor func callAsFunction() -> Output {
        function(())
    }
}
