import SwiftUI
import UniformTypeIdentifiers

@main
struct MobileGestaltApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct GestaltEntry: Identifiable, Hashable {
    let id = UUID()
    var key: String
    var value: String
}

struct ContentView: View {
    @State private var entries: [GestaltEntry] = []
    @State private var searchText = ""
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var showAddEntry = false
    @State private var showTweakLibrary = false
    @State private var exportDocument = JSONExportDocument()
    @State private var alertMessage: String?

    private var filteredEntries: [GestaltEntry] {
        if searchText.isEmpty { return entries }
        return entries.filter { entry in
            entry.key.localizedCaseInsensitiveContains(searchText) ||
            entry.value.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("MobileGestalt")
                .toolbar { menuToolbar }
                .fileImporter(
                    isPresented: $showImporter,
                    allowedContentTypes: [.json],
                    allowsMultipleSelection: false,
                    onCompletion: importResult
                )
                .fileExporter(
                    isPresented: $showExporter,
                    document: exportDocument,
                    contentType: .json,
                    defaultFilename: "MobileGestalt-Export",
                    onCompletion: exportResult
                )
                .sheet(isPresented: $showAddEntry) {
                    AddEntryView(onAdd: addEntry)
                }
                .sheet(isPresented: $showTweakLibrary) {
                    TweakLibraryView(onAdd: addEntry)
                }
                .alert("Notice", isPresented: alertBinding) {
                    Button("OK", role: .cancel) { alertMessage = nil }
                } message: {
                    Text(alertMessage ?? "")
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if entries.isEmpty {
            emptyState
        } else {
            entriesList
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("No configuration loaded")
                .font(.title3.weight(.semibold))
            Text("Import a JSON file or add an entry to inspect and edit a local copy.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            HStack {
                Button("Import JSON", systemImage: "square.and.arrow.down") {
                    showImporter = true
                }
                .buttonStyle(.borderedProminent)
                Button("Add entry", systemImage: "plus") {
                    showAddEntry = true
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var entriesList: some View {
        List {
            Section {
                Text("Edits affect only this local copy. Export the JSON to save it; iOS system settings are not changed.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("\(filteredEntries.count) entries") {
                ForEach(filteredEntries) { entry in
                    NavigationLink {
                        EntryEditor(entry: entry, onSave: updateEntry)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.key).font(.headline)
                            Text(entry.value)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                .onDelete(perform: deleteEntries)
            }
        }
        .searchable(text: $searchText, prompt: "Search keys and values")
    }

    @ToolbarContentBuilder
    private var menuToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Import JSON", systemImage: "square.and.arrow.down") {
                    showImporter = true
                }
                Button("Add entry", systemImage: "plus") {
                    showAddEntry = true
                }
                Button("Tweak library", systemImage: "slider.horizontal.3") {
                    showTweakLibrary = true
                }
                Button("Export JSON", systemImage: "square.and.arrow.up") {
                    exportDocument = JSONExportDocument(entries: entries)
                    showExporter = true
                }
                .disabled(entries.isEmpty)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    private var alertBinding: Binding<Bool> {
        Binding(
            get: { alertMessage != nil },
            set: { isPresented in
                if !isPresented { alertMessage = nil }
            }
        )
    }

    private func importResult(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer {
                if hasAccess { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url)
            let object = try JSONSerialization.jsonObject(with: data)
            guard let dictionary = object as? [String: Any] else {
                throw ImportError.invalidFormat
            }
            entries = dictionary.keys.sorted().map { key in
                GestaltEntry(key: key, value: String(describing: dictionary[key] ?? ""))
            }
        } catch {
            alertMessage = "Could not import this file. Choose a valid JSON object."
        }
    }

    private func exportResult(_ result: Result<URL, Error>) {
        if case .failure = result {
            alertMessage = "The JSON file could not be exported."
        }
    }

    private func addEntry(key: String, value: String) {
        guard !entries.contains(where: { $0.key == key }) else {
            alertMessage = "That key already exists."
            return
        }
        entries.append(GestaltEntry(key: key, value: value))
        entries.sort { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
    }

    private func updateEntry(_ updated: GestaltEntry) {
        guard let index = entries.firstIndex(where: { $0.id == updated.id }) else { return }
        entries[index] = updated
    }

    private func deleteEntries(at offsets: IndexSet) {
        let ids = offsets.map { filteredEntries[$0].id }
        entries.removeAll { ids.contains($0.id) }
    }
}

private enum ImportError: Error {
    case invalidFormat
}

struct JSONExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var entries: [GestaltEntry]

    init(entries: [GestaltEntry] = []) {
        self.entries = entries
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let dictionary = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        entries = dictionary.keys.sorted().map { key in
            GestaltEntry(key: key, value: String(describing: dictionary[key] ?? ""))
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        var dictionary: [String: String] = [:]
        for entry in entries {
            dictionary[entry.key] = entry.value
        }
        let data = try JSONSerialization.data(
            withJSONObject: dictionary,
            options: [.prettyPrinted, .sortedKeys]
        )
        return FileWrapper(regularFileWithContents: data)
    }
}

struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entry: GestaltEntry
    let onSave: (GestaltEntry) -> Void

    init(entry: GestaltEntry, onSave: @escaping (GestaltEntry) -> Void) {
        _entry = State(initialValue: entry)
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section("Configuration entry") {
                TextField("Key", text: $entry.key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Value", text: $entry.value, axis: .vertical)
                    .lineLimit(3...8)
            }
            Button("Save changes") {
                onSave(entry)
                dismiss()
            }
            .disabled(entry.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .navigationTitle("Edit entry")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AddEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var value = ""
    let onAdd: (String, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Key", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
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
                    }
                    .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}


struct TweakPreset: Identifiable {
    let id: String
    let title: String
    let detail: String
    let key: String
    let value: String
}

struct TweakLibraryView: View {
    @Environment(\\.dismiss) private var dismiss
    let onAdd: (String, String) -> Void

    private let presets = [
        TweakPreset(
            id: "dark-preview",
            title: "Dark interface preview",
            detail: "Adds a local demo preference to your configuration list.",
            key: "demo.interface.appearance",
            value: "dark"
        ),
        TweakPreset(
            id: "compact-preview",
            title: "Compact layout preview",
            detail: "Adds a sample compact-layout preference.",
            key: "demo.interface.layout",
            value: "compact"
        ),
        TweakPreset(
            id: "advanced-labels",
            title: "Advanced labels preview",
            detail: "Adds a sample preference for displaying extra labels.",
            key: "demo.interface.advancedLabels",
            value: "true"
        )
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Choose a preset to add it directly—no JSON import needed. These are demo entries saved in this app's local configuration; they do not install tweaks or change iOS system settings.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Available presets") {
                    ForEach(presets) { preset in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(preset.title).font(.headline)
                            Text(preset.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("Add preset", systemImage: "plus.circle") {
                                onAdd(preset.key, preset.value)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Tweak library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
