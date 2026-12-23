//
//  AppContentsTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies which extra files ship inside the app.
//  Covers: Project documents stay out, and the license of each package the app
//  includes comes with it.
//  Does not cover: Code signing, entitlements, or whether a license text matches
//  the pinned version of its package.
//

import Foundation
import Testing

struct AppContentsTests {
    /// Xcode copies every file in the app's folder unless the project leaves it out.
    @Test func projectDocumentsStayOutOfTheApp() throws {
        let resources = try #require(Bundle.main.resourceURL)
        let files = try FileManager.default.subpathsOfDirectory(atPath: resources.path)

        #expect(files.filter { $0.hasSuffix(".md") || $0.hasSuffix(".gitignore") } == [])
    }

    @Test(arguments: ["Sparkle", "ZIPFoundation"])
    func packageLicenseComesWithTheApp(package: String) throws {
        let url = try #require(Bundle.main.url(forResource: "\(package)-LICENSE", withExtension: "txt"))

        #expect(try String(contentsOf: url, encoding: .utf8).contains("Permission is hereby granted"))
    }
}
