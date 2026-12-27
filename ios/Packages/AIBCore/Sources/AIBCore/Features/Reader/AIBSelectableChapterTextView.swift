import Foundation
import SwiftUI

struct AIBVerseUTF16Span: Sendable, Equatable {
    let verseNumber: Int
    let textRange: NSRange
}

enum AIBScrollTaskGuard {
    static func shouldApplyScroll(
        expectedChapterIdentity: String,
        expectedTargetVerse: Int,
        currentChapterIdentity: String?,
        currentFocusedVerse: Int?
    ) -> Bool {
        currentChapterIdentity == expectedChapterIdentity
            && currentFocusedVerse == expectedTargetVerse
    }
}

enum AIBTextSelectionRangeMapper {
    static func mapToNSRange(
        _ selection: AIBTextRangeSelection,
        spans: [AIBVerseUTF16Span]
    ) -> NSRange? {
        guard !selection.isEmpty,
              let startSpan = spans.first(where: { $0.verseNumber == selection.start.verse }),
              let endSpan = spans.first(where: { $0.verseNumber == selection.end.verse }) else {
            return nil
        }
        let clampedStart = min(max(selection.start.charOffset, 0), startSpan.textRange.length)
        let clampedEnd = min(max(selection.end.charOffset, 0), endSpan.textRange.length)
        let globalStart = startSpan.textRange.location + clampedStart
        let globalEnd = endSpan.textRange.location + clampedEnd
        guard globalEnd > globalStart else { return nil }
        return NSRange(location: globalStart, length: globalEnd - globalStart)
    }
}

#if canImport(UIKit)
import UIKit

/// Native UIKit-backed scripture chapter renderer supporting both Verse-by-Verse and Flowing
/// paragraph layouts with true iOS drag-handle text selection across words and multiple verses,
/// while preserving single-tap verse actions.
public struct AIBSelectableChapterTextView: UIViewRepresentable {
    public let payload: AIBChapterPayload
    public let fontScale: Double
    public let lineSpacingMultiplier: Double
    public let isFlowingMode: Bool
    public let showVerseNumbers: Bool
    public let bookmarksByVerse: [Int: AIBBookmark]
    public let highlightSpansByVerse: [Int: [AIBHighlight]]
    public let activeTextSelection: AIBTextRangeSelection?
    public let focusedVerse: Int?
    public let focusedSearchTerms: [String]
    public let scrollToVerse: Int?
    public let scrollToVerseTrigger: Int
    public let onVerseTapped: (AIBVerse) -> Void
    public let onTextSelectionChanged: (AIBTextRangeSelection?) -> Void

    public init(
        payload: AIBChapterPayload,
        fontScale: Double,
        lineSpacingMultiplier: Double,
        isFlowingMode: Bool,
        showVerseNumbers: Bool,
        bookmarksByVerse: [Int: AIBBookmark],
        highlightSpansByVerse: [Int: [AIBHighlight]],
        activeTextSelection: AIBTextRangeSelection?,
        focusedVerse: Int? = nil,
        focusedSearchTerms: [String] = [],
        scrollToVerse: Int?,
        scrollToVerseTrigger: Int,
        onVerseTapped: @escaping (AIBVerse) -> Void,
        onTextSelectionChanged: @escaping (AIBTextRangeSelection?) -> Void
    ) {
        self.payload = payload
        self.fontScale = fontScale
        self.lineSpacingMultiplier = lineSpacingMultiplier
        self.isFlowingMode = isFlowingMode
        self.showVerseNumbers = showVerseNumbers
        self.bookmarksByVerse = bookmarksByVerse
        self.highlightSpansByVerse = highlightSpansByVerse
        self.activeTextSelection = activeTextSelection
        self.focusedVerse = focusedVerse
        self.focusedSearchTerms = focusedSearchTerms
        self.scrollToVerse = scrollToVerse
        self.scrollToVerseTrigger = scrollToVerseTrigger
        self.onVerseTapped = onVerseTapped
        self.onTextSelectionChanged = onTextSelectionChanged
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(
            onVerseTapped: onVerseTapped,
            onTextSelectionChanged: onTextSelectionChanged
        )
    }

    public func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        textView.textContainer.lineFragmentPadding = 0
        textView.tintColor = UIColor(AIBTheme.primary)
        textView.delegate = context.coordinator
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentHuggingPriority(.required, for: .vertical)

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        textView.addGestureRecognizer(tap)
        context.coordinator.textView = textView

        let chapterIdentity = "\(payload.editionSlug):\(payload.book.code):\(payload.chapter)"
        context.coordinator.currentChapterIdentity = chapterIdentity
        context.coordinator.currentFocusedVerse = focusedVerse
        applyContent(to: textView, coordinator: context.coordinator)
        if let targetVerse = scrollToVerse {
            context.coordinator.lastScrollTrigger = scrollToVerseTrigger
            scrollToVerseIfPossible(
                targetVerse,
                chapterIdentity: chapterIdentity,
                in: textView,
                coordinator: context.coordinator
            )
        }
        return textView
    }

    public func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.onVerseTapped = onVerseTapped
        context.coordinator.onTextSelectionChanged = onTextSelectionChanged
        uiView.tintColor = UIColor(AIBTheme.primary)

        let chapterIdentity = "\(payload.editionSlug):\(payload.book.code):\(payload.chapter)"
        let didChangeChapter = context.coordinator.currentChapterIdentity != nil
            && context.coordinator.currentChapterIdentity != chapterIdentity
        context.coordinator.currentChapterIdentity = chapterIdentity
        context.coordinator.currentFocusedVerse = focusedVerse

        if didChangeChapter || (scrollToVerse == nil && focusedVerse == nil) {
            context.coordinator.scrollTask?.cancel()
            context.coordinator.scrollTask = nil
        }

        let renderKey = RenderKey(
            editionSlug: payload.editionSlug,
            bookCode: payload.book.code,
            chapter: payload.chapter,
            verseCount: payload.verses.count,
            fontScale: fontScale,
            lineSpacingMultiplier: lineSpacingMultiplier,
            isFlowingMode: isFlowingMode,
            showVerseNumbers: showVerseNumbers,
            bookmarkedVerses: Set(bookmarksByVerse.keys),
            highlightSpans: highlightSpansByVerse,
            focusedVerse: focusedVerse,
            focusedSearchTerms: focusedSearchTerms
        )

        let typographyKey = TypographyReflowKey(
            editionSlug: payload.editionSlug,
            bookCode: payload.book.code,
            chapter: payload.chapter,
            fontScale: fontScale,
            lineSpacingMultiplier: lineSpacingMultiplier,
            isFlowingMode: isFlowingMode,
            showVerseNumbers: showVerseNumbers
        )
        let didReflowTypography = !didChangeChapter
            && context.coordinator.lastTypographyKey != nil
            && context.coordinator.lastTypographyKey != typographyKey
        context.coordinator.lastTypographyKey = typographyKey

        if context.coordinator.lastRenderKey != renderKey {
            context.coordinator.isUpdatingProgrammatically = true
            applyContent(to: uiView, coordinator: context.coordinator)
            if let selection = activeTextSelection,
               !selection.isEmpty,
               let mappedRange = Coordinator.mapTextSelectionToNSRange(
                   selection,
                   verseRanges: context.coordinator.verseRanges
               ),
               NSMaxRange(mappedRange) <= (uiView.attributedText?.length ?? 0) {
                uiView.selectedRange = mappedRange
            }
            context.coordinator.isUpdatingProgrammatically = false
            context.coordinator.lastRenderKey = renderKey
        }

        if activeTextSelection == nil, uiView.selectedRange.length > 0 {
            context.coordinator.isUpdatingProgrammatically = true
            uiView.selectedRange = NSRange(location: 0, length: 0)
            context.coordinator.isUpdatingProgrammatically = false
        }

        if let targetVerse = scrollToVerse,
           context.coordinator.lastScrollTrigger != scrollToVerseTrigger {
            context.coordinator.lastScrollTrigger = scrollToVerseTrigger
            scrollToVerseIfPossible(
                targetVerse,
                chapterIdentity: chapterIdentity,
                in: uiView,
                coordinator: context.coordinator
            )
        } else if didReflowTypography, let pinnedVerse = focusedVerse {
            scrollToVerseIfPossible(
                pinnedVerse,
                chapterIdentity: chapterIdentity,
                in: uiView,
                coordinator: context.coordinator
            )
        }
    }

    public func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: UITextView,
        context: Context
    ) -> CGSize? {
        let width = proposal.width ?? UIScreen.main.bounds.width
        guard width > 0 else { return nil }
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fitted.height))
    }

    // MARK: - Attributed Content Builder

    private func applyContent(to textView: UITextView, coordinator: Coordinator) {
        let clampedScale = ReaderPreferences.clampFontScale(fontScale)
        let bodySize = CGFloat(19.0 * clampedScale)
        let verseNumSize = CGFloat(12.0 * clampedScale)

        let bodyDescriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body)
            .withDesign(.serif) ?? UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body)
        let bodyFont = UIFont(descriptor: bodyDescriptor, size: bodySize)
        let semiboldBodyDescriptor = bodyDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]
        ])
        let semiboldBodyFont = UIFont(descriptor: semiboldBodyDescriptor, size: bodySize)
        let verseNumFont = UIFont.monospacedDigitSystemFont(ofSize: verseNumSize, weight: .semibold)
        let focusedVerseNumFont = UIFont.monospacedDigitSystemFont(ofSize: verseNumSize * 1.08, weight: .bold)

        let inkColor = UIColor(AIBTheme.ink)
        let primaryColor = UIColor(AIBTheme.primary)
        let mutedColor = UIColor(AIBTheme.inkMuted)
        let arrivalWashColor = UIColor(AIBTheme.searchArrivalVerseWash)
        let arrivalTermColor = UIColor(AIBTheme.searchArrivalTermFill)

        let lineSpacing = max(0, bodySize * CGFloat(lineSpacingMultiplier - 1.0))
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        paragraphStyle.paragraphSpacing = isFlowingMode ? 16 : 10
        paragraphStyle.alignment = .natural

        let cleanedSearchTerms = focusedSearchTerms
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let footnoteVerses = Set(payload.footnotes.map(\.verseStart))
        let attributed = NSMutableAttributedString()
        var ranges: [VerseTextRange] = []

        for (index, verse) in payload.verses.enumerated() {
            let blockStart = attributed.length
            let isBookmarked = bookmarksByVerse[verse.verse] != nil
            let isFocused = (focusedVerse == verse.verse)

            if showVerseNumbers {
                if isFocused {
                    let badgeAttrs: [NSAttributedString.Key: Any] = [
                        .font: focusedVerseNumFont,
                        .foregroundColor: primaryColor,
                        .backgroundColor: arrivalTermColor,
                        .baselineOffset: 4,
                        .paragraphStyle: paragraphStyle
                    ]
                    attributed.append(NSAttributedString(string: "\u{00A0}\(verse.verse)\u{00A0}", attributes: badgeAttrs))
                    attributed.append(NSAttributedString(string: "\u{00A0}", attributes: [
                        .font: bodyFont,
                        .paragraphStyle: paragraphStyle
                    ]))
                } else {
                    let numAttrs: [NSAttributedString.Key: Any] = [
                        .font: verseNumFont,
                        .foregroundColor: isBookmarked ? primaryColor : mutedColor,
                        .baselineOffset: 4,
                        .paragraphStyle: paragraphStyle
                    ]
                    attributed.append(NSAttributedString(string: "\(verse.verse)\u{00A0}", attributes: numAttrs))
                }
            } else if isFocused {
                let markerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: bodySize * 0.88, weight: .bold),
                    .foregroundColor: primaryColor,
                    .paragraphStyle: paragraphStyle
                ]
                attributed.append(NSAttributedString(string: "\u{25B8}\u{00A0}", attributes: markerAttrs))
            }

            if isBookmarked {
                let config = UIImage.SymbolConfiguration(pointSize: verseNumSize, weight: .semibold)
                if let img = UIImage(systemName: "bookmark.fill", withConfiguration: config)?
                    .withTintColor(primaryColor, renderingMode: .alwaysOriginal) {
                    let attachment = NSTextAttachment()
                    attachment.image = img
                    attachment.bounds = CGRect(x: 0, y: 2, width: img.size.width, height: img.size.height)
                    attributed.append(NSAttributedString(attachment: attachment))
                    attributed.append(NSAttributedString(string: "\u{00A0}", attributes: [
                        .font: bodyFont,
                        .paragraphStyle: paragraphStyle
                    ]))
                }
            }

            let textStart = attributed.length
            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: bodyFont,
                .foregroundColor: inkColor,
                .paragraphStyle: paragraphStyle
            ]
            attributed.append(NSAttributedString(string: verse.text, attributes: bodyAttrs))
            let textEnd = attributed.length
            let textLen = textEnd - textStart

            if isFocused, textLen > 0 {
                attributed.addAttribute(
                    .backgroundColor,
                    value: arrivalWashColor,
                    range: NSRange(location: textStart, length: textLen)
                )
            }

            // Apply persisted whole-verse & word/phrase span highlights
            let spans = highlightSpansByVerse[verse.verse] ?? []
            for hl in spans {
                let s = min(max(hl.startChar ?? 0, 0), textLen)
                let e = min(max(hl.endChar ?? textLen, s), textLen)
                if s < e {
                    attributed.addAttribute(
                        .backgroundColor,
                        value: UIColor(AIBTheme.highlightFill(for: hl.color)),
                        range: NSRange(location: textStart + s, length: e - s)
                    )
                }
            }

            // Emphasize exact matched search terms inside the focused target verse
            if isFocused, !cleanedSearchTerms.isEmpty, textLen > 0 {
                let nsVerse = verse.text as NSString
                for term in cleanedSearchTerms {
                    var searchRange = NSRange(location: 0, length: nsVerse.length)
                    while searchRange.location < nsVerse.length {
                        let found = nsVerse.range(
                            of: term,
                            options: [.caseInsensitive, .diacriticInsensitive],
                            range: searchRange
                        )
                        guard found.location != NSNotFound, found.length > 0 else { break }
                        let globalRange = NSRange(location: textStart + found.location, length: found.length)
                        if NSMaxRange(globalRange) <= textEnd {
                            attributed.addAttributes([
                                .backgroundColor: arrivalTermColor,
                                .font: semiboldBodyFont,
                                .underlineStyle: NSUnderlineStyle.single.rawValue,
                                .underlineColor: primaryColor
                            ], range: globalRange)
                        }
                        let nextLoc = NSMaxRange(found)
                        guard nextLoc <= nsVerse.length else { break }
                        searchRange = NSRange(location: nextLoc, length: nsVerse.length - nextLoc)
                    }
                }
            }

            if footnoteVerses.contains(verse.verse) {
                let fnAttrs: [NSAttributedString.Key: Any] = [
                    .font: verseNumFont,
                    .foregroundColor: primaryColor,
                    .baselineOffset: 4,
                    .paragraphStyle: paragraphStyle
                ]
                attributed.append(NSAttributedString(string: " *", attributes: fnAttrs))
            }

            let blockEnd = attributed.length
            ranges.append(
                VerseTextRange(
                    verse: verse,
                    blockRange: NSRange(location: blockStart, length: blockEnd - blockStart),
                    textRange: NSRange(location: textStart, length: textLen)
                )
            )

            if index < payload.verses.count - 1 {
                let separator: String
                if isFlowingMode {
                    separator = ((index + 1) % 5 == 0) ? "\n" : " "
                } else {
                    separator = "\n"
                }
                attributed.append(NSAttributedString(string: separator, attributes: bodyAttrs))
            }
        }

        coordinator.verseRanges = ranges
        textView.attributedText = attributed
    }

    private func scrollToVerseIfPossible(
        _ targetVerse: Int,
        chapterIdentity: String,
        in textView: UITextView,
        coordinator: Coordinator
    ) {
        coordinator.scrollTask?.cancel()
        coordinator.scrollTask = Task { @MainActor [weak textView, weak coordinator] in
            // Execute across progressive layout stabilization ticks so TextKit 2 lazy paragraphs
            // and SwiftUI's outer UIScrollView contentSize settle accurately at any font scale.
            for delayMs in [0, 45, 140, 260] {
                if delayMs > 0 {
                    try? await Task.sleep(for: .milliseconds(delayMs))
                }
                guard !Task.isCancelled,
                      let textView,
                      let coordinator,
                      AIBScrollTaskGuard.shouldApplyScroll(
                          expectedChapterIdentity: chapterIdentity,
                          expectedTargetVerse: targetVerse,
                          currentChapterIdentity: coordinator.currentChapterIdentity,
                          currentFocusedVerse: coordinator.currentFocusedVerse
                      ) else {
                    return
                }
                guard textView.window != nil,
                      textView.bounds.width > 0,
                      let rangeInfo = coordinator.verseRanges.first(where: { $0.verse.verse == targetVerse }) else {
                    continue
                }

                if let tlm = textView.textLayoutManager {
                    tlm.ensureLayout(for: tlm.documentRange)
                } else {
                    textView.layoutManager.ensureLayout(for: textView.textContainer)
                }
                textView.invalidateIntrinsicContentSize()
                textView.layoutIfNeeded()

                guard let startPos = textView.position(from: textView.beginningOfDocument, offset: rangeInfo.blockRange.location),
                      let endPos = textView.position(from: startPos, offset: max(1, min(rangeInfo.blockRange.length, 24))),
                      let textRange = textView.textRange(from: startPos, to: endPos) else {
                    continue
                }
                let rect = textView.firstRect(for: textRange)
                guard !rect.isNull, !rect.isInfinite, rect.height > 0 else { continue }

                var ancestor: UIView? = textView.superview
                while let view = ancestor {
                    if let scrollView = view as? UIScrollView, scrollView.isScrollEnabled {
                        scrollView.layoutIfNeeded()
                        let converted = textView.convert(rect, to: scrollView)
                        let targetY = max(0, converted.minY - scrollView.bounds.height * 0.22)
                        let contentHeight = max(scrollView.contentSize.height, textView.frame.maxY + 24)
                        let maxOffset = max(0, contentHeight - scrollView.bounds.height + scrollView.adjustedContentInset.bottom)
                        let clampedY = min(targetY, maxOffset)
                        if abs(scrollView.contentOffset.y - clampedY) > 2.0 {
                            scrollView.setContentOffset(CGPoint(x: 0, y: clampedY), animated: delayMs > 0 && delayMs <= 60)
                        }
                        break
                    }
                    ancestor = view.superview
                }
            }
        }
    }

    // MARK: - Supporting Types

    struct TypographyReflowKey: Equatable {
        let editionSlug: String
        let bookCode: String
        let chapter: Int
        let fontScale: Double
        let lineSpacingMultiplier: Double
        let isFlowingMode: Bool
        let showVerseNumbers: Bool
    }

    struct RenderKey: Equatable {
        let editionSlug: String
        let bookCode: String
        let chapter: Int
        let verseCount: Int
        let fontScale: Double
        let lineSpacingMultiplier: Double
        let isFlowingMode: Bool
        let showVerseNumbers: Bool
        let bookmarkedVerses: Set<Int>
        let highlightSpans: [Int: [AIBHighlight]]
        let focusedVerse: Int?
        let focusedSearchTerms: [String]
    }

    struct VerseTextRange {
        let verse: AIBVerse
        let blockRange: NSRange
        let textRange: NSRange
    }

    public final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var onVerseTapped: (AIBVerse) -> Void
        var onTextSelectionChanged: (AIBTextRangeSelection?) -> Void
        weak var textView: UITextView?
        var verseRanges: [VerseTextRange] = []
        var lastRenderKey: RenderKey?
        var lastTypographyKey: TypographyReflowKey?
        var currentChapterIdentity: String?
        var currentFocusedVerse: Int?
        var lastScrollTrigger: Int = -1
        var scrollTask: Task<Void, Never>?
        var isUpdatingProgrammatically = false

        static func mapTextSelectionToNSRange(
            _ selection: AIBTextRangeSelection,
            verseRanges: [VerseTextRange]
        ) -> NSRange? {
            let spans = verseRanges.map {
                AIBVerseUTF16Span(verseNumber: $0.verse.verse, textRange: $0.textRange)
            }
            return AIBTextSelectionRangeMapper.mapToNSRange(selection, spans: spans)
        }

        init(
            onVerseTapped: @escaping (AIBVerse) -> Void,
            onTextSelectionChanged: @escaping (AIBTextRangeSelection?) -> Void
        ) {
            self.onVerseTapped = onVerseTapped
            self.onTextSelectionChanged = onTextSelectionChanged
        }

        public func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended, let textView else { return }

            // If a text selection is active, tapping clears it cleanly
            if textView.selectedRange.length > 0 {
                textView.selectedRange = NSRange(location: 0, length: 0)
                onTextSelectionChanged(nil)
                return
            }

            let location = recognizer.location(in: textView)
            guard let closestPos = textView.closestPosition(to: location) else { return }
            let charIndex = textView.offset(from: textView.beginningOfDocument, to: closestPos)

            if let match = verseRanges.first(where: { NSLocationInRange(charIndex, $0.blockRange) }) {
                onVerseTapped(match.verse)
            } else if let nearest = verseRanges.min(by: { lhs, rhs in
                distance(from: charIndex, to: lhs.blockRange) < distance(from: charIndex, to: rhs.blockRange)
            }) {
                onVerseTapped(nearest.verse)
            }
        }

        public func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isUpdatingProgrammatically else { return }
            let range = textView.selectedRange
            guard range.length > 0 else {
                onTextSelectionChanged(nil)
                return
            }
            guard let selection = mapNSRangeToTextSelection(range) else {
                onTextSelectionChanged(nil)
                return
            }
            onTextSelectionChanged(selection)
        }

        @available(iOS 16.0, *)
        public func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            // Suppress default system popup so the custom Scripture Selection Action Bar
            // (Highlight swatches, Copy with clean citation, Bookmark) is unobstructed.
            UIMenu(children: [])
        }

        private func mapNSRangeToTextSelection(_ range: NSRange) -> AIBTextRangeSelection? {
            let selStart = range.location
            let selEnd = NSMaxRange(range)
            guard selStart < selEnd, !verseRanges.isEmpty else { return nil }

            var startPoint: AIBVerseCharPoint?
            var endPoint: AIBVerseCharPoint?

            for info in verseRanges {
                let tStart = info.textRange.location
                let tEnd = NSMaxRange(info.textRange)
                if selEnd <= tStart || selStart >= tEnd {
                    continue
                }
                let localStart = max(0, selStart - tStart)
                let localEnd = min(info.textRange.length, selEnd - tStart)
                if localStart < localEnd {
                    if startPoint == nil {
                        startPoint = AIBVerseCharPoint(verse: info.verse.verse, charOffset: localStart)
                    }
                    endPoint = AIBVerseCharPoint(verse: info.verse.verse, charOffset: localEnd)
                }
            }

            guard let startPoint, let endPoint, startPoint < endPoint else { return nil }
            return AIBTextRangeSelection(anchor: startPoint, focus: endPoint)
        }

        private func distance(from index: Int, to range: NSRange) -> Int {
            if index < range.location {
                return range.location - index
            }
            let end = NSMaxRange(range)
            if index > end {
                return index - end
            }
            return 0
        }
    }
}
#endif
