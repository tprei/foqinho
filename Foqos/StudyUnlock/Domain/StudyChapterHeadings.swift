import Foundation

enum StudyChapterHeadings {
  private static let candidateLimit = 4
  private static let maximumHeadingCharacters = 80
  private static let headingWords: Set<String> = ["capitulo", "cap", "chapter", "ch"]

  static func marks(in blocks: [StudyTextBlock]) -> [StudyChapterMark] {
    var marks: [StudyChapterMark] = []
    var lastNumber: Int?
    for block in blocks {
      guard case .pdfPage(let page) = block.origin else { continue }
      let headings = candidateLines(in: block.text).compactMap { chapterHeading(in: $0) }
      let numbers = Set(headings.map { $0.number })
      guard numbers.count == 1, let heading = headings.first else { continue }
      guard heading.number != lastNumber else { continue }
      lastNumber = heading.number
      marks.append(StudyChapterMark(title: heading.title, start: .pdfPage(page)))
    }
    return marks
  }

  private static func candidateLines(in text: String) -> [String] {
    let limit = candidateLimit
    var lines: [String] = []
    text.enumerateLines { line, stop in
      let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { return }
      lines.append(trimmed)
      if lines.count == limit { stop = true }
    }

    var candidates: [String] = []
    var index = 0
    while index < lines.count {
      if isBareHeadingWord(lines[index]), index + 1 < lines.count {
        candidates.append("\(lines[index]) \(lines[index + 1])")
        index += 2
      } else {
        candidates.append(lines[index])
        index += 1
      }
    }
    return candidates
  }

  private static func isBareHeadingWord(_ line: String) -> Bool {
    let tokens = foldedTokens(line)
    return tokens.count == 1 && headingWords.contains(tokens[0])
  }

  private static func chapterHeading(in line: String) -> (title: String, number: Int)? {
    guard line.count <= maximumHeadingCharacters else { return nil }
    let tokens = foldedTokens(line)
    guard tokens.count >= 2, headingWords.contains(tokens[0]) else { return nil }
    guard let number = headingNumber(in: tokens), !isBodyText(line) else { return nil }
    guard !isTableOfContentsEntry(tokens, number: number) else { return nil }
    return (title: line, number: number)
  }

  private static func headingNumber(in tokens: [String]) -> Int? {
    let opener = tokens.prefix(2).joined(separator: " ")
    let phrase = tokens.prefix(4).joined(separator: " ")
    let language = StudyLanguage.allCases.first { chapterValue(of: opener, in: $0) != nil }
    return language.flatMap { chapterValue(of: phrase, in: $0) }
  }

  private static func chapterValue(of text: String, in language: StudyLanguage) -> Int? {
    if case .chapter(let number)? = StudyPositionParser.parse(text, language: language) {
      return number
    }
    return nil
  }

  private static func isBodyText(_ line: String) -> Bool {
    let words = line.split(whereSeparator: { $0.isWhitespace })
    guard words.count > 2, let first = words[2].first else { return false }
    return first.isLowercase
  }

  private static func isTableOfContentsEntry(_ tokens: [String], number: Int) -> Bool {
    guard let last = tokens.last, last.allSatisfy({ $0.isASCII && $0.isNumber }) else {
      return false
    }
    return Int(last) != number
  }

  private static func foldedTokens(_ line: String) -> [String] {
    StudyText.folded(line)
      .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
      .map { String($0) }
  }
}
