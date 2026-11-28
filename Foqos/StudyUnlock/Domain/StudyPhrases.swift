import Foundation

struct StudyPhrases {
  let language: StudyLanguage

  init(language: StudyLanguage) {
    self.language = language
  }

  var askTitle: String {
    switch language {
    case .portugueseBrazil: return "Qual é o título do livro?"
    case .englishUS: return "What's the title of the book?"
    }
  }

  var askAuthor: String {
    switch language {
    case .portugueseBrazil: return "Quem é o autor? Se não souber, diga não sei."
    case .englishUS: return "Who's the author? If you're not sure, say I don't know."
    }
  }

  func askPosition(for mode: StudyMode) -> String {
    switch (mode, language) {
    case (.document, .portugueseBrazil):
      return "Em que parte você está? Diga, por exemplo, páginas 40 a 52, ou capítulo 3."
    case (.document, .englishUS):
      return "Where are you in the book? Say, for example, pages 40 to 52, or chapter 3."
    case (.modelKnowledge, .portugueseBrazil):
      return "Em que parte do livro você está? Pode dizer o capítulo, as páginas ou o tema."
    case (.modelKnowledge, .englishUS):
      return "Where are you in the book? Say the chapter, the pages or the topic."
    }
  }

  var askExplanation: String {
    switch language {
    case .portugueseBrazil: return "Agora explique, com suas palavras, o que você leu."
    case .englishUS: return "Now explain, in your own words, what you read."
    }
  }

  func followUp(feedback: String, question: String) -> String {
    "\(feedback) \(question)"
  }
}
