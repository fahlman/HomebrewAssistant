import Testing
@testable import Homebrew_Assistant

@MainActor
extension HomebrewDashboardControllerTests {
    @Test func dismissingImporterKeepsSetupAndPublishesNothing() async throws {
        let controller = wilbrandController()
        let option = try requireWilbrandOption(in: controller)
        select(option, in: controller)
        await controller.perform(.setUp(optionName: option.name))
        await controller.perform(.chooseGeneratedArchive)
        #expect(controller.actionState == .needsGeneratedArchiveFile)
        #expect(controller.preparedPayloadURL(for: option) == nil)
        #expect(controller.extractedPayloadDirectoryURL(for: option) == nil)
        #expect(controller.bottomBarConfiguration.defaultAction == nil)
    }
}
