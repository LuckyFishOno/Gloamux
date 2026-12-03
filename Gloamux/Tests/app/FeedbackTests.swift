@testable import App
import XCTest

final class FeedbackTests: XCTestCase {
    func testStarsOnlyAndTextOnlyEncodeTheContract() throws {
        let stars = try FeedbackSubmission(rating: 5, source: .cli, appVersion: "1.8.5")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: stars.encoded()) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["category", "rating", "message", "source", "app_version"])
        XCTAssertEqual(object["message"] as? String, "")
        XCTAssertEqual(object["category"] as? String, "feedback")
        XCTAssertEqual(object["rating"] as? Int, 5)
        XCTAssertEqual(object["source"] as? String, "cli")
        XCTAssertEqual(try FeedbackSubmission(message: "  好用 😳  ", source: .menu).message, "好用 😳")
    }

    func testProblemAndOptionalMetadata() throws {
        let report = try FeedbackSubmission(
            category: .bug,
            message: "problem",
            area: .remoteDesktop,
            email: "user@example.com",
            source: .palette,
            appVersion: "1.8.5",
            appBuild: "24",
            osVersion: "macOS 14",
            architecture: "arm64"
        )
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: report.encoded()) as? [String: Any])
        XCTAssertEqual(object["area"] as? String, "remote_desktop")
        XCTAssertEqual(object["app_build"] as? String, "24")
        XCTAssertEqual(object["os_version"] as? String, "macOS 14")
        XCTAssertEqual(object["email"] as? String, "user@example.com")
        XCTAssertNil(object["rating"])
    }

    func testRejectsEmptyInvalidRatingAndProblemWithoutArea() {
        XCTAssertThrowsError(try FeedbackSubmission(source: .cli))
        XCTAssertThrowsError(try FeedbackSubmission(message: "\n ", source: .prompt))
        for rating in [0, 6, -1] {
            XCTAssertThrowsError(try FeedbackSubmission(rating: rating, source: .cli))
        }
        XCTAssertThrowsError(try FeedbackSubmission(category: .bug, message: "problem", source: .cli))
        XCTAssertThrowsError(try FeedbackSubmission(category: .bug, area: .terminal, source: .cli))
        XCTAssertThrowsError(try FeedbackSubmission(category: .bug, message: "problem", rating: 2, area: .terminal, source: .cli))
        XCTAssertThrowsError(try FeedbackSubmission(rating: 2, area: .terminal, source: .cli))
    }

    func testBoundsMatchJavaScriptUTF16AndRejectHeaderControls() throws {
        _ = try FeedbackSubmission(message: String(repeating: "😳", count: 5000), source: .cli)
        XCTAssertThrowsError(try FeedbackSubmission(message: String(repeating: "😳", count: 5001), source: .cli))
        XCTAssertThrowsError(try FeedbackSubmission(message: "a\0b", source: .cli))
        for email in ["a@b", "a@example.com\r\nBcc:x@example.com", "a\u{1}b@example.com"] {
            XCTAssertThrowsError(try FeedbackSubmission(rating: 3, email: email, source: .cli))
        }
        XCTAssertThrowsError(try FeedbackSubmission(rating: 3, source: .cli, appVersion: String(repeating: "a", count: 65)))
    }

    func testLegacyFeatureAndOtherStillRequireText() throws {
        for category in [FeedbackSubmission.Category.feature, .other] {
            _ = try FeedbackSubmission(category: category, message: "hello", source: .cli)
            XCTAssertThrowsError(try FeedbackSubmission(category: category, source: .cli))
        }
    }

    func testClientSendsOnlyExplicitPayloadAndRetainsSavedSuccessOnEmailFailure() async throws {
        let submission = try FeedbackSubmission(rating: 4, source: .cli, appVersion: "development")
        let client = FeedbackClient { request in
            XCTAssertEqual(request.url?.absoluteString, "https://support.gloamkit.net/v1/feedback")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            XCTAssertEqual(request.httpBody, try submission.encoded())
            return try Self.reply(201, #"{"ok":true,"id":"GX0000123","notification":"failed"}"#)
        }
        let receipt = try await client.submit(submission)
        XCTAssertEqual(receipt.id, "GX0000123", "A service from before the plain IDs still answers with GX")
        XCTAssertEqual(receipt.notification, "failed")
        let plain = FeedbackClient { _ in try Self.reply(201, #"{"ok":true,"id":"0000124","notification":"accepted"}"#) }
        let receiptID = try await plain.submit(submission).id
        XCTAssertEqual(receiptID, "0000124")
    }

    func testServerErrorsDoNotEchoResponseBodies() async throws {
        for status in [400, 429, 500, 503] {
            let client = FeedbackClient { _ in try Self.reply(status, "private provider details") }
            do {
                _ = try await client.submit(FeedbackSubmission(rating: 3, source: .cli))
                XCTFail("Expected HTTP error")
            } catch let error as FeedbackError {
                XCTAssertEqual(error, .server(status))
                XCTAssertFalse(error.localizedDescription.contains("private"))
            }
        }
    }

    func testShortServerReasonsAreShownAndUnreachableServiceMeansNotSent() async throws {
        let older = FeedbackClient { _ in try Self.reply(400, #"{"error":"Unknown field."}"#) }
        do {
            _ = try await older.submit(FeedbackSubmission(rating: 3, source: .menu))
            XCTFail("Expected a refusal")
        } catch let error as FeedbackError {
            XCTAssertEqual(error, .rejected("Unknown field."))
        }
        // Only a short plain reason in the service's own shape; anything else stays hidden.
        for body in [#"{"error":"<html>"}"#.replacingOccurrences(of: "<html>", with: "line\nbreak"), #"{"detail":"x"}"#] {
            let client = FeedbackClient { _ in try Self.reply(400, body) }
            do {
                _ = try await client.submit(FeedbackSubmission(rating: 3, source: .menu))
                XCTFail("Expected HTTP error")
            } catch let error as FeedbackError {
                XCTAssertEqual(error, .server(400))
            }
        }
        for code in [URLError.Code.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost] {
            let offline = FeedbackClient { _ in throw URLError(code) }
            do {
                _ = try await offline.submit(FeedbackSubmission(rating: 3, source: .menu))
                XCTFail("Expected not sent")
            } catch let error as FeedbackError {
                XCTAssertEqual(error, .notSent)
            }
        }
    }

    func testMessagesNameWhatIsWrong() {
        func message(_ make: () throws -> FeedbackSubmission) -> String? {
            do {
                _ = try make()
                return nil
            } catch {
                return error.localizedDescription
            }
        }
        XCTAssertEqual(
            message { try FeedbackSubmission(category: .bug, message: "x", source: .cli) },
            "A bug report needs a problem area."
        )
        XCTAssertEqual(
            message { try FeedbackSubmission(rating: 2, area: .terminal, source: .cli) },
            "A problem area applies to bug reports only."
        )
        XCTAssertEqual(
            message { try FeedbackSubmission(category: .bug, message: "x", rating: 2, area: .terminal, source: .cli) },
            "A rating applies to general feedback only."
        )
    }

    func testAmbiguousResponsesAndTransportFailuresAreNotRetried() async throws {
        for body in [
            "{}",
            "not JSON",
            #"{"ok":false,"id":"GX0000123"}"#,
            #"{"ok":true,"id":"uuid"}"#,
            #"{"ok":true,"id":"GX0000123\n"}"#,
            #"{"ok":true,"id":"123456"}"#,
            #"{"ok":true,"id":"12345678"}"#,
        ] {
            let client = FeedbackClient { _ in try Self.reply(201, body) }
            do {
                _ = try await client.submit(FeedbackSubmission(rating: 3, source: .cli))
                XCTFail("Expected unconfirmed result")
            } catch let error as FeedbackError {
                XCTAssertEqual(error, .unconfirmed)
            }
        }
        let failing = FeedbackClient { _ in throw URLError(.timedOut) }
        do {
            _ = try await failing.submit(FeedbackSubmission(rating: 3, source: .cli))
            XCTFail("Expected transport failure")
        } catch let error as FeedbackError {
            XCTAssertEqual(error, .unconfirmed)
        }
    }

    func testCancellationIsPreserved() async throws {
        let client = FeedbackClient { _ in throw URLError(.cancelled) }
        do {
            _ = try await client.submit(FeedbackSubmission(rating: 4, source: .cli))
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // The CLI maps this to exit code 130 rather than a network failure.
        }
    }

    func testReminderWaitsForTwoWeeksAndSevenDaysAsksTwiceAndStops() throws {
        let name = "FeedbackTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let reminder = FeedbackReminder(defaults: defaults)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func day(_ number: Double) -> Date {
            start.addingTimeInterval(number * 86400)
        }

        XCTAssertFalse(reminder.isDue(now: start))
        // Many launches on one day count once; six days are not enough even after two weeks.
        for hour in 0..<5 {
            reminder.recordUse(now: start.addingTimeInterval(Double(hour) * 600), calendar: calendar)
        }
        for number in 1...5 {
            reminder.recordUse(now: day(Double(number)), calendar: calendar)
        }
        XCTAssertFalse(reminder.isDue(now: day(20)))
        reminder.recordUse(now: day(6), calendar: calendar)
        XCTAssertFalse(reminder.isDue(now: day(13)), "Seven days of use, but not yet two weeks")
        XCTAssertTrue(reminder.isDue(now: day(14)))

        reminder.asked(now: day(14))
        XCTAssertFalse(reminder.isDue(now: day(73)))
        XCTAssertTrue(reminder.isDue(now: day(74)))
        reminder.asked(now: day(74))
        XCTAssertFalse(reminder.isDue(now: day(400)), "At most two reminders")

        let other = "FeedbackTests.\(UUID().uuidString)"
        let stopping = try FeedbackReminder(defaults: XCTUnwrap(UserDefaults(suiteName: other)))
        defer { UserDefaults().removePersistentDomain(forName: other) }
        for number in 0..<7 {
            stopping.recordUse(now: day(Double(number)), calendar: calendar)
        }
        XCTAssertTrue(stopping.isDue(now: day(30)))
        stopping.stop()
        XCTAssertFalse(stopping.isDue(now: day(30)))
    }

    @MainActor
    func testDraftsComposeTheReportAndKeepItWhenSendingFails() async throws {
        let name = "FeedbackTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let sent = Box()
        let client = FeedbackClient { request in
            sent.body = request.httpBody
            if sent.fail {
                throw URLError(.notConnectedToInternet)
            }
            return try Self.reply(201, #"{"ok":true,"id":"1234567","notification":"accepted"}"#)
        }
        let feedback = FeedbackDraft(kind: .feedback, client: client, reminder: FeedbackReminder(defaults: defaults))
        XCTAssertFalse(feedback.canSend)
        feedback.comments = "Words alone"
        XCTAssertFalse(feedback.canSend, "The App asks for a rating; the comment is optional")
        feedback.comments = ""
        feedback.rating = 4
        XCTAssertTrue(feedback.canSend)
        // General feedback has no email field; anything left there is not sent.
        feedback.email = "not an address"
        XCTAssertFalse(feedback.emailInvalid)
        await feedback.send()
        XCTAssertEqual(feedback.state, .sent("1234567"))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(sent.body)) as? [String: Any])
        XCTAssertEqual(object["category"] as? String, "feedback")
        XCTAssertEqual(object["rating"] as? Int, 4)
        XCTAssertNil(object["email"])

        let problem = FeedbackDraft(kind: .problem, client: client, reminder: FeedbackReminder(defaults: defaults))
        problem.source = .palette
        problem.problem = "The tab froze"
        XCTAssertFalse(problem.canSend, "A problem needs an area")
        problem.area = .terminal
        problem.reproduction = "  1. Open a tab  "
        XCTAssertEqual(problem.message, "The tab froze\n\nSteps to reproduce:\n1. Open a tab")
        problem.email = "not an address"
        XCTAssertTrue(problem.emailInvalid)
        XCTAssertFalse(problem.canSend)
        problem.email = "user@example.com"
        XCTAssertTrue(problem.canSend)

        sent.fail = true
        await problem.send()
        XCTAssertEqual(
            problem.state,
            .failed(T("Could not reach the feedback service. Nothing was sent. Check the network and try again."))
        )
        XCTAssertEqual(problem.problem, "The tab froze", "A failed send keeps the draft")
        let mail = try XCTUnwrap(problem.mailURL?.absoluteString)
        XCTAssertTrue(mail.hasPrefix("mailto:support@gloamkit.net?subject="))
        XCTAssertTrue(mail.contains("The%20tab%20froze"))

        sent.fail = false
        await problem.send()
        XCTAssertEqual(problem.state, .sent("1234567"))
        object = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(sent.body)) as? [String: Any])
        XCTAssertEqual(object["category"] as? String, "bug")
        XCTAssertEqual(object["area"] as? String, "terminal")
        XCTAssertEqual(object["source"] as? String, "palette")
        XCTAssertEqual(object["email"] as? String, "user@example.com")
        XCTAssertNil(object["rating"], "The rating belongs to general feedback only")
        XCTAssertNotNil(object["os_version"])
        XCTAssertEqual(problem.problem, "")
        XCTAssertFalse(FeedbackReminder(defaults: defaults).isDue(now: Date().addingTimeInterval(400 * 86400)))
    }

    func testHelpOpensTheGuideInTheAppLanguageOrEnglish() {
        let base = "https://github.com/LuckyFishOno/Gloamux/blob/main/docs/"
        XCTAssertEqual(UserGuide.url(for: "zh-Hant")?.absoluteString, base + "zh-TW/USER-GUIDE.md")
        for code in ["en", "ja", "es", "zh-Hans"] {
            XCTAssertEqual(UserGuide.url(for: code)?.absoluteString, base + "en/USER-GUIDE.md")
        }
    }

    private final class Box: @unchecked Sendable {
        var body: Data?
        var fail = false
    }

    private static func reply(_ status: Int, _ text: String) throws -> (Data, URLResponse) {
        let url = try XCTUnwrap(URL(string: "https://example.invalid"))
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        return (Data(text.utf8), response)
    }
}
