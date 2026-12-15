import SwiftUI
import UniformTypeIdentifiers

@main
struct MobileGestaltApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct GestaltEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var key: String
    var value: String
}

struct GestaltDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var entries: [GestaltEntry]

    init(entries: [GestaltEntry] = []) { self.entries = entries }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        entries = object.keys.sorted().map {
            GestaltEntry(key: $0, value: String(describing: object[$0]!))
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        var object: [String: String] = [:]
        for entry in entries { object[entry.key] = entry.value }
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        return FileWrapper(regularFileWithContents: data)
    }
}

struct ContentView: View {
    @State private var entries: [GestaltEntry] = []
    @State private var searchText = ""
    @State private var showingImporter = false
    @State private var showingExporter = false
    @State private var showingAddEntry = false
    @State private var document = GestaltDocument()
    @State private var errorMessage: String?

    private var filteredEntries: [GestaltEntry] {
        guard !searchText.isEmpty else { return entries }
        return entries.filter {
            $0.key.localizedCaseInsensitiveContains(searchText) ||
            $0.value.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView {
                        Label("No configuration loaded", systemImage: "slider.horizontal.3")
                    } description: {
                        Text("Import a JSON object to inspect and edit a local copy.")
                    } actions: {
                        Button("Import JSON", systemImage: "square.and.arrow.down") {
                            showingImporter = true
                        }.buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        Section {
                            Text("Edits affect only this in-app copy. Export the JSON to save it; iOS system settings are not changed.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Section("\(filteredEntries.count) entries") {
                            ForEach(filteredEntries) { entry in
                                NavigationLink {
                                    EntryEditor(entry: entry) { updated in update(updated) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.key).font(.headline)
                                        Text(entry.value).font(.subheadline)
                                            .foregroundStyle(.secondary).lineLimit(2)
                                    }
                                }
                            }.onDelete(perform: deleteEntries)
                        }
                    }.searchable(text: $searchText, prompt: "Search keys and values")
                }
            }
            .navigationTitle("MobileGestalt")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Import JSON", systemImage: "square.and.arrow.down") {
                            showingImporter = true
                        }
                        Button("Add entry", systemImage: "plus") {
                            showingAddEntry = true
                        }.disabled(entries.isEmpty)
                        Button("Export JSON", systemImage: "square.and.arrow.up") {
                            document = GestaltDocument(entries: entries)
                            showingExporter = true
                        }.disabled(entries.isEmpty)
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
                do {
                    guard let url = try result.get().first else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        throw ImportError.invalidFormat
                    }
                    entries = object.keys.sorted().map {
                        GestaltEntry(key: $0, value: String(describing: object[$0]!))
                    }
                } catch {
                    errorMessage = "Could not import this file. Choose a valid JSON object."
                }
            }
            .fileExporter(isPresented: $showingExporter, document: document,
                          contentType: .json, defaultFilename: "MobileGestalt-Export") { result in
                if case .failure = result { errorMessage = "The JSON file could not be exported." }
            }
            .sheet(isPresented: $showingAddEntry) {
                AddEntryView { key, value in
                    guard !entries.contains(where: { $0.key == key }) else {
                        errorMessage = "That key already exists."
                        return
                    }
                    entries.append(GestaltEntry(key: key, value: value))
                    entries.sort { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
                }
            }
            .alert("Notice", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func update(_ updated: GestaltEntry) {
        guard let index = entries.firstIndex(where: { $0.id == updated.id }) else { return }
        entries[index] = updated
    }

    private func deleteEntries(at offsets: IndexSet) {
        let ids = offsets.map { filteredEntries[$0].id }
        entries.removeAll { ids.contains($0.id) }
    }
}

private enum ImportError: Error { case invalidFormat }

struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var entry: GestaltEntry
    var onSave: (GestaltEntry) -> Void

    var body: some View {
        Form {
            Section("Configuration entry") {
                TextField("Key", text: $entry.key)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Value", text: $entry.value, axis: .vertical).lineLimit(3...8)
            }
            Button("Save changes") {
                onSave(entry)
                dismiss()
            }.disabled(entry.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .navigationTitle("Edit entry")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AddEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var value = ""
    var onAdd: (String, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Key", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Value", text: $value)
            }
            .navigationTitle("New entry")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onAdd(key.trimmingCharacters(in: .whitespacesAndNewlines), value)
                        dismiss()
                    }.disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
