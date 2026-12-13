import Foundation

extension JobFolder {
    /// The list after the folder was read. Reading takes a while, longer when files come from iCloud, and in the meantime the
    /// work goes on: whatever was typed, saved, renamed or deleted here since the reading began counts, not what the folder
    /// looked like then.
    /// - before: the list as it was when the reading began. gone: files that were deleted here since.
    /// - Returns: the list, and the jobs in it that are as they were here, not as they were read.
    public static func merge(_ found: Loaded, into jobs: [Entry], before: [Entry], unsaved: Set<UUID>, open: UUID?, gone: Set<URL> = []) -> (jobs: [Entry], mine: Set<UUID>) {
        struct Row {
            var read: Entry
            var here: Entry?
        }
        func name(_ e: Entry) -> String { e.url?.lastPathComponent ?? "" }
        let deleted = Set(gone.map(\.lastPathComponent)), start = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func changedSince(_ e: Entry) -> Bool { start[e.id].map { $0.url != e.url || $0.seen != e.seen } ?? true }

        // the same file is the same job. Only when a file is gone is its job looked for under another name
        var rows = found.jobs.filter { !deleted.contains(name($0)) }.map { Row(read: $0) }, left: [Entry] = [], alone: [Entry] = []
        for e in jobs {
            if e.url != nil, let i = rows.firstIndex(where: { $0.here == nil && name($0.read) == name(e) }) { rows[i].here = e } else { left.append(e) }
        }
        for e in left {
            if let i = rows.firstIndex(where: { $0.here == nil && $0.read.id == e.id }) { rows[i].here = e } else { alone.append(e) }
        }

        var mine = Set<UUID>()
        // a file that only can't be read right now is not a deleted job, and one that is open stays on the screen
        var list = alone.filter { changedSince($0) || unsaved.contains($0.id) || $0.url == nil || $0.id == open || found.unreadable.contains(name($0)) }
        mine.formUnion(list.map(\.id))
        let known = Set(list.map(\.id)).union(rows.compactMap { $0.here?.id })
        for r in rows {
            guard var e = r.here else {
                // a copy of a job that is already in the list is a job of its own
                var e = r.read
                if known.contains(e.id) { e.job.id = UUID() }
                list.append(e)
                continue
            }
            if !changedSince(e) {
                if !unsaved.contains(e.id), e.seen != r.read.seen {
                    let id = e.id
                    e = r.read
                    e.job.id = id
                    list.append(e)
                    continue
                }
                // nothing new in the file, or something here that still has to be saved: saving finds out whether they differ
                e.url = r.read.url
                if !unsaved.contains(e.id) { e.changed = r.read.changed }
            }
            mine.insert(e.id)
            list.append(e)
        }
        return (list, mine)
    }
}
