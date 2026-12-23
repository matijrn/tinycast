import Foundation
import Testing

@testable import Tinycast

extension QuickActionsSuite {
    @Suite("Quick Action Chat Prompt")
    struct QuickActionChatPromptTests {
        private static let spanish = Locale.Language(identifier: "es")

        @Test func aCustomActionSendsItsNameInstructionsAndTheSelection() throws {
            let action = CustomQuickAction(
                name: "Translate", instructions: "Español → inglés; otro idioma → español.")
            let message = try #require(
                QuickActionChatPrompt.message(
                    for: .custom(action), selection: "Good morning", to: Self.spanish))
            #expect(
                message
                    == "Translate\n\nEspañol → inglés; otro idioma → español.\n\nText:\nGood morning")
        }

        @Test func translateNamesTheTargetLanguageInSpanish() throws {
            let message = try #require(
                QuickActionChatPrompt.message(for: .translate, selection: "Hola", to: Self.spanish))
            #expect(message.hasPrefix("Traduce al español el texto que sigue."))
            #expect(message.hasSuffix("Texto:\nHola"))
        }

        @Test(arguments: [QuickAction.fixGrammar, .rewrite, .summarize])
        func actionsWithTheirOwnPanelKeepIt(_ action: QuickAction) {
            #expect(
                QuickActionChatPrompt.message(for: action, selection: "x", to: Self.spanish) == nil)
        }

        @Test(arguments: [("en-AR", "inglés"), ("es-419", "español")])
        func aRegionIsDroppedFromTheLanguageName(_ identifier: String, _ name: String) {
            #expect(QuickActionChatPrompt.name(of: Locale.Language(identifier: identifier)) == name)
        }
    }
}
