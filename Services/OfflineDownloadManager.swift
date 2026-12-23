import Foundation

extension Notification.Name {
    static let offlineTopicsDidChange = Notification.Name("offlineTopicsDidChange")
}

final class OfflineDownloadManager: NSObject, @unchecked Sendable {
    static let shared = OfflineDownloadManager(
        store: .shared,
        firstPage: { try await EntryService().fetchEntries(request: $0) },
        sessionFactory: { delegate, queue in
            URLSession(configuration: backgroundConfiguration(), delegate: delegate, delegateQueue: queue)
        }
    )
    static let sessionIdentifier = "com.eksilik.app.offline-downloads"

    private let store: OfflineTopicStore
    private let firstPage: (TopicRequest) async throws -> EntryPageParser.ParsedPage
    private let sessionFactory: (URLSessionDownloadDelegate, OperationQueue) -> URLSession
    private let imageResolver: SozlukImageResolver
    private let stateQueue = DispatchQueue(label: "com.eksilik.offline-download-state")
    private var enqueuedKeys = Set<String>()
    private var backgroundCompletionHandlers: [() -> Void] = []
    private let pendingEventWork = DispatchGroup()
    private var activeSession: URLSession?
    private var session: URLSession {
        stateQueue.sync {
            if let activeSession { return activeSession }
            let delegateQueue = OperationQueue()
            delegateQueue.name = "com.eksilik.offline-download-delegate"
            delegateQueue.maxConcurrentOperationCount = 1
            let created = sessionFactory(self, delegateQueue)
            activeSession = created
            return created
        }
    }

    init(
        store: OfflineTopicStore,
        firstPage: @escaping (TopicRequest) async throws -> EntryPageParser.ParsedPage,
        sessionFactory: @escaping (URLSessionDownloadDelegate, OperationQueue) -> URLSession,
        imageResolver: SozlukImageResolver = .shared
    ) {
        self.store = store
        self.firstPage = firstPage
        self.sessionFactory = sessionFactory
        self.imageResolver = imageResolver
        super.init()
    }

    func activate() {
        session.getAllTasks { [weak self] tasks in
            guard let self else { return }
            let keys = tasks.compactMap { self.descriptor(for: $0)?.key }
            self.stateQueue.async {
                self.enqueuedKeys.formUnion(keys)
            }
        }
    }

    func reconnect(completionHandler: @escaping () -> Void) {
        stateQueue.async {
            self.backgroundCompletionHandlers.append(completionHandler)
        }
        activate()
    }

    func startDownload(
        title: String,
        request: TopicRequest,
        contentMode: OfflineContentMode,
        pageLimit: OfflinePageLimit
    ) async throws -> OfflineTopic {
        let cleanRequest = request
            .settingPage(nil)
            .applying(filter: contentMode == .sukela ? .niceAllTime : .none)
        let firstPage = try await self.firstPage(cleanRequest.settingPage(1))
        let resolvedTotalPages = max(1, firstPage.pagination.totalPages)
        let topic = OfflineTopic(
            title: title,
            request: cleanRequest,
            contentMode: contentMode,
            pageLimit: pageLimit,
            totalPages: resolvedTotalPages
        )

        await cancelTasks(topicID: topic.id)
        try await store.saveTopic(topic)
        try await store.updateStatus(id: topic.id, status: .downloading)
        try await store.savePage(OfflineTopicPage(
            topicID: topic.id,
            pageNumber: 1,
            title: firstPage.title.isEmpty ? title : firstPage.title,
            entries: firstPage.entries.map(OfflineEntry.init(entry:))
        ))
        await enqueueMedia(
            topicID: topic.id,
            rawURLs: firstPage.entries.flatMap(\.imageURLs)
                + firstPage.entries.compactMap { $0.author.avatarURL }
        )
        for page in topic.plannedPages where page != 1 {
            enqueuePage(topic: topic, page: page, retryCount: 0)
        }
        postChange()
        return try await store.loadTopic(id: topic.id)
    }

    func retry(topicID: String) async throws {
        let topic = try await store.loadTopic(id: topicID)
        let completed = Set(topic.completedPages)
        let remaining = topic.plannedPages.filter { !completed.contains($0) }
        try await store.updateStatus(id: topicID, status: remaining.isEmpty ? .completed : .downloading)
        for page in remaining {
            enqueuePage(topic: topic, page: page, retryCount: 0)
        }
        postChange()
    }

    func cancel(topicID: String) async {
        await cancelTasks(topicID: topicID)
        try? await store.updateStatus(id: topicID, status: .cancelled)
        postChange()
    }

    func delete(topicID: String) async throws {
        await cancelTasks(topicID: topicID)
        try await store.deleteTopic(id: topicID)
        postChange()
    }

    private static func backgroundConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        configuration.waitsForConnectivity = true
        configuration.httpMaximumConnectionsPerHost = 2
        configuration.httpCookieStorage = HTTPCookieStorage.shared
        configuration.httpShouldSetCookies = true
        configuration.timeoutIntervalForResource = 60 * 60

        return configuration
    }

    private func enqueuePage(topic: OfflineTopic, page: Int, retryCount: Int) {
        let descriptor = OfflineTransferDescriptor(
            kind: .page,
            topicID: topic.id,
            pageNumber: page,
            sourceURL: nil,
            retryCount: retryCount
        )
        let path = topic.request.settingPage(page).pathAndQuery
        guard let baseURL = URL(string: EksiRouter.baseURL),
              let url = URL(string: "/" + path, relativeTo: baseURL)?.absoluteURL else {
            processEvent { [self] in
                await transferFailed(descriptor, message: NetworkError.invalidURL.localizedDescription)
            }
            return
        }
        enqueue(descriptor: descriptor, url: url)
    }

    private func enqueueMedia(topicID: String, rawURLs: [String]) async {
        for rawURL in ImageURLNormalizer.normalizeStrings(rawURLs) {
            guard await store.localMediaURL(topicID: topicID, sourceURL: rawURL) == nil,
                  let url = URL(string: rawURL) else { continue }
            enqueueMedia(
                descriptor: OfflineTransferDescriptor(
                    kind: .media,
                    topicID: topicID,
                    pageNumber: nil,
                    sourceURL: rawURL,
                    retryCount: 0
                ),
                url: url
            )
        }
    }

    /// The file keeps its link as its key; only the download goes to the CDN.
    private func enqueueMedia(descriptor: OfflineTransferDescriptor, url: URL) {
        guard SozlukImageLink.code(in: url) != nil else {
            enqueue(descriptor: descriptor, url: url)
            return
        }
        processEvent { [self] in
            guard let resolved = try? await imageResolver.downloadURL(for: url),
                  let topic = try? await store.loadTopic(id: descriptor.topicID),
                  topic.status != .cancelled else { return }
            enqueue(descriptor: descriptor, url: resolved)
        }
    }

    private func enqueue(descriptor: OfflineTransferDescriptor, url: URL) {
        let shouldEnqueue = stateQueue.sync {
            enqueuedKeys.insert(descriptor.key).inserted
        }
        guard shouldEnqueue else { return }

        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        for (key, value) in EksiRouter.defaultHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if descriptor.kind == .media {
            request.setValue("image/avif,image/webp,image/apng,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
            request.setValue(EksiRouter.baseURL + "/", forHTTPHeaderField: "Referer")
        }

        let task = session.downloadTask(with: request)
        task.taskDescription = encoded(descriptor)
        if descriptor.retryCount > 0 {
            task.earliestBeginDate = Date().addingTimeInterval(pow(2, Double(descriptor.retryCount)) * 5)
        }
        task.resume()
    }

    private func cancelTasks(topicID: String) async {
        let tasks = await session.allTasks
        for task in tasks {
            guard descriptor(for: task)?.topicID == topicID else { continue }
            task.cancel()
        }
        stateQueue.sync {
            enqueuedKeys = enqueuedKeys.filter { !$0.hasPrefix("\(topicID)|") }
        }
    }

}

extension OfflineDownloadManager: URLSessionDownloadDelegate {
    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let descriptor = descriptor(for: downloadTask) else { return }

        switch descriptor.kind {
        case .page:
            do {
                let data = try Data(contentsOf: location)
                guard let html = String(data: data, encoding: .utf8) else {
                    throw NetworkError.decodingFailed
                }
                let statusCode = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
                let acceptedPaywallPage = statusCode == 403
                    && (html.contains("entry-item-list") || html.contains("topic-list"))
                guard (200...299).contains(statusCode) || acceptedPaywallPage else {
                    throw NetworkError.requestFailed(statusCode: statusCode)
                }
                let parsed = EntryPageParser.parse(html: html, currentUsername: nil)
                guard !parsed.title.isEmpty || !parsed.entries.isEmpty else {
                    throw NetworkError.decodingFailed
                }
                let page = OfflineTopicPage(
                    topicID: descriptor.topicID,
                    pageNumber: descriptor.pageNumber ?? 1,
                    title: parsed.title,
                    entries: parsed.entries.map(OfflineEntry.init(entry:))
                )
                let mediaURLs = parsed.entries.flatMap(\.imageURLs)
                    + parsed.entries.compactMap { $0.author.avatarURL }

                processEvent { [self] in
                    do {
                        try await store.savePage(page)
                        await enqueueMedia(topicID: descriptor.topicID, rawURLs: mediaURLs)
                        postChange()
                    } catch {
                        await transferFailed(descriptor, message: error.localizedDescription)
                    }
                }
            } catch {
                processEvent { [self] in await transferFailed(descriptor, message: error.localizedDescription) }
            }

        case .media:
            guard let sourceURL = descriptor.sourceURL else { return }
            let stagingURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("eksilik-media-\(UUID().uuidString)")
            do {
                let statusCode = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200...299).contains(statusCode) else {
                    throw NetworkError.requestFailed(statusCode: statusCode)
                }
                try FileManager.default.moveItem(at: location, to: stagingURL)
                processEvent { [self] in
                    do {
                        _ = try await store.saveMedia(
                            from: stagingURL,
                            topicID: descriptor.topicID,
                            sourceURL: sourceURL
                        )
                        postChange()
                    } catch {
                        try? FileManager.default.removeItem(at: stagingURL)
                        await transferFailed(descriptor, message: error.localizedDescription)
                    }
                }
            } catch {
                processEvent { [self] in await transferFailed(descriptor, message: error.localizedDescription) }
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let descriptor = descriptor(for: task) else { return }
        stateQueue.async {
            self.enqueuedKeys.remove(descriptor.key)
        }
        if let error {
            if (error as? URLError)?.code == .cancelled { return }
            processEvent { [self] in await transferFailed(descriptor, message: error.localizedDescription) }
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        stateQueue.async {
            let handlers = self.backgroundCompletionHandlers
            self.backgroundCompletionHandlers.removeAll()
            self.pendingEventWork.notify(queue: .main) {
                handlers.forEach { $0() }
            }
        }
    }

    private func processEvent(_ operation: @escaping @Sendable () async -> Void) {
        pendingEventWork.enter()
        Task {
            defer { pendingEventWork.leave() }
            await operation()
        }
    }

    private func transferFailed(_ descriptor: OfflineTransferDescriptor, message: String) async {
        _ = stateQueue.sync {
            enqueuedKeys.remove(descriptor.key)
        }
        if descriptor.retryCount < 2,
           let topic = try? await store.loadTopic(id: descriptor.topicID) {
            let next = descriptor.retrying()
            switch next.kind {
            case .page:
                enqueuePage(topic: topic, page: next.pageNumber ?? 1, retryCount: next.retryCount)
            case .media:
                if let sourceURL = next.sourceURL, let url = URL(string: sourceURL) {
                    enqueueMedia(descriptor: next, url: url)
                }
            }
        } else if descriptor.kind == .page {
            try? await store.updateStatus(id: descriptor.topicID, status: .failed, errorMessage: message)
            postChange()
        }
    }

    private func postChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .offlineTopicsDidChange, object: nil)
        }
    }

    private func encoded(_ descriptor: OfflineTransferDescriptor) -> String? {
        guard let data = try? JSONEncoder().encode(descriptor) else { return nil }
        return data.base64EncodedString()
    }

    private func descriptor(for task: URLSessionTask) -> OfflineTransferDescriptor? {
        guard let value = task.taskDescription,
              let data = Data(base64Encoded: value) else { return nil }
        return try? JSONDecoder().decode(OfflineTransferDescriptor.self, from: data)
    }
}
