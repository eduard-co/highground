// Week 1 AI spike: xcrun swift run-on-device.swift cases.json > results.json
import Foundation
import FoundationModels

struct Case: Codable { let id, title: String; let facts, findings: [String]; let reference: String }

@Generable struct CoachReview: Codable {
    @Guide(description: "One or two sentences on what decided the match for this player") var summary: String
    @Guide(description: "What went well, each backed by a number from the data", .count(2)) var strengths: [String]
    @Guide(description: "What to fix, each backed by a number or time from the data", .count(2)) var mistakes: [String]
    @Guide(description: "Specific things to do next match, each fixing one of the mistakes", .count(3)) var actionItems: [String]
}
struct Result: Codable {
    let id, title, input, run: String; let seconds: Double; let tokens: Int
    let review: CoachReview?; let error: String?
}

let instructions = """
You are a Dota 2 coach reviewing one match for the player. Speak to them as "you".
Use only the data given. Never invent events, items, numbers or times.
Name the hero, item or time each point is about. Do not give generic advice such as "farm more" or "improve positioning".
If you are not sure what an item or ability does, do not describe it.
"""
let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let runs: [(String, GenerationOptions)] = [
    ("greedy", GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 900)),
    ("sample1", GenerationOptions(samplingMode: .random(probabilityThreshold: 0.9, seed: 1), temperature: 0.7, maximumResponseTokens: 900)),
    ("sample2", GenerationOptions(samplingMode: .random(probabilityThreshold: 0.9, seed: 2), temperature: 0.7, maximumResponseTokens: 900)),
]
var out: [Result] = []
for c in cases {
    for input in ["facts", "facts+findings"] {
        var prompt = "Match data:\n" + c.facts.map { "- " + $0 }.joined(separator: "\n")
        if input == "facts+findings" {
            prompt += "\n\nWhat the analysis found, most important first. Base the review on these:\n" + c.findings.map { "- " + $0 }.joined(separator: "\n")
        }
        prompt += "\n\nReview this match."
        let tokens = (try? await SystemLanguageModel.default.tokenCount(for: prompt)) ?? -1
        for (name, options) in runs {
            let session = LanguageModelSession(instructions: instructions)
            let start = Date()
            var review: CoachReview?, failure: String?
            do { review = try await session.respond(to: prompt, generating: CoachReview.self, options: options).content }
            catch { failure = String(describing: error) }
            out.append(Result(id: c.id, title: c.title, input: input, run: name,
                              seconds: Date().timeIntervalSince(start), tokens: tokens, review: review, error: failure))
            FileHandle.standardError.write(Data("\(c.title) \(input) \(name) \(failure ?? "ok")\n".utf8))
        }
    }
}
let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
print(String(decoding: try encoder.encode(out), as: UTF8.self))
