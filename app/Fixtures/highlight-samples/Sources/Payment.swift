import Foundation

/// The state of one payment.
@MainActor
final class Payment: Identifiable, Sendable {
    let id = 42
    private(set) var amount: Double = 1.5
    // A note set by the user.
    var note: String? = "paid\n"

    func apply(_ change: Double, reason: String = "manual") async throws -> Bool {
        guard change > 0 else { throw PaymentError.invalid(reason) }
        amount += change
        return amount > 100 && note != nil
    }
}
