import EFDesign
import EFDomain

extension Festival {
    /// The one "when" text of every screen: "13–15 juin 2027", or the period ("Juin – août") without exact dates.
    var whenText: String {
        switch timing {
        case .dates(let start, let end): FestivalDates.text(from: start, to: end)
        case .period(let period): period.label
        }
    }
}
