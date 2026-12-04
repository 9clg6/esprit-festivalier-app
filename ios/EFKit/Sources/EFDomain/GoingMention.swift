/// E9: what a festival I go to says under its date, « J'y vais · 2 amis y vont ». Nothing when I do not go.
public enum GoingMention {
    public static func text(isGoing: Bool, friendCount: Int) -> String? {
        guard isGoing else { return nil }
        guard friendCount > 0 else { return "J'y vais" }
        return "J'y vais · \(friendCount) ami\(friendCount > 1 ? "s y vont" : " y va")"
    }
}
