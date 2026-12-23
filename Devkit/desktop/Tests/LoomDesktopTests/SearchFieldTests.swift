@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class SearchFieldTests: XCTestCase {
    private let size = CGSize(width: 300, height: 30), text = CGPoint(x: 100, y: 15), button = CGPoint(x: 282, y: 15)
    private var events: [String] = []

    private func open(_ source: String, rightToLeft: Bool = false) throws -> Screen {
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:], rightToLeft: rightToLeft)
        screen.emitted = { name, args in
            self.events.append(([name] + args.map(\.text)).joined(separator: " "))
            return true
        }
        screen.frame(size, scale: 1, time: 0)
        return screen
    }

    private func click(_ screen: Screen, _ down: CGPoint, releasedAt up: CGPoint? = nil) {
        screen.down(down, button: 0, clicks: 1, modifiers: 0)
        screen.up(up ?? down, button: 0, clicks: 1, modifiers: 0)
        screen.frame(size, scale: 1, time: 0)
    }

    private func type(_ screen: Screen, _ text: String) {
        for character in text {
            screen.type(String(character))
            screen.frame(size, scale: 1, time: 0)
        }
    }

    private func value(_ screen: Screen) -> String? {
        events = []
        screen.send("read")
        return events.last
    }

    private static let unbound = """
    VStack { SearchField("Search").onChange { emit("change", newValue) } }
    """

    private static func bound(_ query: String, _ options: String = "", chrome: Bool = true) -> String {
        """
        state query = "\(query)"
        on read() { emit("query", query) }
        VStack { SearchField("Search", text: $query, chrome: \(chrome))\(options) }
        """
    }

    func testSpacesAroundTheQueryStayOutOfTheValue() throws {
        let screen = try open(Self.unbound)
        click(screen, text)
        type(screen, " new york ")
        XCTAssertEqual(events, ["n", "ne", "new", "new y", "new yo", "new yor", "new york"].map { "change " + $0 })
        XCTAssertEqual(screen.accessNodes().first?.value, "new york ")
    }

    func testABoundQueryKeepsTheSpaceBeingTyped() throws {
        let screen = try open(Self.bound(""))
        click(screen, text)
        type(screen, "new ")
        XCTAssertEqual(value(screen), "query new")
        type(screen, "york")
        XCTAssertEqual(value(screen), "query new york")
    }

    func testEscapeClearsTheQueryAndEndsTheSearch() throws {
        let screen = try open(Self.unbound)
        click(screen, text)
        type(screen, "a")
        screen.key("escape", modifiers: 0)
        XCTAssertEqual(events, ["change a", "change "])
        XCTAssertFalse(screen.editing)
        click(screen, text)
        screen.key("escape", modifiers: 0)
        XCTAssertEqual(events, ["change a", "change "])
        XCTAssertFalse(screen.editing)
    }

    func testEscapeKeepsTheTextOfOtherFields() throws {
        let screen = try open("VStack { TextField(\"Name\").onChange { emit(\"change\", newValue) } }")
        click(screen, text)
        type(screen, "a ")
        screen.key("escape", modifiers: 0)
        XCTAssertEqual(events, ["change a", "change a "])
        XCTAssertFalse(screen.editing)
    }

    func testTheClearButtonEmptiesTheQueryThenEndsTheSearch() throws {
        let screen = try open(Self.unbound)
        click(screen, button)
        XCTAssertTrue(screen.editing)
        type(screen, "a")
        click(screen, button, releasedAt: text)
        click(screen, text, releasedAt: button)
        XCTAssertEqual(events, ["change a"])
        click(screen, button)
        XCTAssertEqual(events, ["change a", "change "])
        XCTAssertTrue(screen.editing)
        click(screen, button)
        XCTAssertEqual(events, ["change a", "change "])
        XCTAssertFalse(screen.editing)
    }

    func testTheClearButtonLeavesAnIdleFieldIdle() throws {
        let screen = try open(Self.bound("cat"))
        click(screen, button)
        XCTAssertEqual(value(screen), "query ")
        XCTAssertFalse(screen.editing)
    }

    func testADisabledFieldKeepsItsQuery() throws {
        let screen = try open(Self.bound("cat", ".disabled(true)"))
        click(screen, button)
        XCTAssertEqual(value(screen), "query cat")
    }

    func testTheTrailingPaddingClearsAFieldWithoutChrome() throws {
        let screen = try open(Self.bound("cat", ".padding(trailing: 50)", chrome: false))
        click(screen, CGPoint(x: 260, y: 15))
        XCTAssertEqual(value(screen), "query ")
    }

    private func layout(_ source: String, rightToLeft: Bool = false, focused: Bool = false) throws -> FieldLayout {
        let type = Typesetter(palette: try Palette(file: nil, name: "Day"), images: try Images(icons: nil, media: nil)), texts = FieldTexts()
        let session = LoomLayoutSession(document: try LoomCompiler.compile(source), measurer: type)
        session.engine.rightToLeft = rightToLeft
        let element = try XCTUnwrap(session.layout(in: size).children.first)
        return FieldLayout(element, type, field: focused ? Field(element, texts: texts, session: 1, since: 0) : nil, texts: texts)
    }

    func testTheClearButtonMirrorsBesideTheText() throws {
        let left = try layout(Self.bound("cat")), right = try layout(Self.bound("cat"), rightToLeft: true)
        XCTAssertEqual(left.search?.clear(scale: 1), CGRect(x: 274, y: 7, width: 16, height: 16))
        XCTAssertEqual(left.area, CGRect(x: 38, y: 0, width: 223, height: 30))
        XCTAssertEqual(right.search?.clear(scale: 1), CGRect(x: 10, y: 7, width: 16, height: 16))
        XCTAssertEqual(right.area, CGRect(x: 39, y: 0, width: 223, height: 30))
        XCTAssertNil(try layout(Self.bound("")).search?.clear(scale: 1))
    }

    func testTheClearButtonAnswersAroundItsPicture() throws {
        let left = try XCTUnwrap(layout(Self.bound("cat")).search), right = try XCTUnwrap(layout(Self.bound("cat"), rightToLeft: true).search)
        XCTAssertTrue(left.cancels(at: CGPoint(x: 271, y: 4), scale: 1))
        XCTAssertFalse(left.cancels(at: CGPoint(x: 269, y: 15), scale: 1))
        XCTAssertFalse(left.cancels(at: CGPoint(x: 297, y: 15), scale: 1))
        XCTAssertTrue(right.cancels(at: CGPoint(x: 28, y: 4), scale: 1))
        XCTAssertFalse(right.cancels(at: CGPoint(x: 271, y: 4), scale: 1))
        XCTAssertFalse(try XCTUnwrap(layout(Self.bound("")).search).cancels(at: button, scale: 1))
    }

    func testAnIdlePromptIsCentredUntilTheFieldIsUsed() throws {
        let idle = try layout(Self.bound("")), prompt = try XCTUnwrap(idle.search?.prompt), icon = try XCTUnwrap(idle.search?.icon)
        XCTAssertEqual((icon.minX + prompt.maxX) / 2, 149, accuracy: 1)
        XCTAssertEqual(prompt.minX, icon.minX + 27)
        XCTAssertGreaterThan(icon.minX, 80)
        for used in [try layout(Self.bound(""), focused: true), try layout(Self.bound("cat"))] {
            XCTAssertEqual(used.search?.icon, CGRect(x: 10, y: 5, width: 20, height: 20))
        }
        XCTAssertEqual(try layout(Self.bound(""), focused: true).search?.prompt?.minX, 37)
        XCTAssertNil(try layout(Self.bound("cat")).search?.prompt)
    }

    func testAnIdlePromptMirrors() throws {
        let left = try XCTUnwrap(layout(Self.bound("")).search), right = try XCTUnwrap(layout(Self.bound(""), rightToLeft: true).search)
        XCTAssertEqual(right.icon?.maxX, left.icon.map { 300 - $0.minX })
        XCTAssertEqual(right.prompt?.maxX, left.prompt.map { 300 - $0.minX })
    }

    func testAFocusedLoadingFieldShowsASpinnerInPlaceOfTheClearButton() throws {
        let source = Self.bound("cat", ".loading(true)")
        let focused = try XCTUnwrap(layout(source, focused: true).search), idle = try XCTUnwrap(layout(source).search)
        XCTAssertEqual(focused.spinner, CGRect(x: 274, y: 6, width: 18, height: 18))
        XCTAssertNil(focused.clear(scale: 1))
        XCTAssertNil(idle.spinner)
        XCTAssertNotNil(idle.clear(scale: 1))
        XCTAssertEqual(try layout(source, rightToLeft: true, focused: true).search?.spinner, CGRect(x: 8, y: 6, width: 18, height: 18))
    }

    func testClickingTheSpinnerCancelsTheSearch() throws {
        let screen = try open(Self.bound("cat", ".loading(true)"))
        click(screen, text)
        XCTAssertTrue(screen.editing)
        click(screen, button)
        XCTAssertEqual(value(screen), "query ")
        XCTAssertTrue(screen.editing)
        click(screen, button)
        XCTAssertFalse(screen.editing)
    }

    func testAFieldWithoutChromeKeepsOnlyItsText() throws {
        let source = Self.bound("cat", ".loading(true).padding(leading: 20, trailing: 50)", chrome: false)
        let typed = try layout(source, focused: true), search = try XCTUnwrap(typed.search)
        XCTAssertEqual(typed.area, CGRect(x: 23, y: 0, width: 222, height: 30))
        XCTAssertNil(search.icon)
        XCTAssertNil(search.clear(scale: 1))
        XCTAssertNil(search.spinner)
        XCTAssertTrue(search.cancels(at: CGPoint(x: 251, y: 1), scale: 1))
        XCTAssertFalse(search.cancels(at: CGPoint(x: 249, y: 15), scale: 1))
        XCTAssertNil(try layout(Self.bound("", chrome: false)).search?.prompt)
    }

    func testALeadingBlankOrANewlineIsRefused() throws {
        let screen = try open(Self.unbound)
        click(screen, text)
        type(screen, " ")
        screen.type("\n")
        type(screen, "a")
        screen.type("\n")
        XCTAssertEqual(events, ["change a"])
        XCTAssertEqual(screen.accessNodes().first?.value, "a")
    }

    func testCaretSelectionAndHitTestingFollowTheSlidingSearchText() throws {
        prepareDesktopText()
        let source = Self.bound("")
        let idle = try XCTUnwrap(layout(source).search?.icon)
        let focused = try XCTUnwrap(layout(source, focused: true).search?.icon)
        let screen = try open(source)
        click(screen, text)
        type(screen, "abc")
        let session = try XCTUnwrap(screen.painter.field?.session)
        func caret() throws -> CGRect { try XCTUnwrap(screen.caret(session, 1..<1)) }
        let initial = try caret()
        let selection = try XCTUnwrap(screen.caret(session, 1..<3))
        XCTAssertEqual(screen.index(session, CGPoint(x: initial.midX, y: initial.midY)), 1)
        let end = try XCTUnwrap(screen.caret(session, 3..<3))
        let destination = CGPoint(x: end.midX, y: end.midY)
        screen.down(CGPoint(x: initial.midX, y: initial.midY), button: 0, clicks: 1, modifiers: 0)
        screen.move(destination, held: true)
        screen.up(destination, button: 0, clicks: 1, modifiers: 0)
        XCTAssertEqual(screen.painter.field?.edit.selection, 1..<3)
        screen.frame(size, scale: 1, time: 0.1)
        let middle = try caret()
        XCTAssertEqual(screen.index(session, CGPoint(x: middle.midX, y: middle.midY)), 1)
        screen.frame(size, scale: 1, time: 0.3)
        let final = try caret()
        XCTAssertEqual(screen.index(session, CGPoint(x: final.midX, y: final.midY)), 1)
        let settled = try XCTUnwrap(screen.caret(session, 1..<3))
        XCTAssertGreaterThan(initial.minX, middle.minX)
        XCTAssertGreaterThan(middle.minX, final.minX)
        XCTAssertEqual(initial.minX - final.minX, idle.minX - focused.minX, accuracy: 0.001)
        XCTAssertEqual(selection.minX - settled.minX, idle.minX - focused.minX, accuracy: 0.001)
    }

    func testPastingDuringTheSlideKeepsBothEndsInsideTheField() throws {
        prepareDesktopText()
        let query = String(repeating: "0", count: 80)
        for mirrored in [false, true] {
            let source = Self.bound("")
            let screen = try open(source, rightToLeft: mirrored)
            click(screen, text)
            screen.type(query)
            screen.frame(size, scale: 1, time: 0)
            let session = try XCTUnwrap(screen.painter.field?.session)
            let area = try layout(Self.bound(query), rightToLeft: mirrored, focused: true).area
            for offset in [query.utf16.count, 0] {
                if offset == 0 {
                    screen.key("home", modifiers: 0)
                    screen.frame(size, scale: 1, time: 0.05)
                }
                let caret = try XCTUnwrap(screen.caret(session, offset..<offset))
                XCTAssertGreaterThanOrEqual(caret.minX, area.minX)
                XCTAssertLessThanOrEqual(caret.maxX, area.maxX)
                XCTAssertEqual(screen.index(session, CGPoint(x: caret.midX, y: caret.midY)), offset)
            }
        }
    }

    func testAPasteOrMarkedTextFitsBeforeTheNextFrame() throws {
        prepareDesktopText()
        for mirrored in [false, true] {
            for composing in [false, true] {
                let source = Self.bound("")
                let screen = try open(source, rightToLeft: mirrored)
                click(screen, text)
                let field = try XCTUnwrap(screen.painter.field)
                let query = String(repeating: mirrored ? "שלום" : "abcd", count: 25)
                if composing {
                    screen.edit(1, session: field.session, range: nil, text: query, selected: nil)
                    XCTAssertEqual(field.edit.marked, 0..<query.utf16.count)
                } else {
                    screen.paste(query)
                }
                let end = query.utf16.count
                let area = try layout(source, rightToLeft: mirrored, focused: true).area
                let immediate = try XCTUnwrap(screen.caret(field.session, end..<end))
                XCTAssertGreaterThanOrEqual(immediate.minX, area.minX)
                XCTAssertLessThanOrEqual(immediate.maxX, area.maxX)
                screen.frame(size, scale: 1, time: 0.05)
                XCTAssertEqual(screen.caret(field.session, end..<end), immediate)
            }
        }
    }

    func testDraggingOutsideAfterAPasteScrollsUntilRelease() throws {
        prepareDesktopText()
        let screen = try open(Self.bound(""))
        screen.clock.uptime = { 0 }
        click(screen, text)
        screen.paste(String(repeating: "abcdef", count: 20))
        screen.key("home", modifiers: 16)
        screen.frame(size, scale: 1, time: 0.01)
        let field = try XCTUnwrap(screen.painter.field)
        let start = try XCTUnwrap(screen.caret(field.session, 1..<1))
        let outside = CGPoint(x: size.width + 12, y: start.midY)
        screen.down(CGPoint(x: start.midX, y: start.midY), button: 0, clicks: 1, modifiers: 0)
        screen.move(outside, held: true)
        let first = field.edit.selection
        XCTAssertEqual(first.lowerBound, 1)
        screen.frame(size, scale: 1, time: 0.07)
        XCTAssertGreaterThan(field.edit.selection.count, first.count)
        screen.up(outside, button: 0, clicks: 1, modifiers: 0)
        let released = field.edit.selection
        screen.frame(size, scale: 1, time: 0.14)
        XCTAssertEqual(field.edit.selection, released)
    }

    func testShrinkingTheInputAreaToZeroKeepsTheComposition() throws {
        prepareDesktopText()
        for mirrored in [false, true] {
            let screen = try open(Self.bound(""), rightToLeft: mirrored)
            click(screen, text)
            let field = try XCTUnwrap(screen.painter.field)
            screen.edit(1, session: field.session, range: nil, text: "東京", selected: 1..<1)
            for width: CGFloat in [68, 48, 24, 0] {
                screen.frame(CGSize(width: width, height: size.height), scale: 1, time: 0.05)
                let e = try XCTUnwrap(field.element)
                let area = FieldLayout(e, screen.type, field: field, texts: screen.painter.texts).area
                XCTAssertEqual(area.width, 0, "width \(width)")
                let collapsed = try XCTUnwrap(screen.caret(field.session, 1..<1))
                XCTAssertEqual(collapsed.width, 0)
                XCTAssertTrue((0...width).contains(collapsed.minX))
            }
            screen.frame(size, scale: 1, time: 0.1)
            XCTAssertEqual(field.edit.marked, 0..<2)
            XCTAssertEqual(field.edit.text, "東京")
            XCTAssertEqual(screen.caret(field.session, 1..<1)?.width, 1)
        }
    }

    func testMirroredSlideTracksTheTrailingEdgeOnResize() throws {
        prepareDesktopText()
        let screen = try open(Self.bound(""), rightToLeft: true)
        click(screen, text)
        let session = try XCTUnwrap(screen.painter.field?.session)
        let initial = try XCTUnwrap(screen.caret(session, 0..<0))
        screen.frame(CGSize(width: size.width - 1, height: size.height), scale: 1, time: 0)
        let resized = try XCTUnwrap(screen.caret(session, 0..<0))
        XCTAssertEqual(resized.minX, initial.minX - 1, accuracy: 0.001)
    }

    func testReplacingAMarkedRunDoesNotReviveAStoppedSlide() throws {
        prepareDesktopText()
        for draw in [false, true] {
            let screen = try open(Self.bound(""))
            click(screen, text)
            let session = try XCTUnwrap(screen.painter.field?.session)
            screen.edit(1, session: session, range: nil, text: String(repeating: "abc", count: 40), selected: 0..<0)
            let pinned = try XCTUnwrap(screen.caret(session, 0..<0))
            if draw { screen.frame(size, scale: 1, time: 0.01) }
            screen.edit(1, session: session, range: nil, text: "a", selected: 0..<0)
            let short = try XCTUnwrap(screen.caret(session, 0..<0))
            XCTAssertEqual(short.minX, pinned.minX, accuracy: 0.001)
        }
    }

    func testAnOversizedPromptNeverPullsTheCaretOutside() throws {
        prepareDesktopText()
        let source = "VStack { SearchField(\"\(String(repeating: "W", count: 60))\") }"
        for mirrored in [false, true] {
            let screen = try open(source, rightToLeft: mirrored)
            click(screen, text)
            let session = try XCTUnwrap(screen.painter.field?.session)
            let area = try layout(source, rightToLeft: mirrored, focused: true).area
            let caret = try XCTUnwrap(screen.caret(session, 0..<0))
            XCTAssertGreaterThanOrEqual(caret.minX, area.minX)
            XCTAssertLessThanOrEqual(caret.maxX, area.maxX)
        }
    }

    func testTypingDoesNotShortenASlideThatStillFits() {
        let slide = SearchSlide()
        _ = slide.offset(to: 130, focused: false, still: false, at: 0)
        _ = slide.offset(to: 10, focused: true, still: false, at: 0)
        let before = slide.offset(to: 10, focused: true, still: false, at: 0.1)
        XCTAssertTrue((0..<80).contains(before))
        XCTAssertEqual(slide.offset(to: 10, focused: true, still: false, at: 0.1) { min($0, 80) }, before)
        XCTAssertEqual(slide.offset(to: 10, focused: true, still: false, at: 0.1) { min($0, 10) }, 10)
        XCTAssertLessThan(slide.offset(to: 10, focused: true, still: false, at: 0.11), 10)
        XCTAssertEqual(slide.offset(to: 10, focused: true, still: true, at: 0.12), 0)
    }

    func testThePromptSlidesOnlyWhenTheFocusChanges() {
        let slide = SearchSlide()
        XCTAssertEqual(slide.offset(to: 110, focused: false, still: false, at: 0), 0)
        XCTAssertEqual(slide.offset(to: 90, focused: false, still: false, at: 1), 0)
        XCTAssertEqual(slide.offset(to: 10, focused: true, still: false, at: 2), 80)
        let middle = slide.offset(to: 10, focused: true, still: false, at: 2.1)
        XCTAssertTrue((1..<40).contains(middle))
        XCTAssertEqual(slide.offset(to: 90, focused: false, still: false, at: 2.1), middle - 80, accuracy: 0.0001)
        XCTAssertEqual(slide.offset(to: 90, focused: false, still: false, at: 2.3), 0)
        XCTAssertEqual(slide.offset(to: 10, focused: true, still: true, at: 3), 0)
    }
}
