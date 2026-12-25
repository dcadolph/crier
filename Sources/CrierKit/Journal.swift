import Foundation

// Journal keeps one value in a JSON file, written off the main thread in the order it was saved.
@MainActor
final class Journal<Value: Codable & Sendable> {
    // name says what the file holds, for the log.
    private let name: String
    // file holds the value, or nil to keep it in memory only.
    private let file: URL?
    // writing is the last write started, which the next one waits for.
    private var writing: Task<Void, Never>?

    // init names the file.
    init(name: String, file: URL?) {
        self.name = name
        self.file = file
    }

    // load reads the value, or nil when nothing is saved. A file that cannot be read is moved aside with ".unreadable"
    // added to its name, so the next save cannot overwrite it.
    func load() -> Value? {
        guard let file, FileManager.default.fileExists(atPath: file.path) else {
            return nil
        }
        do {
            return try JSONDecoder().decode(Value.self, from: Data(contentsOf: file))
        } catch {
            NSLog("crier: %@ unreadable: %@", name, error.localizedDescription)
            let aside = file.appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: file, to: aside)
            return nil
        }
    }

    // save writes the value once every earlier write has finished.
    func save(_ value: Value) {
        guard let file else {
            return
        }
        let name = name
        writing = Task.detached(priority: .utility) { [writing] in
            await writing?.value
            do {
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(value).write(to: file, options: .atomic)
            } catch {
                NSLog("crier: %@ not written: %@", name, error.localizedDescription)
            }
        }
    }

    // settle waits until everything saved is on disk.
    func settle() async {
        await writing?.value
    }
}
