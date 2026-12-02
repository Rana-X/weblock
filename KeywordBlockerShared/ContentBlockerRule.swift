import Foundation

public struct ContentBlockerRule: Encodable, Equatable, Sendable {
    public struct Trigger: Encodable, Equatable, Sendable {
        public let urlFilter: String
        public let ifDomain: [String]?
        public let resourceType: [String]?
        public let urlFilterIsCaseSensitive: Bool

        enum CodingKeys: String, CodingKey {
            case urlFilter = "url-filter"
            case ifDomain = "if-domain"
            case resourceType = "resource-type"
            case urlFilterIsCaseSensitive = "url-filter-is-case-sensitive"
        }

        public init(
            urlFilter: String,
            ifDomain: [String]? = nil,
            resourceType: [String]? = ["document"],
            urlFilterIsCaseSensitive: Bool = false
        ) {
            self.urlFilter = urlFilter
            self.ifDomain = ifDomain
            self.resourceType = resourceType
            self.urlFilterIsCaseSensitive = urlFilterIsCaseSensitive
        }
    }

    public struct Action: Encodable, Equatable, Sendable {
        public let type: String

        public init(type: String = "block") {
            self.type = type
        }
    }

    public let trigger: Trigger
    public let action: Action

    public init(trigger: Trigger, action: Action = Action()) {
        self.trigger = trigger
        self.action = action
    }
}
