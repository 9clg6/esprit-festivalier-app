import Foundation

/// What others see of someone (FR-038, ADR-008). `id` is the session's `userId`.
/// `displayName` is 1 to 30 characters, checked where the user types it.
public struct SocialProfile: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let pseudo: Pseudo
    public let displayName: String

    public init(id: String, pseudo: Pseudo, displayName: String) {
        self.id = id
        self.pseudo = pseudo
        self.displayName = displayName
    }
}

/// 3 to 20 characters of [a-z0-9_.], starts with a letter, ends with a letter or a digit (FR-038).
/// Capitals are folded to lower case; accents and spaces are refused. Unique without regard to case.
public struct Pseudo: Sendable, Codable, Hashable {
    public let value: String

    public init?(_ text: String) {
        let folded = text.lowercased()
        let scalars = Array(folded.unicodeScalars)
        func isLetter(_ scalar: Unicode.Scalar) -> Bool { ("a"..."z").contains(scalar) }
        func isDigit(_ scalar: Unicode.Scalar) -> Bool { ("0"..."9").contains(scalar) }
        guard (3...20).contains(scalars.count),
              scalars.allSatisfy({ isLetter($0) || isDigit($0) || $0 == "_" || $0 == "." }),
              isLetter(scalars[0]), isLetter(scalars[scalars.count - 1]) || isDigit(scalars[scalars.count - 1])
        else { return nil }
        value = folded
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let pseudo = Pseudo(text) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Invalid pseudo"))
        }
        self = pseudo
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// E.164 (FR-042). `06 12 34 56 78` becomes `+33612345678`; otherwise `+` and 8 to 15 digits.
/// France and the international format only: no phone library. Spaces, dots, dashes, brackets, `(0)` after
/// the country code and `00` for `+` are accepted, as address books write them.
public struct PhoneNumber: Sendable, Codable, Hashable {
    public let value: String

    public init?(_ text: String) {
        // Contact cards write « +33 (0)6 … »: the trunk 0 in brackets goes, then the separators.
        let start = text.trimmingCharacters(in: .whitespaces)
        let international = start.hasPrefix("+") || start.hasPrefix("00")
        let written = international ? text.replacingOccurrences(of: "(0)", with: "") : text
        var compact = written.filter { !$0.isWhitespace && !".-()".contains($0) }
        if compact.hasPrefix("00") { compact = "+" + compact.dropFirst(2) }
        let isDigits: (Substring) -> Bool = { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
        if compact.hasPrefix("+") {
            let digits = compact.dropFirst()
            guard isDigits(digits), (8...15).contains(digits.count) else { return nil }
            value = compact
        } else if compact.hasPrefix("0") {
            guard isDigits(compact[...]), compact.count == 10 else { return nil }
            value = "+33" + compact.dropFirst()
        } else {
            return nil
        }
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let phone = PhoneNumber(text) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Invalid phone"))
        }
        self = phone
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// `espritfestivalier://ami/<code>` (FR-040); the https address comes later (ADR-008). A code is letters and digits.
public struct FriendLink: Sendable, Hashable {
    public let code: String

    public init?(code: String) {
        guard !code.isEmpty, code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        self.code = code
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == "espritfestivalier", url.host == "ami",
              url.query == nil, url.fragment == nil, url.path.hasPrefix("/")
        else { return nil }
        self.init(code: String(url.path.dropFirst()))
    }

    public var url: URL { URL(string: "espritfestivalier://ami/\(code)")! }
}

/// `espritfestivalier://festival/<id>` (STORY-085). An id is what the catalog uses: ASCII letters, digits and hyphens.
public struct FestivalLink: Sendable, Hashable {
    public let id: Festival.ID

    public init?(id: Festival.ID) {
        let allowed = id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        guard !id.isEmpty, allowed else { return nil }
        self.id = id
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == "espritfestivalier", url.host == "festival",
              url.query == nil, url.fragment == nil, url.path.hasPrefix("/")
        else { return nil }
        self.init(id: String(url.path.dropFirst()))
    }

    public var url: URL { URL(string: "espritfestivalier://festival/\(id)")! }
}

public struct MyProfile: Sendable, Codable, Equatable {
    public let profile: SocialProfile
    /// Random, can be reset.
    public let friendCode: String
    public let findableByPseudo: Bool
    /// The number itself is never read back.
    public let hasVerifiedPhone: Bool

    public init(
        profile: SocialProfile, friendCode: String, findableByPseudo: Bool = true, hasVerifiedPhone: Bool = false
    ) {
        self.profile = profile
        self.friendCode = friendCode
        self.findableByPseudo = findableByPseudo
        self.hasVerifiedPhone = hasVerifiedPhone
    }
}

/// Same shape as a favorite: the latest wins, `deleted` tells "removed" from "never set".
public struct GoingEntry: Sendable, Codable, Hashable {
    public let festivalId: Festival.ID
    public let updatedAt: Date
    public let deleted: Bool

    public init(festivalId: Festival.ID, updatedAt: Date, deleted: Bool = false) {
        self.festivalId = festivalId
        self.updatedAt = updatedAt
        self.deleted = deleted
    }
}

public struct Participants: Sendable, Equatable {
    /// My friends who go; never a non-friend.
    public let friends: [SocialProfile]
    /// Everyone going, me included; nil: no counter yet.
    public let total: Int?
    public let isDemo: Bool

    public init(friends: [SocialProfile], total: Int?, isDemo: Bool) {
        self.friends = friends
        self.total = total
        self.isDemo = isDemo
    }
}

public enum Relation: Sendable, Equatable { case none, requestSent, requestReceived, friend, me }

public struct Person: Sendable, Equatable {
    public let profile: SocialProfile
    public let relation: Relation

    public init(profile: SocialProfile, relation: Relation) {
        self.profile = profile
        self.relation = relation
    }
}

public struct Friend: Sendable, Equatable {
    public let profile: SocialProfile
    public let since: Date

    public init(profile: SocialProfile, since: Date) {
        self.profile = profile
        self.since = since
    }
}

public struct FriendRequest: Sendable, Codable, Hashable, Identifiable {
    public enum Via: String, Codable, Sendable { case link, pseudo, phone }

    public let id: String
    public let from: SocialProfile
    public let via: Via
    public let sentAt: Date

    public init(id: String, from: SocialProfile, via: Via, sentAt: Date) {
        self.id = id
        self.from = from
        self.via = via
        self.sentAt = sentAt
    }
}

public enum FriendTarget: Sendable, Hashable {
    case code(String), pseudo(Pseudo), phone(PhoneNumber)
    /// A match of « Retrouver mes contacts ».
    case contact(SocialProfile.ID)
}

public struct Invitation: Sendable, Codable, Hashable, Identifiable {
    public enum Status: String, Codable, Sendable { case pending, accepted, declined }

    public let id: String
    public let festivalId: Festival.ID
    public let from: SocialProfile
    public let to: SocialProfile
    public let sentAt: Date
    /// For the inviter, `declined` is rendered as `pending`.
    public let status: Status

    public init(
        id: String, festivalId: Festival.ID, from: SocialProfile, to: SocialProfile, sentAt: Date, status: Status
    ) {
        self.id = id
        self.festivalId = festivalId
        self.from = from
        self.to = to
        self.sentAt = sentAt
        self.status = status
    }
}

public enum ReportReason: String, Codable, Sendable, CaseIterable { case name, harassment, impersonation, other }

/// What triggers a notification (FR-045). Never a refusal, a removal or a block.
public enum SocialEvent: Sendable, Equatable {
    case invitationReceived(Invitation)
    case friendRequestReceived(FriendRequest)
    case friendRequestAccepted(SocialProfile)
    case invitationAccepted(by: SocialProfile, festivalId: Festival.ID)
}

public enum SocialError: Error, Equatable {
    case signedOut, noProfile, invalidPseudo, pseudoTaken, invalidPhone, wrongCode
    case unknownCode, notFriends, notGoing, festivalEnded, alreadyInvited, alreadyGoing, offline, rateLimited
}

/// One method per route of the future Worker (ADR-008 §4). The mock comes first (STORY-068).
public protocol SocialService: Sendable {
    // Me
    func me() async throws -> MyProfile?
    func saveProfile(pseudo: Pseudo, displayName: String) async throws -> MyProfile
    func setFindableByPseudo(_ findable: Bool) async throws -> MyProfile
    func resetFriendCode() async throws -> MyProfile
    func sendPhoneCode(to phone: PhoneNumber) async throws
    func verifyPhone(_ phone: PhoneNumber, code: String) async throws -> MyProfile
    func removePhone() async throws -> MyProfile

    // Going (also without an account)
    func going() async throws -> [GoingEntry]
    func setGoing(_ going: Bool, festival: Festival.ID) async throws
    func participants(of festival: Festival.ID) async throws -> Participants

    // Friends
    func friends() async throws -> [Friend]
    func requests() async throws -> (received: [FriendRequest], sent: [Person])
    func search(pseudoPrefix: String) async throws -> [Person]
    func person(code: String) async throws -> Person
    /// « Retrouver mes contacts »: the people findable by number among `numbers`, in the file's order. Keeps nothing.
    func matchNumbers(_ numbers: [PhoneNumber]) async throws -> [Person]
    func requestFriend(_ target: FriendTarget) async throws
    func answer(request id: FriendRequest.ID, accept: Bool) async throws
    func cancelRequest(to id: SocialProfile.ID) async throws
    func removeFriend(_ id: SocialProfile.ID) async throws
    func festivals(of friend: SocialProfile.ID) async throws -> [Festival.ID]

    // Invitations
    func invitations() async throws -> (received: [Invitation], sent: [Invitation])
    func invite(_ friends: [SocialProfile.ID], to festival: Festival.ID) async throws
    func answer(invitation id: Invitation.ID, going: Bool) async throws

    // Safety
    func blocked() async throws -> [SocialProfile]
    func setBlocked(_ blocked: Bool, _ id: SocialProfile.ID) async throws
    func report(_ id: SocialProfile.ID, reason: ReportReason) async throws

    // News to notify, returned once
    func events() async throws -> [SocialEvent]
}
