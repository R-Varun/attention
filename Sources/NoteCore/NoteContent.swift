import Foundation

extension String {
    var trimmedNoteText: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Step {
    public static func parse(_ text: String) -> [Step] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            var body = String(line).trimmedNoteText
            // Strip one list prefix; keep punctuation inside the step as written.
            if let prefix = body.prefixMatch(of: /(?:[-+*•]|[0-9]+[.)])(?:\s+|$)/) {
                body = String(body[prefix.range.upperBound...])
            }

            var checked = false
            if let marker = body.prefixMatch(of: /(\[[ xX]\]|☐|☑|☒|✓|✔)\u{FE0F}?(?:\s+|$)/) {
                checked = marker.1 != "[ ]" && marker.1 != "☐"
                body = String(body[marker.range.upperBound...])
            }
            return body.isEmpty ? nil : Step(body, checked: checked)
        }
    }
}

extension Note {
    public var isEmpty: Bool {
        title.trimmedNoteText.isEmpty && detail.trimmedNoteText.isEmpty
            && blocker.trimmedNoteText.isEmpty && outcome.trimmedNoteText.isEmpty
            && steps.allSatisfy { $0.text.trimmedNoteText.isEmpty }
    }

    public var displayTitle: String {
        let heading = title.trimmedNoteText
        if !heading.isEmpty { return heading }
        for line in detail.split(whereSeparator: \.isNewline) {
            let text = String(line).trimmedNoteText
            if !text.isEmpty { return text }
        }
        for step in steps {
            let text = step.text.trimmedNoteText
            if !text.isEmpty { return text }
        }
        return "Untitled"
    }

    public var plainText: String {
        var sections: [String] = []
        let heading = title.trimmedNoteText
        let body = detail.trimmedNoteText
        let reason = blocker.trimmedNoteText
        let decision = outcome.trimmedNoteText
        if !heading.isEmpty { sections.append("# \(heading)") }
        if !body.isEmpty { sections.append(body) }

        let tasks = steps.compactMap { step -> String? in
            let text = step.text.trimmedNoteText
            guard !text.isEmpty else { return nil }
            return "- [\(step.checked ? "x" : " ")] \(text)"
        }
        if !tasks.isEmpty { sections.append(tasks.joined(separator: "\n")) }
        if !reason.isEmpty { sections.append("Blocker: \(reason)") }
        if !decision.isEmpty { sections.append("Outcome: \(decision)") }
        return sections.joined(separator: "\n\n")
    }

    public func matches(_ query: String) -> Bool {
        let fragment = query.trimmedNoteText
        guard !fragment.isEmpty else { return true }
        func containsFragment(_ text: String) -> Bool {
            text.range(of: fragment, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        return [title, detail, blocker, outcome, effortKey].contains(where: containsFragment)
            || steps.contains { containsFragment($0.text) }
    }

    public static let reviewInterval: TimeInterval = 48 * 60 * 60

    public func needsReview(at now: Date) -> Bool {
        phase == .open && !isEmpty && now.timeIntervalSince(touched) >= Self.reviewInterval
    }
}
