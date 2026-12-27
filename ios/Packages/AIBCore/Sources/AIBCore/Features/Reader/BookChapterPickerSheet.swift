import SwiftUI

public struct BookChapterPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let books: [AIBBook]
    private let currentBookCode: String
    private let currentChapter: Int
    private let editionShortCode: String
    private let onSelect: (String, Int) -> Void

    @State private var selectedTestament: String
    @State private var searchText: String = ""
    @State private var selectedBook: AIBBook?

    public init(
        books: [AIBBook],
        currentBookCode: String,
        currentChapter: Int,
        editionShortCode: String,
        onSelect: @escaping (String, Int) -> Void
    ) {
        self.books = books
        self.currentBookCode = currentBookCode
        self.currentChapter = currentChapter
        self.editionShortCode = editionShortCode
        self.onSelect = onSelect

        let initialTestament = books.first(where: { $0.code == currentBookCode })?.testament ?? "NT"
        _selectedTestament = State(initialValue: initialTestament)
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var filteredBooks: [AIBBook] {
        if !trimmedSearch.isEmpty {
            return books.filter {
                $0.name.lowercased().contains(trimmedSearch)
                    || $0.code.lowercased().contains(trimmedSearch)
            }
        }
        return books.filter { $0.testament == selectedTestament }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                AIBTheme.paper.ignoresSafeArea()

                if let book = selectedBook {
                    chapterGridView(for: book)
                } else {
                    bookPickerView
                }
            }
            .navigationTitle(selectedBook?.name ?? "Select Book")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if selectedBook != nil {
                        Button {
                            selectedBook = nil
                        } label: {
                            Label("Books", systemImage: "chevron.left")
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("Back to Books")
                        .accessibilityIdentifier("bookPicker.backButton")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("bookPicker.closeButton")
                }
            }
        }
    }

    private var bookPickerView: some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(AIBTheme.inkMuted)
                    TextField("Search books", text: $searchText)
                        .foregroundStyle(AIBTheme.ink)
                        .accessibilityIdentifier("bookPicker.searchField")
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(AIBTheme.inkMuted)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, searchText.isEmpty ? 12 : 4)
                .frame(minHeight: 44)
                .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(AIBTheme.rule, lineWidth: 1)
                )

                if trimmedSearch.isEmpty {
                    Picker("Testament", selection: $selectedTestament) {
                        Text("Old Testament").tag("OT")
                        Text("New Testament").tag("NT")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("bookPicker.testamentPicker")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if filteredBooks.isEmpty {
                ContentUnavailableView(
                    "No Matching Books",
                    systemImage: "book.closed",
                    description: Text("Try searching by book name or code.")
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredBooks) { book in
                            bookRow(book)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private func bookRow(_ book: AIBBook) -> some View {
        let isCurrent = book.code == currentBookCode
        return Button {
            selectedBook = book
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(book.name)
                        .font(.body.weight(isCurrent ? .semibold : .regular))
                        .foregroundStyle(book.isAvailableInEdition ? AIBTheme.ink : AIBTheme.inkMuted)
                        .lineLimit(1)

                    if !book.isAvailableInEdition {
                        Text("Full text in AIBM Main Bible")
                            .font(.caption)
                            .foregroundStyle(AIBTheme.inkMuted)
                    }
                }

                Spacer()

                Text("\(book.chapterCount) ch.")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AIBTheme.inkSecondary)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIBTheme.inkMuted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(
                isCurrent ? AIBTheme.paperSunken : AIBTheme.paperElevated,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isCurrent ? AIBTheme.primary : AIBTheme.rule, lineWidth: isCurrent ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bookPicker.book.\(book.code)")
    }

    private func chapterGridView(for book: AIBBook) -> some View {
        let columns = [GridItem(.adaptive(minimum: 52, maximum: 72), spacing: 10)]
        let chapters = Array(1...max(1, book.chapterCount))

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !book.isAvailableInEdition {
                    Text("\(editionShortCode) is a curated comparative study sampler. Select any chapter below to view comparative sampler passages or switch back to the complete 66-book AIBM Main Bible.")
                        .font(.footnote)
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AIBTheme.paperSunken, in: RoundedRectangle(cornerRadius: 10))
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(chapters, id: \.self) { chapter in
                        let isSelected = book.code == currentBookCode && chapter == currentChapter
                        Button {
                            onSelect(book.code, chapter)
                            dismiss()
                        } label: {
                            Text("\(chapter)")
                                .font(.body.weight(isSelected ? .bold : .medium).monospacedDigit())
                                .foregroundStyle(isSelected ? Color.white : AIBTheme.ink)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    isSelected ? AIBTheme.primary : AIBTheme.paperElevated,
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(isSelected ? AIBTheme.primary : AIBTheme.rule, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(book.name) Chapter \(chapter)")
                        .accessibilityIdentifier("bookPicker.chapter.\(chapter)")
                    }
                }
            }
            .padding(16)
        }
    }
}
