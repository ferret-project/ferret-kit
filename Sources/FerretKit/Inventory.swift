import Foundation

/// The calls the app makes, named for what they do.
public extension FerretClient {
    func me() async throws -> Me { try await get("me") }
    func summary() async throws -> Summary { try await get("summary") }

    /// What needs doing now (the bell), most urgent first.
    func attention() async throws -> [AttentionItem] {
        let list: DataList<AttentionItem> = try await get("attention")
        return list.data
    }

    /// Ask Ferret a question about the household's things (needs an AI model on the server: a 409 otherwise).
    func ask(_ question: String) async throws -> AskAnswer {
        try await send("POST", "ask", body: ["question": question], timeout: FerretClient.slowCall)
    }

    /// The things this person opened last, newest first (1–12).
    func recentlyViewed(limit: Int = 6) async throws -> [Item] {
        let list: DataList<Item> = try await get("recently-viewed", query: ["limit": String(limit)])
        return list.data
    }

    /// Things, newest change first; `query` searches (keywords and meaning), `locationId` includes places inside it.
    /// `missing`: things without that detail ("place", "photo", "value"…).
    func items(query: String? = nil, locationId: String? = nil, barcode: String? = nil, containerItemId: String? = nil, missing: String? = nil, topLevel: Bool = false, sort: String? = nil, limit: Int = 50, offset: Int = 0) async throws -> Page<Item> {
        try await get("items", query: [
            "q": query?.isEmpty == false ? query : nil,
            "locationId": locationId,
            "barcode": barcode,
            "containerItemId": containerItemId,
            "missing": missing,
            "topLevel": topLevel ? "true" : nil,
            "sort": sort,
            "limit": String(limit),
            "offset": offset > 0 ? String(offset) : nil,
        ])
    }

    func item(_ id: String) async throws -> Item { try await get("items/\(id)") }
    func createItem(_ changes: ItemChanges) async throws -> Item { try await send("POST", "items", body: changes) }
    func updateItem(_ id: String, _ changes: ItemChanges) async throws -> Item { try await send("PATCH", "items/\(id)", body: changes) }
    /// To the trash (kept 30 days).
    func deleteItem(_ id: String) async throws { try await delete("items/\(id)") }

    func attachments(of itemId: String) async throws -> [Attachment] {
        let list: DataList<Attachment> = try await get("items/\(itemId)/attachments")
        return list.data
    }

    /// Adds a photo (read by the vision model when the server has one) or a document to a thing.
    func addFile(to itemId: String, data: Data, filename: String, contentType: String, kind: String = "photo") async throws -> Attachment {
        try await upload("items/\(itemId)/attachments", file: data, filename: filename, contentType: contentType, fields: ["kind": kind])
    }

    /// Adds a file on disk to a thing, streamed (never read into memory whole).
    func addFile(to itemId: String, fileAt url: URL, filename: String, contentType: String, kind: String = "photo") async throws -> Attachment {
        try await upload("items/\(itemId)/attachments", fileAt: url, filename: filename, contentType: contentType, fields: ["kind": kind])
    }

    func makeMainPhoto(_ attachmentId: String) async throws {
        let _: Empty = try await post("attachments/\(attachmentId)/main")
    }

    func deleteFile(_ attachmentId: String) async throws { try await delete("attachments/\(attachmentId)") }

    func thumbnail(_ attachmentId: String) async throws -> Data { try await data("attachments/\(attachmentId)/thumbnail") }
    func fileContent(_ attachmentId: String) async throws -> Data { try await data("attachments/\(attachmentId)/content") }

    func places() async throws -> PlaceTree { try await get("locations/tree") }

    /// A scanned Ferret label's code (from `…/l/CODE`).
    func label(_ code: String) async throws -> LabelTarget { try await get("labels/\(code)") }

    /// "Still here": seen today (for "not seen in a year" and room reviews).
    func markSeen(_ itemId: String) async throws {
        let _: Empty = try await post("items/\(itemId)/seen")
    }

    // MARK: Dealing with the bell

    func maintenanceTask(_ id: String) async throws -> MaintenanceTask { try await get("maintenance/\(id)") }

    /// Done: logged, and the next due date moves on from the day it was done.
    func markDone(_ taskId: String, _ done: MaintenanceDone = MaintenanceDone()) async throws {
        let _: Empty = try await send("POST", "maintenance/\(taskId)/done", body: done)
    }

    /// A loan is over: lent and back, or borrowed and given back.
    func markReturned(_ loanId: String) async throws {
        let _: Empty = try await post("loans/\(loanId)/returned")
    }

    // MARK: The inbox

    /// What's waiting in the inbox (photos, receipts and shared files read before anything is added), newest first.
    /// Ferret 2026.11.31 and newer: older servers answer 404 (`FerretError.isNotFound`).
    func inbox() async throws -> [InboxEntry] {
        let list: DataList<InboxEntry> = try await get("inbox")
        return list.data
    }

    /// How many inbox entries are waiting.
    func inboxCount() async throws -> Int {
        let reply: InboxCount = try await get("inbox/count")
        return reply.count
    }

    func inboxEntry(_ id: String) async throws -> InboxEntry { try await get("inbox/\(id)") }

    /// Starts an inbox entry: one thing's photos (`.photos`), one receipt (`.receipt`) or files from another app
    /// (`.shared`). Send its files with `addFile(toInbox:…)`; it's read in the background and dealt with in Ferret's
    /// Inbox (`inboxRoute`). Needs a server that reads photos (`Me.Features.photoAi`), else there's nothing to read.
    func startInbox(_ start: InboxStart) async throws -> InboxEntry { try await send("POST", "inbox", body: start) }

    /// Adds a file on disk to an inbox entry, streamed; `kind` "photo" or "document".
    func addFile(toInbox entryId: String, fileAt url: URL, filename: String, contentType: String, kind: String = "photo") async throws -> Attachment {
        try await upload("inbox/\(entryId)/files", fileAt: url, filename: filename, contentType: contentType, fields: ["kind": kind])
    }

    /// Discards an inbox entry and its files (an entry none of whose files went up, say).
    func discardInbox(_ entryId: String) async throws { try await delete("inbox/\(entryId)") }

    // MARK: Shopping

    func shopping() async throws -> ShoppingList { try await get("shopping") }

    /// Changes a thing's count (never below 0): `delta` 2 after buying two.
    func adjustStock(_ itemId: String, by delta: Int) async throws -> StockChange {
        try await send("POST", "items/\(itemId)/stock", body: ["delta": delta])
    }

    func undoStock(_ movementId: String) async throws -> StockChange {
        try await post("stock/movements/\(movementId)/undo")
    }
}

/// Ferret label links: `https://<server>/l/ABC123` (QR codes and NFC stickers). Nil for anything else.
public func labelCode(in text: String) -> String? {
    guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme?.hasPrefix("http") == true else { return nil }
    let parts = url.path.split(separator: "/")
    guard parts.count == 2, parts[0] == "l" else { return nil }
    let code = String(parts[1])
    guard (4 ... 12).contains(code.count), code.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
    return code.uppercased()
}
