import SwiftUI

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

        applyContent(to: textView, coordinator: context.coordinator)
        return textView
    }

    public func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.onVerseTapped = onVerseTapped
        context.coordinator.onTextSelectionChanged = onTextSelectionChanged
        uiView.tintColor = UIColor(AIBTheme.primary)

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
            highlightSpans: highlightSpansByVerse
        )

        if context.coordinator.lastRenderKey != renderKey {
            let preservedRange = uiView.selectedRange
            context.coordinator.isUpdatingProgrammatically = true
            applyContent(to: uiView, coordinator: context.coordinator)
            if activeTextSelection != nil,
               preservedRange.length > 0,
               NSMaxRange(preservedRange) <= (uiView.attributedText?.length ?? 0) {
                uiView.selectedRange = preservedRange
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
            scrollToVerseIfPossible(targetVerse, in: uiView, coordinator: context.coordinator)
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
        let verseNumFont = UIFont.monospacedDigitSystemFont(ofSize: verseNumSize, weight: .semibold)

        let inkColor = UIColor(AIBTheme.ink)
        let primaryColor = UIColor(AIBTheme.primary)
        let mutedColor = UIColor(AIBTheme.inkMuted)

        let lineSpacing = max(0, bodySize * CGFloat(lineSpacingMultiplier - 1.0))
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        paragraphStyle.paragraphSpacing = isFlowingMode ? 16 : 10
        paragraphStyle.alignment = .natural

        let footnoteVerses = Set(payload.footnotes.map(\.verseStart))
        let attributed = NSMutableAttributedString()
        var ranges: [VerseTextRange] = []

        for (index, verse) in payload.verses.enumerated() {
            let blockStart = attributed.length
            let isBookmarked = bookmarksByVerse[verse.verse] != nil

            if showVerseNumbers {
                let numAttrs: [NSAttributedString.Key: Any] = [
                    .font: verseNumFont,
                    .foregroundColor: isBookmarked ? primaryColor : mutedColor,
                    .baselineOffset: 4,
                    .paragraphStyle: paragraphStyle
                ]
                attributed.append(NSAttributedString(string: "\(verse.verse)\u{00A0}", attributes: numAttrs))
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
        in textView: UITextView,
        coordinator: Coordinator
    ) {
        guard let rangeInfo = coordinator.verseRanges.first(where: { $0.verse.verse == targetVerse }) else {
            return
        }
        DispatchQueue.main.async {
            textView.layoutIfNeeded()
            guard let startPos = textView.position(from: textView.beginningOfDocument, offset: rangeInfo.blockRange.location),
                  let endPos = textView.position(from: startPos, offset: min(rangeInfo.blockRange.length, 20)),
                  let textRange = textView.textRange(from: startPos, to: endPos) else { return }
            let rect = textView.firstRect(for: textRange)
            guard !rect.isNull, !rect.isInfinite else { return }

            var ancestor: UIView? = textView.superview
            while let view = ancestor {
                if let scrollView = view as? UIScrollView, scrollView.isScrollEnabled {
                    let converted = textView.convert(rect, to: scrollView)
                    let targetY = max(0, converted.minY - scrollView.bounds.height * 0.25)
                    let maxOffset = max(0, scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom)
                    scrollView.setContentOffset(CGPoint(x: 0, y: min(targetY, maxOffset)), animated: true)
                    break
                }
                ancestor = view.superview
            }
        }
    }

    // MARK: - Supporting Types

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
        var lastScrollTrigger: Int = -1
        var isUpdatingProgrammatically = false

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
