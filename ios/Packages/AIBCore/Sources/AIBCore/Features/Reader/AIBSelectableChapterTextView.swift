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

enum AIBLongPressSelectionHelper {
    /// Resolves the target selection range for a press/drag point inside or adjacent to a verse.
    /// When `charIndex` is inside `verseTextRange` and word tokenization returns `nil` (for example
    /// on punctuation/whitespace like `", "`), returns a 1-character range at `charIndex` instead of
    /// jumping to the entire verse. Reserves the full-verse fallback for positions outside `verseTextRange`
    /// (verse numbers, bookmark icon, or trailing whitespace).
    static func resolveSelectionRange(
        charIndex: Int,
        wordRange: NSRange?,
        verseTextRange: NSRange
    ) -> NSRange? {
        guard verseTextRange.length > 0 else { return nil }

        if NSLocationInRange(charIndex, verseTextRange) {
            if let wordRange {
                let clampedStart = max(verseTextRange.location, wordRange.location)
                let clampedEnd = min(NSMaxRange(verseTextRange), NSMaxRange(wordRange))
                if clampedEnd > clampedStart {
                    return NSRange(location: clampedStart, length: clampedEnd - clampedStart)
                }
            }
            let clampedChar = min(max(charIndex, verseTextRange.location), NSMaxRange(verseTextRange) - 1)
            return NSRange(location: clampedChar, length: 1)
        }

        return verseTextRange
    }

    /// Combines an anchor range and current drag range, returning `nil` if either is missing or
    /// if the resulting range would exceed `textLength` (preventing `NSRangeException` after reflow).
    static func clampedCombinedRange(
        anchor: NSRange?,
        current: NSRange?,
        textLength: Int
    ) -> NSRange? {
        guard let anchor,
              let current,
              textLength > 0,
              anchor.location >= 0,
              current.location >= 0 else {
            return nil
        }
        let start = min(anchor.location, current.location)
        let end = max(NSMaxRange(anchor), NSMaxRange(current))
        guard start >= 0, end > start, end <= textLength else {
            return nil
        }
        return NSRange(location: start, length: end - start)
    }
}

/// Ensures an outer scroll lock acquired during a hold-and-drag gesture is always released
/// on gesture end, view dismantle, or deallocation.
final class AIBScrollLockToken {
    private var onUnlock: (() -> Void)?

    init(onUnlock: @escaping () -> Void) {
        self.onUnlock = onUnlock
    }

    func unlock() {
        let callback = onUnlock
        onUnlock = nil
        callback?()
    }

    deinit {
        unlock()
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
/// paragraph layouts with true iOS press-and-hold drag-handle text selection across words and
/// multiple verses. Single taps never open the verse action sheet (preventing accidental triggers
/// while scrolling) and only dismiss an active text selection.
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
        self.onTextSelectionChanged = onTextSelectionChanged
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(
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

        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.45
        longPress.cancelsTouchesInView = true
        longPress.delegate = context.coordinator
        textView.addGestureRecognizer(longPress)

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        tap.cancelsTouchesInView = false
        tap.require(toFail: longPress)
        tap.delegate = context.coordinator
        textView.addGestureRecognizer(tap)
        context.coordinator.textView = textView
        context.coordinator.longPressRecognizer = longPress
        context.coordinator.tapRecognizer = tap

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
        context.coordinator.onTextSelectionChanged = onTextSelectionChanged
        uiView.tintColor = UIColor(AIBTheme.primary)
        context.coordinator.configureEnclosingScrollViewIfNeeded(for: uiView)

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

    public static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinator) {
        coordinator.scrollTask?.cancel()
        coordinator.scrollTask = nil
        coordinator.unlockScrollIfNeeded()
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

        coordinator.longPressAnchorRange = nil
        coordinator.unlockScrollIfNeeded()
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
        var onTextSelectionChanged: (AIBTextRangeSelection?) -> Void
        weak var textView: UITextView?
        weak var longPressRecognizer: UILongPressGestureRecognizer?
        weak var tapRecognizer: UITapGestureRecognizer?
        var verseRanges: [VerseTextRange] = []
        var lastRenderKey: RenderKey?
        var lastTypographyKey: TypographyReflowKey?
        var currentChapterIdentity: String?
        var currentFocusedVerse: Int?
        var lastScrollTrigger: Int = -1
        var scrollTask: Task<Void, Never>?
        var isUpdatingProgrammatically = false
        var longPressAnchorRange: NSRange?
        // ARC automatically triggers `AIBScrollLockToken.deinit` -> `unlock()` if Coordinator deallocates mid-drag.
        private var scrollLockToken: AIBScrollLockToken?

        func unlockScrollIfNeeded() {
            scrollLockToken?.unlock()
            scrollLockToken = nil
            longPressAnchorRange = nil
        }

        private func lockScroll(for textView: UITextView) {
            unlockScrollIfNeeded()
            guard let scrollView = enclosingScrollView(for: textView) else { return }
            scrollView.delaysContentTouches = false
            scrollView.isScrollEnabled = false
            scrollLockToken = AIBScrollLockToken { [weak scrollView] in
                Task { @MainActor in
                    scrollView?.isScrollEnabled = true
                }
            }
        }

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
            onTextSelectionChanged: @escaping (AIBTextRangeSelection?) -> Void
        ) {
            self.onTextSelectionChanged = onTextSelectionChanged
        }

        func configureEnclosingScrollViewIfNeeded(for textView: UITextView) {
            guard let scrollView = enclosingScrollView(for: textView) else { return }
            // Allow UITextView's native selection drag handles to claim straight-down drags
            // immediately instead of letting the enclosing ScrollView delay and steal them.
            if scrollView.delaysContentTouches {
                scrollView.delaysContentTouches = false
            }
        }

        private func enclosingScrollView(for textView: UITextView) -> UIScrollView? {
            var ancestor: UIView? = textView.superview
            while let view = ancestor {
                if let scrollView = view as? UIScrollView {
                    return scrollView
                }
                ancestor = view.superview
            }
            return nil
        }

        public func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Never allow long-press drag selection to run simultaneously with ScrollView pan
            // or our tap recognizer — dragging straight down while holding must extend the
            // selection across lines instead of scrolling the page.
            if gestureRecognizer === longPressRecognizer || otherGestureRecognizer === longPressRecognizer {
                return false
            }
            return true
        }

        private func wordOrVerseRange(at location: CGPoint, in textView: UITextView) -> NSRange? {
            guard let closestPos = textView.closestPosition(to: location) else { return nil }
            let charIndex = textView.offset(from: textView.beginningOfDocument, to: closestPos)

            guard let verseInfo = verseRanges.first(where: { NSLocationInRange(charIndex, $0.blockRange) })
                ?? verseRanges.min(by: { lhs, rhs in
                    distance(from: charIndex, to: lhs.blockRange) < distance(from: charIndex, to: rhs.blockRange)
                }),
                verseInfo.textRange.length > 0 else {
                return nil
            }

            var wordNSRange: NSRange?
            if NSLocationInRange(charIndex, verseInfo.textRange),
               let wordTextRange = textView.tokenizer.rangeEnclosingPosition(
                   closestPos,
                   with: .word,
                   inDirection: .layout(.left)
               ) ?? textView.tokenizer.rangeEnclosingPosition(
                   closestPos,
                   with: .word,
                   inDirection: .layout(.right)
               ) {
                let startOffset = textView.offset(from: textView.beginningOfDocument, to: wordTextRange.start)
                let endOffset = textView.offset(from: textView.beginningOfDocument, to: wordTextRange.end)
                if endOffset > startOffset {
                    wordNSRange = NSRange(location: startOffset, length: endOffset - startOffset)
                }
            }

            return AIBLongPressSelectionHelper.resolveSelectionRange(
                charIndex: charIndex,
                wordRange: wordNSRange,
                verseTextRange: verseInfo.textRange
            )
        }

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            guard let textView else { return }
            let textLength = textView.attributedText?.length ?? 0

            switch recognizer.state {
            case .began:
                let location = recognizer.location(in: textView)
                guard let targetNSRange = wordOrVerseRange(at: location, in: textView),
                      NSMaxRange(targetNSRange) <= textLength else {
                    return
                }

                // Lock outer scroll while the user holds and drags across lines/verses
                lockScroll(for: textView)
                longPressAnchorRange = targetNSRange

                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                textView.becomeFirstResponder()
                isUpdatingProgrammatically = true
                textView.selectedRange = targetNSRange
                isUpdatingProgrammatically = false

                if let selection = mapNSRangeToTextSelection(targetNSRange) {
                    onTextSelectionChanged(selection)
                }

            case .changed:
                let location = recognizer.location(in: textView)
                let currentRange = wordOrVerseRange(at: location, in: textView)
                guard let combinedRange = AIBLongPressSelectionHelper.clampedCombinedRange(
                    anchor: longPressAnchorRange,
                    current: currentRange,
                    textLength: textLength
                ) else {
                    return
                }

                if textView.selectedRange != combinedRange {
                    isUpdatingProgrammatically = true
                    textView.selectedRange = combinedRange
                    isUpdatingProgrammatically = false
                    if let selection = mapNSRangeToTextSelection(combinedRange) {
                        onTextSelectionChanged(selection)
                    }
                }

            case .ended, .cancelled, .failed:
                unlockScrollIfNeeded()

            default:
                break
            }
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended, let textView else { return }

            // Single tap only clears an active text selection so scrolling or tapping
            // never accidentally opens the bookmark/notes drawer.
            if textView.selectedRange.length > 0 {
                isUpdatingProgrammatically = true
                textView.selectedRange = NSRange(location: 0, length: 0)
                isUpdatingProgrammatically = false
                textView.resignFirstResponder()
                onTextSelectionChanged(nil)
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

            if let startPoint, let endPoint, startPoint < endPoint {
                return AIBTextRangeSelection(anchor: startPoint, focus: endPoint)
            }

            // If the user long-pressed directly on a verse number or bookmark prefix
            // (inside blockRange before textRange), select that verse's text cleanly.
            if let blockMatch = verseRanges.first(where: {
                NSLocationInRange(selStart, $0.blockRange) && $0.textRange.length > 0
            }) {
                return AIBTextRangeSelection(
                    anchor: AIBVerseCharPoint(verse: blockMatch.verse.verse, charOffset: 0),
                    focus: AIBVerseCharPoint(verse: blockMatch.verse.verse, charOffset: blockMatch.textRange.length)
                )
            }

            return nil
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
