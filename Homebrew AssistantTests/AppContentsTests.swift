//
//  AppContentsTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies which extra files ship inside the app.
//  Covers: Project documents stay out, and the license of each package the app
//  includes comes with it, in the file the About window shows.
//  Does not cover: Code signing, entitlements, how the About window looks, or
//  whether a license text matches the pinned version of its package.
//

import AppKit
import Testing

struct AppContentsTests {
    /// Xcode copies every file in the app's folder unless the project leaves it out.
    @Test func projectDocumentsStayOutOfTheApp() throws {
        let resources = try #require(Bundle.main.resourceURL)
        let files = try FileManager.default.subpathsOfDirectory(atPath: resources.path)

        #expect(files.filter { $0.hasSuffix(".md") || $0.hasSuffix(".gitignore") } == [])
    }

    /// One line from each license, so a missing or unreadable text fails.
    @Test(arguments: ["Copyright (c) 2015-2017 Mayur Pawashe.", "Copyright (c) 2017-2026 Thomas Zoechling"])
    func packageLicenseIsInTheAboutWindow(line: String) throws {
        let url = try #require(Bundle.main.url(forResource: "Credits", withExtension: "rtf"))
        let credits = try NSAttributedString(url: url, options: [:], documentAttributes: nil)

        #expect(credits.string.contains(line))
    }
}
