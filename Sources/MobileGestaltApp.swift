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
    let storageKey: String
    let warning: Bool

    static let software = [
        TweakPreset(id: "dynamic-island", title: "Enable Dynamic Island Capability", detail: "A local preview switch only. It cannot add Dynamic Island hardware or change iOS capabilities.", storageKey: "tweak.dynamicIsland", warning: false),
        TweakPreset(id: "always-on", title: "Always-On Display", detail: "Requires supported display hardware and system support. This app cannot enable it on unsupported iPhones.", storageKey: "tweak.alwaysOn", warning: true),
        TweakPreset(id: "aod-vibrancy", title: "AOD Vibrancy", detail: "Demo preference stored locally in this app; no system display effect is applied.", storageKey: "tweak.aodVibrancy", warning: false),
        TweakPreset(id: "parallax", title: "Disable Wallpaper Parallax", detail: "Stores your preference in this app only. It does not change the iOS wallpaper setting.", storageKey: "tweak.wallpaperParallax", warning: false),
        TweakPreset(id: "charge-limit", title: "Charge Limit Menu", detail: "A local UI preference. Charging limits remain controlled by iOS and supported hardware.", storageKey: "tweak.chargeLimit", warning: false),
        TweakPreset(id: "boot-chime", title: "Boot & Shutdown Chime", detail: "A local demo preference; iOS does not expose a public API for changing startup sounds.", storageKey: "tweak.bootChime", warning: false),
        TweakPreset(id: "glass-low-on", title: "Enable Liquid Glass Low-Performance Mode", detail: "Demo setting stored in this app only.", storageKey: "tweak.glassLowOn", warning: false),
        TweakPreset(id: "glass-low-off", title: "Disable Liquid Glass Low-Performance Mode", detail: "Demo setting stored in this app only.", storageKey: "tweak.glassLowOff", warning: false)
    ]

    static let hardware = [
        TweakPreset(id: "camera-control", title: "iPhone 16 Camera Control Settings", detail: "Only supported devices and iOS can provide Camera Control. This switch cannot add the physical button.", storageKey: "tweak.cameraControl", warning: true),
        TweakPreset(id: "action-button", title: "Action Button Options", detail: "A local preview preference; it cannot reconfigure the physical Action button.", storageKey: "tweak.actionButton", warning: true),
        TweakPreset(id: "device-haptics", title: "Haptic Feedback Options", detail: "A local preview preference; system-wide haptics are managed by iOS.", storageKey: "tweak.haptics", warning: false)
    ]
}

struct TweakLibraryView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Switches save their state inside WorkTweaks. They are working in-app preferences, not jailbreak tweaks: iOS does not allow an ordinary app to change protected system features.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    ForEach(TweakPreset.software) { preset in
                        TweakToggleRow(preset: preset)
                    }
                } header: {
                    Label("Fonctions orientées logiciel", systemImage: "gearshape")
                }
                Section {
                    ForEach(TweakPreset.hardware) { preset in
                        TweakToggleRow(preset: preset)
                    }
                } header: {
                    Label("Fonctions orientées matériel", systemImage: "iphone")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("WorkTweaks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Terminé") { dismiss() }
                }
            }
        }
    }
}

struct TweakToggleRow: View {
    let preset: TweakPreset
    @AppStorage private var isEnabled: Bool
    @State private var showInfo = false

    init(preset: TweakPreset) {
        self.preset = preset
        _isEnabled = AppStorage(wrappedValue: false, preset.storageKey)
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(preset.title)
                .font(.body.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                showInfo = true
            } label: {
                Image(systemName: preset.warning ? "exclamationmark.triangle" : "info.circle")
                    .foregroundStyle(preset.warning ? .orange : .secondary)
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Informations sur \(preset.title)")
            Toggle(preset.title, isOn: $isEnabled)
                .labelsHidden()
                .tint(.green)
                .fixedSize()
        }
        .padding(.vertical, 10)
        .alert(preset.title, isPresented: $showInfo) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(preset.detail)
        }
    }
}
