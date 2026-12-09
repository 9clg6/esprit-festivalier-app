import Foundation

/// The one wait for every « it must show up » check in the UI tests. 10 s was too short on the CI runners
/// (a slow runner needs 76-137 s per test); a passing wait returns at once, so a long one costs nothing.
let uiWait: TimeInterval = 30
