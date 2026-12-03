import Foundation

/// Explicitly submitted feedback. This type never reads workspace, terminal, or host data.
public struct FeedbackSubmission: Encodable, Sendable {
    public enum Category: String, Codable, CaseIterable, Sendable {
        case feedback
        case bug
        case feature
        case other
    }

    public enum Area: String, Codable, CaseIterable, Sendable {
        case connection
        case terminal
        case fileTransfer = "file_transfer"
        case remoteDesktop = "remote_desktop"
        case other
    }

    public enum Source: String, Codable, Sendable {
        case menu
        case palette
        case prompt
        case cli
    }

    public let category: Category
    public let message: String
    public let rating: Int?
    public let area: Area?
    public let email: String?
    public let source: Source
    public let appVersion: String?
    public let appBuild: String?
    public let osVersion: String?
    public let architecture: String?

    enum CodingKeys: String, CodingKey {
        case category
        case message
        case rating
        case area
        case email
        case source
        case appVersion = "app_version"
        case appBuild = "app_build"
        case osVersion = "os_version"
        case architecture
    }

    public init(
        category: Category = .feedback,
        message: String = "",
        rating: Int? = nil,
        area: Area? = nil,
        email: String? = nil,
        source: Source,
        appVersion: String? = nil,
        appBuild: String? = nil,
        osVersion: String? = nil,
        architecture: String? = nil
    ) throws {
        func field(_ value: String?, name: String, maximum: Int) throws -> String? {
            guard let value else { return nil }
            guard value.utf16.count <= maximum, !value.contains("\0") else {
                throw FeedbackError.invalid("Invalid \(name).")
            }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        let text = try field(message, name: "message", maximum: 10_000) ?? ""
        guard rating.map({ (1...5).contains($0) }) ?? true else {
            throw FeedbackError.invalid("Rating must be an integer from 1 to 5.")
        }
        if category == .feedback {
            guard rating != nil || !text.isEmpty else {
                throw FeedbackError.invalid("Provide a rating or message.")
            }
        } else {
            guard rating == nil else { throw FeedbackError.invalid("A rating applies to general feedback only.") }
            guard !text.isEmpty else { throw FeedbackError.invalid("Describe the problem or idea in the message.") }
        }
        if category == .bug {
            guard area != nil else { throw FeedbackError.invalid("A bug report needs a problem area.") }
        } else {
            guard area == nil else { throw FeedbackError.invalid("A problem area applies to bug reports only.") }
        }
        let contact = try field(email, name: "email", maximum: 254)
        if let contact {
            let pattern = #"^[^\s@<>\p{Cc}]+@[^\s@<>\p{Cc}]+\.[^\s@<>\p{Cc}]+$"#
            guard contact.range(of: pattern, options: .regularExpression) != nil else {
                throw FeedbackError.invalid("Invalid email.")
            }
        }
        self.category = category
        self.message = text
        self.rating = rating
        self.area = area
        self.email = contact
        self.source = source
        self.appVersion = try field(appVersion, name: "app version", maximum: 64)
        self.appBuild = try field(appBuild, name: "app build", maximum: 64)
        self.osVersion = try field(osVersion, name: "OS version", maximum: 128)
        self.architecture = try field(architecture, name: "architecture", maximum: 32)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(self)
        guard data.count <= 65_536 else { throw FeedbackError.invalid("Feedback is too large.") }
        return data
    }
}

public enum FeedbackError: LocalizedError, Equatable {
    case invalid(String)
    case server(Int)
    /// The service refused the report (HTTP 400) and said why in a short message of its own.
    case rejected(String)
    /// The service could not be reached, so nothing was sent and sending again cannot make a duplicate.
    case notSent
    case unconfirmed

    public var errorDescription: String? {
        switch self {
        case let .invalid(message): message
        case .server(429): "Too many feedback requests. Please try again later."
        case let .server(status): "Feedback service returned HTTP \(status)."
        case let .rejected(reason): "The feedback service refused the report: \(reason)"
        case .notSent: "Could not reach the feedback service. Nothing was sent."
        case .unconfirmed: "Could not confirm the feedback result. It was not automatically retried."
        }
    }

    /// Transport failures that happen before the request leaves this Mac.
    static let unsentCodes: Set<URLError.Code> = [
        .notConnectedToInternet,
        .cannotFindHost,
        .cannotConnectToHost,
        .dnsLookupFailed,
        .dataNotAllowed,
        .internationalRoamingOff,
        .secureConnectionFailed,
        .serverCertificateUntrusted,
        .serverCertificateHasBadDate,
        .serverCertificateNotYetValid,
        .serverCertificateHasUnknownRoot,
        .clientCertificateRejected,
        .appTransportSecurityRequiresSecureConnection,
    ]

    /// The reason in a 400 answer from the service, `{"error": "..."}`, when it is short plain text. Anything else
    /// (a proxy's page, provider details) is not shown.
    static func reason(in data: Data) -> String? {
        guard
            data.count <= 1024,
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let reason = object["error"] as? String,
            (1...200).contains(reason.count),
            reason.unicodeScalars.allSatisfy({ (0x20..<0x7F).contains($0.value) })
        else { return nil }
        return reason
    }
}

public struct FeedbackReceipt: Decodable, Sendable {
    public let ok: Bool
    public let id: String
    /// Notification failure does not invalidate a saved report.
    public let notification: String?
}

/// Shared by the CLI and the App's feedback window. A request is sent only by calling submit.
public struct FeedbackClient: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private let transport: Transport

    public init() {
        transport = { request in
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpShouldSetCookies = false
            configuration.urlCache = nil
            let session = URLSession(configuration: configuration)
            defer { session.finishTasksAndInvalidate() }
            return try await session.data(for: request)
        }
    }

    init(transport: @escaping Transport) {
        self.transport = transport
    }

    public func submit(_ submission: FeedbackSubmission) async throws -> FeedbackReceipt {
        guard let endpoint = URL(string: "https://support.gloamkit.net/v1/feedback") else {
            throw FeedbackError.unconfirmed
        }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try submission.encoded()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError where FeedbackError.unsentCodes.contains(error.code) {
            throw FeedbackError.notSent
        } catch {
            throw FeedbackError.unconfirmed
        }
        guard let http = response as? HTTPURLResponse else { throw FeedbackError.unconfirmed }
        guard http.statusCode == 201 else {
            if http.statusCode == 400, let reason = FeedbackError.reason(in: data) {
                throw FeedbackError.rejected(reason)
            }
            throw FeedbackError.server(http.statusCode)
        }
        guard
            data.count <= 4096,
            let receipt = try? JSONDecoder().decode(FeedbackReceipt.self, from: data),
            receipt.ok,
            receipt.id.utf8.count <= 9,
            // Seven digits; services from before December 2026 answered with a GX prefix.
            receipt.id.range(of: #"^(GX)?[0-9]{7}$"#, options: .regularExpression) != nil
        else { throw FeedbackError.unconfirmed }
        return receipt
    }
}
