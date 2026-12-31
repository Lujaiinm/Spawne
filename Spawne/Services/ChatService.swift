//
//  ChatService.swift
//  Spawne
//

import CryptoKit
import Foundation
import FirebaseFirestore

@MainActor
final class ChatService {

    static let shared = ChatService()

    private let database = Firestore.firestore()

    static let inviteText = "🎮 Want to squad up? Let's play!"
    private let sendInterval: Duration = .seconds(1)
    private let inviteInterval: TimeInterval = 30
    private var lastSent: [String: ContinuousClock.Instant] = [:]
    private var inFlight: Set<String> = []

    func inviteCooldown(chatID: String, userID: String, now: Date = .now) -> Int {
        let key = inviteKey(chatID: chatID, userID: userID)
        let sent = UserDefaults.standard.double(forKey: key)
        return max(0, min(Int(inviteInterval), Int(ceil(sent + inviteInterval - now.timeIntervalSince1970))))
    }

    private func inviteKey(chatID: String, userID: String) -> String {
        "spawne.invite.\(userID).\(chatID)"
    }

    private init() {}

    private var chats: CollectionReference {
        database.collection("chats")
    }

    // MARK: Real-time listeners

    func conversations(for userId: String) -> AsyncStream<Result<[ChatThread], Error>> {
        updates { listenToChats(userId: userId, onChange: $0, onError: $1) }
    }

    func messages(in chatId: String) -> AsyncStream<Result<[ChatMessage], Error>> {
        updates { listenToMessages(chatId: chatId, onChange: $0, onError: $1) }
    }

    private func updates<Value>(
        _ subscribe: (@escaping (Value) -> Void, @escaping (Error) -> Void) -> ListenerRegistration
    ) -> AsyncStream<Result<Value, Error>> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { stream in
            let registration = subscribe({ stream.yield(.success($0)) }, { error in
                stream.yield(.failure(error))
                stream.finish()
            })
            let observation = ChatObservation(registration)
            stream.onTermination = { _ in Task { @MainActor in observation.remove() } }
        }
    }

    private func listenToChats(
        userId: String,
        onChange: @escaping ([ChatThread]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {

        chats
            .whereField("memberIds", arrayContains: userId)
            .addSnapshotListener { snapshot, error in

                if let error {
                    Task { @MainActor in onError(error) }
                    return
                }

                let threads = snapshot?.documents.compactMap { document in
                    try? document.data(as: ChatThread.self, with: .estimate)
                } ?? []

                // Sorted on the device so Firestore doesn't need a composite index
                let sorted = threads.sorted {
                    ($0.lastMessageAt ?? .distantPast) > ($1.lastMessageAt ?? .distantPast)
                }

                Task { @MainActor in onChange(sorted) }
            }
    }

    private func listenToMessages(
        chatId: String,
        onChange: @escaping ([ChatMessage]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {

        chats
            .document(chatId)
            .collection("messages")
            .order(by: "sentAt")
            .addSnapshotListener { snapshot, error in

                if let error {
                    Task { @MainActor in onError(error) }
                    return
                }

                // .estimate fills in the time for messages that haven't reached the server yet
                let messages = snapshot?.documents.compactMap { document in
                    try? document.data(as: ChatMessage.self, with: .estimate)
                } ?? []

                Task { @MainActor in onChange(messages) }
            }
    }

    func fetchChat(chatId: String) async throws -> ChatThread {
        try await chats
            .document(chatId)
            .getDocument()
            .data(as: ChatThread.self, with: .estimate)
    }

    // MARK: Writes

    func sendMessage(
        _ text: String,
        in chat: ChatThread,
        from userId: String,
        mediaType: ChatMediaType? = nil,
        mediaURL: String? = nil
    ) async throws {

        guard let chatId = chat.id else {
            return
        }

        guard AuthService.shared.currentUserId == userId, chat.memberIds.contains(userId),
              (mediaType == nil && mediaURL == nil) || mediaType?.deliveryURL(mediaURL) != nil else {
            throw URLError(.noPermissionsToReadFile)
        }
        let isInvite = mediaType == nil && text == Self.inviteText
        if isInvite {
            let remaining = inviteCooldown(chatID: chatId, userID: userId)
            guard remaining == 0 else { throw SendLimit.invite(remaining) }
        }
        let now = ContinuousClock.now
        if let last = lastSent[userId], last.duration(to: now) < sendInterval {
            throw SendLimit.message
        }
        guard inFlight.insert(userId).inserted else { throw SendLimit.message }
        defer { inFlight.remove(userId) }

        let senderName = chat.memberNames[userId] ?? "Player"
        let chatReference = chats.document(chatId)
        let message = ChatMessage(senderId: userId, senderName: senderName, text: text,
                                  mediaType: mediaType, mediaURL: mediaURL)
        let messageRef = chatReference.collection("messages").document()

        // One batch so the message, chat preview and alerts are saved together
        let batch = database.batch()

        try batch.setData(
            from: message,
            forDocument: messageRef
        )

        var chatUpdate: [String: Any] = [
            "lastMessage": text,
            "lastSenderId": userId,
            "lastSenderName": senderName,
            "lastMessageAt": FieldValue.serverTimestamp(),
            "lastMessageId": messageRef.documentID
        ]

        for memberId in chat.otherMemberIds(for: userId) {
            chatUpdate["unreadCounts.\(memberId)"] = FieldValue.increment(Int64(1))

            try NotificationService.shared.addMessageNotification(
                to: memberId,
                from: senderName,
                text: text,
                chatId: chatId,
                messageId: messageRef.documentID,
                in: batch
            )
        }

        batch.updateData(chatUpdate, forDocument: chatReference)

        try await batch.commit()
        lastSent[userId] = .now
        if isInvite {
            UserDefaults.standard.set(Date.now.timeIntervalSince1970,
                                      forKey: inviteKey(chatID: chatId, userID: userId))
        }
    }
    
    // MARK: - Share Post in Chat
    func sendSharedPost(
        _ post: SharedPostPreview,
        in chat: ChatThread,
        from userId: String,
        comment: String = ""
    ) async throws {
        guard let chatId = chat.id, !post.postId.isEmpty else {
            throw URLError(.badURL)
        }

        guard AuthService.shared.currentUserId == userId,
              chat.memberIds.contains(userId) else {
            throw URLError(.noPermissionsToReadFile)
        }

        let now = ContinuousClock.now

        if let last = lastSent[userId],
           last.duration(to: now) < sendInterval {
            throw SendLimit.message
        }

        guard inFlight.insert(userId).inserted else {
            throw SendLimit.message
        }

        defer { inFlight.remove(userId) }

        let senderName = chat.memberNames[userId] ?? "Player"
        let chatReference = chats.document(chatId)

        let trimmedComment = comment.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let messageText = trimmedComment.isEmpty
            ? "Shared a post"
            : trimmedComment

        let message = ChatMessage(
            senderId: userId,
            senderName: senderName,
            text: messageText,
            mediaType: nil,
            mediaURL: nil,
            sharedPost: post
        )

        let messageRef = chatReference.collection("messages").document()
        let batch = database.batch()

        try batch.setData(from: message, forDocument: messageRef)

        var chatUpdate: [String: Any] = [
            "lastMessage": messageText,
            "lastSenderId": userId,
            "lastSenderName": senderName,
            "lastMessageAt": FieldValue.serverTimestamp(),
            "lastMessageId": messageRef.documentID
        ]

        for memberId in chat.otherMemberIds(for: userId) {
            chatUpdate["unreadCounts.\(memberId)"] = FieldValue.increment(Int64(1))

            try NotificationService.shared.addMessageNotification(
                to: memberId,
                from: senderName,
                text: messageText,
                chatId: chatId,
                messageId: messageRef.documentID,
                in: batch
            )
        }

        batch.updateData(chatUpdate, forDocument: chatReference)

        try await batch.commit()
        lastSent[userId] = .now
    }

    private enum SendLimit: LocalizedError {
        case message
        case invite(Int)

        var errorDescription: String? {
            switch self {
            case .message: "Wait a second before sending again."
            case .invite(let seconds): "You can send another invite in \(seconds)s."
            }
        }
    }

    func markAsRead(chatId: String, userId: String) async throws {
        try await chats
            .document(chatId)
            .updateData(["unreadCounts.\(userId)": 0])
    }

    func typingEvents(in chatID: String) -> AsyncStream<[String: Date]> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { stream in
            let listener = chats.document(chatID).collection("typing")
                .addSnapshotListener { snapshot, error in
                    if error != nil {
                        stream.yield([:])
                        stream.finish()
                        return
                    }
                    var events: [String: Date] = [:]
                    for document in snapshot?.documents ?? [] {
                        if let expiry = document.data()["expiresAt"] as? Timestamp {
                            events[document.documentID] = expiry.dateValue()
                        }
                    }
                    stream.yield(events)
                }
            let observation = ChatObservation(listener)
            stream.onTermination = { _ in Task { @MainActor in observation.remove() } }
        }
    }

    func setTyping(in chatID: String, userID: String, active: Bool) {
        guard AuthService.shared.currentUserId == userID else { return }
        let event = chats.document(chatID).collection("typing").document(userID)
        if active {
            event.setData(["expiresAt": Timestamp(date: Date().addingTimeInterval(7))]) { _ in }
        } else {
            event.delete { _ in }
        }
    }

    func sharedActivity(for userID: String) -> AsyncStream<PlayerPresence?> {
        PlayerPresence.updates(for: userID)
    }

    // MARK: Start a conversation

    func listPlayers(excluding userId: String) async throws -> [ChatMember] {
        let docs = try await database.collection("spawnePlayersPublic").getDocuments()
        return docs.documents.compactMap { doc in
            let fields = doc.data()
            let handle = fields["handle"] as? String ?? ""
            guard doc.documentID != userId, !PlayerIdentity.isRetiredDemoCard(fields),
                  let name = fields["name"] as? String, !name.isEmpty else { return nil }
            return ChatMember(id: doc.documentID, name: name, handle: handle)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func sharePlayerCard(userId: String) async throws {
        let user = database.collection("users").document(userId)
        let directory = database.collection("spawnePlayersPublic").document(userId)
        _ = try await database.runTransaction { transaction, errorPointer in
            do {
                let fields = try transaction.getDocument(user).data() ?? [:]
                let identity = PlayerIdentity(uid: userId, fields: fields)
                guard fields["isPrivate"] as? Bool != true,
                      let name = (fields["displayName"] ?? fields["username"]) as? String,
                      !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ChatStartError.publicProfileRequired
                }
                if try !transaction.getDocument(directory).exists {
                    let activity = ""
                    transaction.setData([
                        "name": identity.name,
                        "handle": identity.handle,
                        "activity": activity,
                        "isPlaying": activity == PlayerActivityStatus.inGame.rawValue
                    ], forDocument: directory)
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    func startChat(userId: String, players: [ChatMember], groupName: String?) async throws -> ChatThread {
        let isGroup = groupName != nil
        let members = ([userId] + players.map(\.id)).sorted()
        guard Set(members).count == members.count,
              isGroup ? (3...8).contains(members.count) : members.count == 2 else {
            throw ChatStartError.invalidPlayers
        }

        let reference: DocumentReference
        if isGroup {
            reference = chats.document("group_" + UUID().uuidString)
        } else {
            let encoded = try JSONEncoder().encode(members)
            let key = SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined()
            reference = chats.document("direct_" + key)
        }

        let profile = try await ProfileAndTournamentService.shared.loadProfile()
        let myName = profile.displayName.isEmpty ? "Player" : String(profile.displayName.prefix(100))
        var names = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0.name) })
        names[userId] = myName
        let name = String((groupName ?? "").prefix(80))
        let data: [String: Any] = [
            "name": name,
            "isGroup": isGroup,
            "memberIds": members,
            "memberNames": names,
            "lastMessage": "",
            "lastSenderId": "",
            "lastSenderName": "",
            "lastMessageAt": FieldValue.serverTimestamp(),
            "unreadCounts": [:] as [String: Int]
        ]
        if !isGroup,
           let existing = try? await reference.getDocument().data(as: ChatThread.self, with: .estimate) {
            return existing
        }
        do {
            try await reference.setData(data)
        } catch {
            if !isGroup,
               let existing = try? await reference.getDocument().data(as: ChatThread.self, with: .estimate) {
                return existing
            }
            throw error
        }
        return try await reference.getDocument().data(as: ChatThread.self, with: .estimate)
    }
}

private enum ChatStartError: LocalizedError {
    case invalidPlayers
    case publicProfileRequired

    var errorDescription: String? {
        switch self {
        case .invalidPlayers: "Choose valid players for this conversation."
        case .publicProfileRequired: "Add a display name and turn off Private profile before sharing your player card."
        }
    }
}

@MainActor
private final class ChatObservation {
    private let registration: ListenerRegistration

    init(_ registration: ListenerRegistration) {
        self.registration = registration
    }

    func remove() { registration.remove() }
}
