import AVFoundation
import SwiftUI

struct ReviewSwipeView: View {
    @ObservedObject var appState: AppState
    @State private var currentIndex: Int = 0
    @State private var showAnswer: Bool = false
    @State private var dragOffset: CGSize = .zero
    private let synthesizer = AVSpeechSynthesizer()

    private var reviewQueue: [SavedWord] {
        appState.words.sorted { $0.masteryLevel < $1.masteryLevel }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if reviewQueue.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "rectangle.stack.badge.plus")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text("Todavia no tienes palabras para repasar")
                            .font(.headline)
                        Text("Escribe con el teclado KeylaClone y toca palabras en la barra superior para agregarlas.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else if currentIndex >= reviewQueue.count {
                    VStack(spacing: 16) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(.green)
                        Text("Repaso completado")
                            .font(.title2.bold())
                        Button("Volver a repasar") {
                            currentIndex = 0
                            showAnswer = false
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    let word = reviewQueue[currentIndex]

                    Text("\(currentIndex + 1) / \(reviewQueue.count)")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    ZStack {
                        RoundedRectangle(cornerRadius: 24)
                            .fill(cardBackgroundColor)
                            .shadow(color: .black.opacity(0.12), radius: 12, y: 6)

                        VStack(spacing: 16) {
                            Text(word.targetLang.uppercased())
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.blue.opacity(0.12))
                                .clipShape(Capsule())

                            Text(word.targetWord)
                                .font(.largeTitle.bold())
                                .multilineTextAlignment(.center)

                            Button {
                                speak(word.targetWord, lang: word.targetLang)
                            } label: {
                                Label("Escuchar", systemImage: "speaker.wave.2.fill")
                                    .font(.subheadline)
                            }
                            .buttonStyle(.bordered)

                            Divider().padding(.horizontal, 24)

                            if showAnswer {
                                VStack(spacing: 8) {
                                    Text(word.sourceWord)
                                        .font(.title2.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    if !word.contextTarget.isEmpty {
                                        Text(word.contextTarget)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.center)
                                    }
                                    if !word.contextSource.isEmpty {
                                        Text(word.contextSource)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                            .italic()
                                            .multilineTextAlignment(.center)
                                    }
                                }
                            } else {
                                Text("Toca la tarjeta para ver el significado")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(28)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 360)
                    .padding(.horizontal, 24)
                    .offset(x: dragOffset.width, y: dragOffset.height * 0.2)
                    .rotationEffect(.degrees(Double(dragOffset.width) / 22.0))
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAnswer.toggle()
                        }
                    }
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                dragOffset = value.translation
                            }
                            .onEnded { value in
                                if value.translation.width > 110 {
                                    completeSwipe(word: word, known: true)
                                } else if value.translation.width < -110 {
                                    completeSwipe(word: word, known: false)
                                } else {
                                    withAnimation(.spring()) {
                                        dragOffset = .zero
                                    }
                                }
                            }
                    )

                    HStack(spacing: 36) {
                        Button {
                            completeSwipe(word: word, known: false)
                        } label: {
                            Label("Repasar", systemImage: "xmark.circle.fill")
                                .font(.headline)
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            completeSwipe(word: word, known: true)
                        } label: {
                            Label("Me la se", systemImage: "checkmark.circle.fill")
                                .font(.headline)
                                .foregroundStyle(.green)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("Repasar")
        }
    }

    private var cardBackgroundColor: Color {
        if dragOffset.width > 40 {
            return Color.green.opacity(0.15)
        } else if dragOffset.width < -40 {
            return Color.red.opacity(0.15)
        }
        return Color(uiColor: .secondarySystemGroupedBackground)
    }

    private func completeSwipe(word: SavedWord, known: Bool) {
        withAnimation(.easeOut(duration: 0.2)) {
            dragOffset = CGSize(width: known ? 500 : -500, height: 0)
        }
        Task {
            await appState.reviewWord(id: word.id, known: known)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            dragOffset = .zero
            showAnswer = false
            currentIndex += 1
        }
    }

    private func speak(_ text: String, lang: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: lang == "en" ? "en-US" : "es-ES")
        utterance.rate = 0.48
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }
}
