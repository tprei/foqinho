import XCTest

@testable import foqos

final class StudyChapterHeadingsTests: XCTestCase {
  private let id = UUID()
  private let importedAt = Date(timeIntervalSince1970: 1_800_000_000)

  private func pages(_ texts: [String]) -> [StudyTextBlock] {
    texts.enumerated().map { StudyTextBlock(origin: .pdfPage($0.offset + 1), text: $0.element) }
  }

  func testHeadingsBecomeChaptersOncePerChapter() {
    let blocks = pages([
      "O Ciclo da Água\nCapítulo 1: Evaporação\nO Sol aquece a água dos oceanos.",
      "Capítulo 1: Evaporação\nMais texto sobre o vapor.",
      "Capítulo 2: Condensação\nAs nuvens se formam.",
    ])

    XCTAssertEqual(
      StudyChapterHeadings.marks(in: blocks),
      [
        StudyChapterMark(title: "Capítulo 1: Evaporação", start: .pdfPage(1)),
        StudyChapterMark(title: "Capítulo 2: Condensação", start: .pdfPage(3)),
      ]
    )
  }

  func testTableOfContentsPageIsIgnored() {
    let blocks = pages([
      "Sumário\nCapítulo 1: Origem\nCapítulo 2: Método",
      "Capítulo 1: Origem\nA vida começou nos oceanos.",
      "Capítulo 2: Método\nObservar e medir.",
    ])

    XCTAssertEqual(
      StudyChapterHeadings.marks(in: blocks),
      [
        StudyChapterMark(title: "Capítulo 1: Origem", start: .pdfPage(2)),
        StudyChapterMark(title: "Capítulo 2: Método", start: .pdfPage(3)),
      ]
    )
  }

  func testSpelledAndRomanHeadingsInBothLanguages() {
    let blocks = pages([
      "CHAPTER TWO\nSome text.",
      "Capítulo 2\nMore text.",
      "Capítulo III\nEven more text.",
      "Capítulo 3\nAnd more text.",
    ])

    XCTAssertEqual(
      StudyChapterHeadings.marks(in: blocks),
      [
        StudyChapterMark(title: "CHAPTER TWO", start: .pdfPage(1)),
        StudyChapterMark(title: "Capítulo III", start: .pdfPage(3)),
      ]
    )
  }

  func testBodyTextMentioningAChapterIsNotAHeading() {
    let blocks = pages([
      "Veja o Capítulo 4 para saber mais.\nO vapor sobe do mar.",
      "Capítulo 4 explica que a evaporação depende do vento.\nMais texto da página.",
    ])

    XCTAssertEqual(StudyChapterHeadings.marks(in: blocks), [])
  }

  func testSpokenChapterFindsADetectedHeading() throws {
    let blocks = pages([
      "O Ciclo da Água\nCapítulo 1: Evaporação\nO Sol aquece a água dos oceanos.",
      "Capítulo 1: Evaporação\nMais texto sobre o vapor.",
      "Capítulo 2: Condensação\nAs nuvens se formam.",
    ])
    let extraction = StudyExtraction(
      title: "O Ciclo da Água",
      author: nil,
      format: .pdf,
      pageCount: blocks.count,
      blocks: blocks,
      chapters: StudyChapterHeadings.marks(in: blocks)
    )
    let index = StudyIndexer.index(extraction, id: id, importedAt: importedAt)
    let position = try XCTUnwrap(
      StudyPositionParser.parse("capítulo dois", language: .portugueseBrazil))
    let window = try XCTUnwrap(StudyRetriever.window(for: position, in: index))

    XCTAssertEqual(window.passages.map(\.locator), [.pdfPage(3)])
  }

  func testTableOfContentsEntriesWithPageNumbersAreIgnored() {
    let filler = "Texto corrido da página."
    let blocks = pages([
      filler,
      filler,
      filler,
      filler,
      "Sumário\nCapítulo 1 – Introdução 11\n1.1 Contexto 12\n1.2 Objetivos 13",
      filler,
      filler,
      filler,
      filler,
      filler,
      "Capítulo 1 – Introdução\nTexto",
    ])

    XCTAssertEqual(
      StudyChapterHeadings.marks(in: blocks),
      [StudyChapterMark(title: "Capítulo 1 – Introdução", start: .pdfPage(11))]
    )
  }

  func testSentenceStartingWithAChapterReferenceIsNotAHeading() {
    let blocks = pages([
      "Capítulo 2 mostrou que a respiração celular\nA glicose quebra o açúcar."
    ])

    XCTAssertEqual(StudyChapterHeadings.marks(in: blocks), [])
  }

  func testHeadingSplitAcrossTwoLinesIsJoined() {
    let blocks = pages(["CAPÍTULO\n3\nA Célula"])

    XCTAssertEqual(
      StudyChapterHeadings.marks(in: blocks),
      [StudyChapterMark(title: "CAPÍTULO 3", start: .pdfPage(1))]
    )
  }

  func testRepeatedOpenerLinesCountAsOneChapter() {
    let blocks = pages(["CAPÍTULO 3\nCapítulo 3 – A Célula\nTexto"])

    XCTAssertEqual(
      StudyChapterHeadings.marks(in: blocks),
      [StudyChapterMark(title: "CAPÍTULO 3", start: .pdfPage(1))]
    )
  }
}
