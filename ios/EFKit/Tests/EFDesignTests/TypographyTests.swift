import CoreText
import SwiftUI
import Testing
import EFDesign

// Need: STORY-002 + owner decision 2026-12-09: Chivo only for the big titles (largeTitle Black,
// title1-3 Bold); every other role is the system font with Dynamic Type text styles.
// UX doc "Tokens > Typographie (alignée sur Dynamic Type)".

// MARK: - Bundled fonts are registered and usable

let typeScaleFaces = ["Chivo-Black", "Chivo-Bold"]

@Test(arguments: typeScaleFaces)
func bundledFaceIsUsableByPostScriptNameAfterRegistration(_ postScriptName: String) throws {
    EFFonts.register()
    // CTFontCreateWithName silently falls back to another font: compare what we actually got.
    let font = CTFontCreateWithName(postScriptName as CFString, 17, nil)
    #expect(CTFontCopyPostScriptName(font) as String == postScriptName)
    // It comes from the package resources, not from a font installed on the machine.
    let url = try #require(CTFontCopyAttribute(font, kCTFontURLAttribute) as? URL)
    #expect(url.path.contains(".bundle/"), "\(postScriptName) loaded from \(url.path)")
}

@Test func registeringTwiceIsHarmless() {
    EFFonts.register()
    EFFonts.register()
    let font = CTFontCreateWithName("Chivo-Black" as CFString, 17, nil)
    #expect(CTFontCopyPostScriptName(font) as String == "Chivo-Black")
}

// MARK: - Type scale

struct TypeScaleRow: Sendable, CustomTestStringConvertible {
    let style: EFTextStyle
    let postScriptName: String?
    let size: CGFloat
    let relativeTo: Font.TextStyle
    var testDescription: String { "\(style)" }
}

// UX doc table, row by row.
let uxTypeScale: [TypeScaleRow] = [
    TypeScaleRow(style: .largeTitle, postScriptName: "Chivo-Black", size: 34, relativeTo: .largeTitle),
    TypeScaleRow(style: .title1, postScriptName: "Chivo-Bold", size: 28, relativeTo: .title),
    TypeScaleRow(style: .title2, postScriptName: "Chivo-Bold", size: 22, relativeTo: .title2),
    TypeScaleRow(style: .title3, postScriptName: "Chivo-Bold", size: 20, relativeTo: .title3),
    TypeScaleRow(style: .strongLabel, postScriptName: nil, size: 17, relativeTo: .body),
    TypeScaleRow(style: .body, postScriptName: nil, size: 17, relativeTo: .body),
    TypeScaleRow(style: .bodySecondary, postScriptName: nil, size: 15, relativeTo: .subheadline),
    TypeScaleRow(style: .sectionHeader, postScriptName: nil, size: 13, relativeTo: .footnote),
    TypeScaleRow(style: .caption, postScriptName: nil, size: 12, relativeTo: .caption),
]

@Test func typeScaleHasExactlyTheUXDocStyles() {
    #expect(Set(EFTextStyle.allCases.map { "\($0)" }) == Set(uxTypeScale.map { "\($0.style)" }))
}

@Test(arguments: uxTypeScale)
func styleUsesTheUXDocFaceSizeAndDynamicTypeStyle(_ row: TypeScaleRow) {
    #expect(row.style.postScriptName == row.postScriptName)
    #expect(row.style.size == row.size)
    #expect(row.style.relativeTo == row.relativeTo)
}

@Test(arguments: uxTypeScale)
func everyCustomStyleFaceIsOneOfTheRegisteredBundledFaces(_ row: TypeScaleRow) {
    if let face = row.style.postScriptName {
        #expect(typeScaleFaces.contains(face))
    }
}

@Test func onlyTheTitleRolesUseChivo() {
    let titles: [EFTextStyle] = [.largeTitle, .title1, .title2, .title3]
    for style in EFTextStyle.allCases {
        #expect((style.postScriptName != nil) == titles.contains(style), "\(style)")
    }
}

@Test func systemRolesHaveNoCustomFace() {
    for style in [EFTextStyle.strongLabel, .body, .bodySecondary, .sectionHeader, .caption] {
        #expect(style.postScriptName == nil, "\(style)")
    }
}

@Test func sectionHeaderIsUppercasedWithSixHundredthsEmTracking() {
    #expect(EFTextStyle.sectionHeader.isUppercase)
    #expect(abs(EFTextStyle.sectionHeader.trackingEm - 0.06) < 0.0001)
}

@Test(arguments: uxTypeScale.filter { $0.style != .sectionHeader })
func otherStylesAreNotUppercasedNorTracked(_ row: TypeScaleRow) {
    #expect(!row.style.isUppercase)
    #expect(row.style.trackingEm == 0)
}
