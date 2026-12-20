import SwiftUI
import UniformTypeIdentifiers

/// SwiftUI's document fileImporter/fileExporter APIs are unavailable on watchOS.
/// This compatibility modifier intentionally does not present a picker. The associated
/// controls are disabled in the watch UI; file data must be brought into the app container
/// by a supported watchOS transfer mechanism before the corresponding mechanism is invoked.
extension View {
    func facetFileImporter(
        isPresented: Binding<Bool>,
        allowedContentTypes: [UTType],
        allowsMultipleSelection: Bool,
        onCompletion: @escaping (Result<[URL], Error>) -> Void
    ) -> some View {
        self
    }
}
