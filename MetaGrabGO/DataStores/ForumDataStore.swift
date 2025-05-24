//
//  ForumDataStore.swift
//  MetaGrabGO
//
//  Created by David Zeng on 2020-05-22.
//  Copyright © 2020 David Zeng. All rights reserved.
//

import Foundation
import SwiftUI
import Combine
import Cloudinary

class ForumOtherDataStore: ObservableObject {
    private(set) var gameId: Int
    var forumNextPageStartIndex: Int?
    @Published var isLoadingNextPage: Bool = false
    @Published var isFollowed: Bool?
    @Published var threadCount: Int?
    @Published var followerCount: Int?
    
    private let API = APIClient()
    
    private var forumStatsLoadingProcess: AnyCancellable?
    private var followLoadingProcess: AnyCancellable?
    
    init(gameId: Int) {
        self.gameId = gameId
        self.forumNextPageStartIndex = nil
        self.isFollowed = nil
        self.threadCount = nil
        self.followerCount = nil
        
        self.fetchForumStats()
    }
    
    deinit {
        self.cancelForumStatsLoadingProcess()
        self.cancelFollowLoadingProcess()
    }
    
    func cancelForumStatsLoadingProcess() {
        self.forumStatsLoadingProcess?.cancel()
        self.forumStatsLoadingProcess = nil
    }
    
    func cancelFollowLoadingProcess() {
        self.followLoadingProcess?.cancel()
        self.followLoadingProcess = nil
    }
    
    func fetchForumStats() {
        let params = ["game_id": String(self.gameId)]
        guard let url = API.generateURL(resource: Resource.forums, endPoint: EndPoint.getForumStats, params: params) else {
            #if DEBUG
            print("Error: Failed to generate URL for fetchForumStats.")
            #endif
            return
        }
        let request = API.generateRequest(url: url, method: .GET)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.forumStatsLoadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: ForumStatsResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { completion in
                    switch completion {
                    case .finished:
                        self.cancelForumStatsLoadingProcess()
                    case .failure(let error):
                        #if DEBUG
                        print("error fetching forum stats: ", error)
                        #endif
                        self.cancelForumStatsLoadingProcess() // Also cancel on failure
                    }
                    processingRequestsTaskGroup.leave()
                    
                }, receiveValue: { [weak self] tempForumStatsResponse in
                    self?.isFollowed = tempForumStatsResponse.isFollowed
                    self?.threadCount = tempForumStatsResponse.threadCount
                    self?.followerCount = tempForumStatsResponse.followerCount
                })
        }
    }
    
    func followGame(gameId: Int) {
        if self.followLoadingProcess != nil {
            return
        }
        
        guard let url = API.generateURL(resource: Resource.games, endPoint: EndPoint.followGameByGameId, detail: String(gameId)) else {
            #if DEBUG
            print("Error: Failed to generate URL for followGame.")
            #endif
            return
        }
        let request = API.generateRequest(url: url, method: .POST)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.followLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.isFollowed = true
                        if self.followerCount != nil {
                           self.followerCount! += 1
                        } else {
                            // Handle case where followerCount was nil, perhaps fetch stats again or set to 1
                            self.followerCount = 1
                        }
                        self.cancelFollowLoadingProcess()
                    case .failure(let error):
                        #if DEBUG
                        print("error following game: ", error)
                        #endif
                         self.cancelFollowLoadingProcess() // Also cancel on failure
                    }
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func unfollowGame(gameId: Int) {
        if self.followLoadingProcess != nil {
            return
        }
        
        guard let url = API.generateURL(resource: Resource.games, endPoint: EndPoint.unfollowGameByGameId, detail: String(gameId)) else {
            #if DEBUG
            print("Error: Failed to generate URL for unfollowGame.")
            #endif
            return
        }
        let request = API.generateRequest(url: url, method: .POST)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.followLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.isFollowed = false
                        if self.followerCount != nil && self.followerCount! > 0 {
                            self.followerCount! -= 1
                        } else {
                             // Handle case where followerCount was nil or already 0
                            self.followerCount = 0
                        }
                        self.cancelFollowLoadingProcess()
                    case .failure(let error):
                        #if DEBUG
                        print("error unfollowing game: ", error)
                        #endif
                        self.cancelFollowLoadingProcess() // Also cancel on failure
                    }
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
}

class ForumDataStore: ObservableObject {
    @Published var threadsList: [Int]?
    
    var threadDataStores: [Int: ThreadDataStore]
    var game: Game
    
    let API = APIClient()
    private var cancellableSet: Set<AnyCancellable> = []
    private var loadingProcess: AnyCancellable?
    private var submitThreadProcess: AnyCancellable?
    
    init(game: Game) {
        self.threadsList = nil
        self.threadDataStores = [:]
        self.game = game
    }
    
    deinit {
        cancelLoadingProcess()
        cancellableSet.forEach { $0.cancel() }
        cancellableSet = []
        cancelSubmitThreadProcess()
    }
    
    func cancelLoadingProcess() {
        loadingProcess?.cancel()
        loadingProcess = nil
    }
    
    func cancelSubmitThreadProcess() {
        submitThreadProcess?.cancel()
        submitThreadProcess = nil
    }
    
    func insertGameHistory() {
        let gameId = self.game.id
        let params = ["game_id": String(gameId)]
        guard let url = API.generateURL(resource: Resource.games, endPoint: EndPoint.insertGameHistoryByUserId, params: params) else {
            #if DEBUG
            print("Error: Failed to generate URL for insertGameHistory.")
            #endif
            return
        }
        let request = API.generateRequest(url: url, method: .POST)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { completion in
                    switch completion {
                    case .finished:
                        #if DEBUG
                        print("success - added to game history")
                        #endif
                    case .failure(let error):
                        #if DEBUG
                        print("error adding to game history: ", error)
                        #endif
                    }
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
                .store(in: &self.cancellableSet)
        }
    }
    
    func fetchThreads(start:Int = 0, count:Int = 10, refresh: Bool = false, containerWidth: CGFloat, forumOtherDataStore: ForumOtherDataStore, maxImageHeight: CGFloat) {
        if forumOtherDataStore.isLoadingNextPage == true {
            return
        }
        
        DispatchQueue.main.async {
            if refresh == true {
                self.threadDataStores = [:]
                self.threadsList = nil
                forumOtherDataStore.forumNextPageStartIndex = nil
            }
        }
        
        if start != 0 {
            forumOtherDataStore.isLoadingNextPage = true
        }
        
        let params = ["start": String(start), "count": String(count), "game": String(game.id)]
        guard let url = API.generateURL(resource: Resource.threads, endPoint: EndPoint.getThreadsByGameId, params: params) else {
            #if DEBUG
            print("Error: Failed to generate URL for fetchThreads.")
            #endif
            forumOtherDataStore.isLoadingNextPage = false // Reset loading state
            return
        }
        let request = API.generateRequest(url: url, method: .GET)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.loadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: ThreadsResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.cancelLoadingProcess()
                    case .failure(let error):
                        #if DEBUG
                        print("error fetching threads: ", error)
                        #endif
                        self.cancelLoadingProcess() // Also cancel on failure
                    }
                    forumOtherDataStore.isLoadingNextPage = false
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] tempThreadsResponse in
                    guard let self = self else { return }
                    if tempThreadsResponse.threadsResponse.count == 0 && forumOtherDataStore.forumNextPageStartIndex == nil {
                        self.threadsList = []
                        forumOtherDataStore.forumNextPageStartIndex = -1
                        return
                    }
                    
                    var newThreadsList = [Int]()
                    for thread in tempThreadsResponse.threadsResponse {
                        if self.threadDataStores[thread.id] != nil {
                            continue
                        }
                        
                        newThreadsList.append(thread.id)
                        
                        var myVote: Vote? = nil
                        if thread.votes.count > 0 {
                            myVote = thread.votes[0]
                        }
                        
                        let author = thread.users[0] // Assuming users array is never empty
                        
                        guard let emojis = thread.emojis else {
                            #if DEBUG
                            print("Warning: Thread \(thread.id) has nil emojis. Using empty defaults.")
                            #endif
                            // Provide default empty values if emojis is nil
                            let threadDataStore = ThreadDataStore(gameId: self.game.id, thread: thread, vote: myVote, author: author, emojiArr: [], emojiReactionCount: [:], userArrPerEmoji: [:], didReactToEmojiDict: [:], containerWidth: containerWidth, maxImageHeight: maxImageHeight)
                            self.threadDataStores[thread.id] = threadDataStore
                            continue // Skip to next thread if emojis is nil
                        }
                        
                        let threadDataStore = ThreadDataStore(gameId: self.game.id, thread: thread, vote: myVote, author: author, emojiArr: emojis.emojisIdArr, emojiReactionCount: emojis.emojiReactionCountDict, userArrPerEmoji: emojis.userArrPerEmojiDict, didReactToEmojiDict: emojis.didReactToEmojiDict, containerWidth: containerWidth, maxImageHeight: maxImageHeight)
                        
                        self.threadDataStores[thread.id] = threadDataStore
                    }
                    
                    if tempThreadsResponse.hasNextPage == true {
                        forumOtherDataStore.forumNextPageStartIndex = start + count
                    } else {
                        forumOtherDataStore.forumNextPageStartIndex = -1
                    }
                    
                    if newThreadsList.count == 0 {
                        return
                    }
                    
                    if self.threadsList != nil {
                        self.threadsList?.append(contentsOf: newThreadsList)
                    } else {
                        self.threadsList = newThreadsList
                    }
                })
        }
    }
    
    func submitThread(forumDataStore: ForumDataStore, title: String, flair: Int, content: NSTextStorage, imageData: [UUID: Data], imagesArray: [UUID], userId:
        Int, containerWidth: CGFloat, forumOtherDataStore: ForumOtherDataStore, maxImageHeight: CGFloat) {
        
        if self.submitThreadProcess != nil {
            return
        }
        
        let cloudinary = CLDCloudinary(configuration: CLDConfiguration(cloudName: "dzengcdn", apiKey: "348513889264333", secure: true))
        let taskGroup = DispatchGroup()
        var imageUrls: [String] = []
        var imageWidths: [String] = []
        var imageHeights: [String] = []
        
        if imagesArray.count != 0 {
            for id in imagesArray {
                guard let currentImageData = imageData[id] else { // Safely unwrap imageData[id]
                    continue
                }
                
                taskGroup.enter()
                let preprocessChain = CLDImagePreprocessChain()
                    .addStep(CLDPreprocessHelpers.limit(width: 800, height: 800))
                    .addStep(CLDPreprocessHelpers.dimensionsValidator(minWidth: 10, maxWidth: 800, minHeight: 10, maxHeight: 800))
                _ = cloudinary.createUploader().upload(data: currentImageData, uploadPreset: "cyr1nlwn", preprocessChain: preprocessChain)
                    .response({response, error in
                        defer { taskGroup.leave() } // Ensure leave is called
                        if let error = error {
                             #if DEBUG
                             print("Cloudinary upload error: ", error)
                             #endif
                             return
                        }
                        if let secureUrl = response?.secureUrl, let width = response?.width, let height = response?.height {
                            imageUrls.append(secureUrl)
                            imageWidths.append(String(width))
                            imageHeights.append(String(height))
                        } else {
                            #if DEBUG
                            print("Cloudinary response missing secureUrl, width, or height.")
                            #endif
                        }
                    })
            }
        }
        
        taskGroup.notify(queue: DispatchQueue.global()) {
            let params = ["game_id": String(forumDataStore.game.id)]
            let json: [String: Any] = ["title": title, "content_string": content.string, "content_attributes": ["attributes": TextViewHelper.parseTextStorageAttributesAsBitRep(content: content)], "flair": flair, "image_urls": ["urls": imageUrls], "image_widths": ["widths": imageWidths], "image_heights": ["heights": imageHeights]]
            
            guard let url = self.API.generateURL(resource: Resource.threads, endPoint: EndPoint.postThreadByGameId, params: params) else {
                #if DEBUG
                print("Error: Failed to generate URL for submitThread.")
                #endif
                return
            }
            let request = self.API.generateRequest(url: url, method: .POST, json: json)
            
            self.API.accessTokenRefreshHandler(request: request)
            
            refreshingRequestTaskGroup.notify(queue: .global()) {
                let session = self.API.generateSession()
                processingRequestsTaskGroup.enter()
                self.submitThreadProcess = session.dataTaskPublisher(for: request)
                    .map(\.data)
                    .decode(type: NewThreadResponse.self, decoder: self.API.getJSONDecoder())
                    .receive(on: RunLoop.main)
                    .sink(receiveCompletion: { [weak self] completion in
                        guard let self = self else { return }
                        switch completion {
                        case .finished:
                            self.cancelSubmitThreadProcess()
                        case .failure(let error):
                            self.cancelSubmitThreadProcess()
                            #if DEBUG
                            print("error submitting thread: ", error)
                            #endif
                        }
                        processingRequestsTaskGroup.leave()
                    }, receiveValue: { [weak self] tempNewThreadResponse in
                        guard let self = self else { return }
                        let tempThread = tempNewThreadResponse.threadResponse
                        let vote = tempNewThreadResponse.voteResponse
                        
                        DispatchQueue.main.async {
                            guard let emojis = tempThread.emojis else {
                                #if DEBUG
                                print("Warning: New thread \(tempThread.id) has nil emojis. Using empty defaults.")
                                #endif
                                // Provide default empty values if emojis is nil
                                self.threadDataStores[tempThread.id] = ThreadDataStore(gameId: forumDataStore.game.id, thread: tempThread, vote: vote, author: tempThread.users[0], emojiArr: [], emojiReactionCount: [:], userArrPerEmoji: [:], didReactToEmojiDict: [:], containerWidth: containerWidth, maxImageHeight: maxImageHeight)
                                return
                            }

                            self.threadDataStores[tempThread.id] = ThreadDataStore(gameId: forumDataStore.game.id, thread: tempThread, vote: vote, author: tempThread.users[0], emojiArr: emojis.emojisIdArr, emojiReactionCount: emojis.emojiReactionCountDict, userArrPerEmoji: emojis.userArrPerEmojiDict, didReactToEmojiDict: emojis.didReactToEmojiDict, containerWidth: containerWidth, maxImageHeight: maxImageHeight)
                            
                            if self.threadsList != nil {
                                self.threadsList?.insert(tempThread.id, at: 0)
                            } else {
                                self.threadsList = [tempThread.id]
                            }
                            
                            if forumOtherDataStore.threadCount != nil {
                                forumOtherDataStore.threadCount! += 1
                            } else {
                                forumOtherDataStore.threadCount = 1
                            }
                        }
                    })
            }
        }
    }
}

var attributesEncodingCache: [Int: Any] = [:]
func generateTextStorageFromJson(contentString: String, contentAttributes: Attributes) -> NSTextStorage {
    let generatedTextStorage = NSTextStorage(string: contentString)
    
    for attribute in contentAttributes.attributes {
        let encode = attribute[0]
        let location = attribute[1]
        let length = attribute[2]
        
        if let cachedAttributes = attributesEncodingCache[encode] as? [NSAttributedString.Key : Any] {
            generatedTextStorage.addAttributes(cachedAttributes, range: NSMakeRange(location, length))
        } else {
            let attributesToBeApplied = TextViewHelper.generateAttributesFromEncoding(encode: encode)
            generatedTextStorage.addAttributes(attributesToBeApplied, range: NSMakeRange(location, length))
            attributesEncodingCache[encode] = attributesToBeApplied
        }
    }
    return generatedTextStorage
}

extension Date {
    func get(_ components: Calendar.Component..., calendar: Calendar = Calendar.current) -> DateComponents {
        return calendar.dateComponents(Set(components), from: self)
    }
    
    func get(_ component: Calendar.Component, calendar: Calendar = Calendar.current) -> Int {
        return calendar.component(component, from: self)
    }
}

class ThreadDataStore: ObservableObject {
    @Published private(set) var childCommentList: [Int]?
    private(set) var childComments: [Int: CommentDataStore]
    var desiredHeight: CGFloat
    var textStorage: NSTextStorage
    
    private(set) var imageLoaders: [Int: ImageLoader] = [:]
    private var imageLoaderSubs = [Int: AnyCancellable]()
    
    @Published private(set) var imageArr: [Int] = []
    @Published private(set) var isHidden: Bool = false
    @ObservedObject private(set) var emojis: EmojiDataStore
    private var emojisSub: AnyCancellable?
    
    @Published var hasNextPage: Bool = true
    @Published private(set) var isLoadingNextPage: Bool = false
    @Environment(\.imageCache) private var cache: ImageCache
    
    private(set) var gameId: Int
    private(set) var thread: Thread
    @Published private(set) var vote: Vote? // Made it @Published if UI depends on its changes
    private(set) var author: User
    private(set) var relativeDateString: String?
    
    private let API = APIClient()
    private var cancellableSet: Set<AnyCancellable> = []
    private var loadingProcess: AnyCancellable?
    
    private var emojiLoadingProcess: AnyCancellable?
    private var submitCommentProcess: AnyCancellable?
    private var hideProcess: AnyCancellable?
    private var sendReportProcess: AnyCancellable?
    
    private(set) var containerWidth: CGFloat
    private var spacingBetweenImages: CGFloat = 10
    private(set) var maxImageHeight: CGFloat = 0
    private(set) var imageDimensions: [(width: CGFloat, height: CGFloat)] = []
    
    private(set) var authorProfileImageLoader: ImageLoader?
    private var authorProfileImageLoaderSub: AnyCancellable?
    
    init(gameId: Int, thread: Thread, vote: Vote?, author: User, emojiArr: [Int], emojiReactionCount: [Int: Int], userArrPerEmoji: [Int: [User]], didReactToEmojiDict: [Int: Bool], containerWidth: CGFloat, maxImageHeight: CGFloat) {
        
        let currDate = Date()
        if currDate.timeIntervalSince1970 - thread.created.timeIntervalSince1970 <= 30 {
            self.relativeDateString = "just now"
        } else if currDate.timeIntervalSince1970 - thread.created.timeIntervalSince1970 > 172800 { // longer 2 days
            let components = thread.created.get(.day, .month)
            // Safely unwrap month and day from components
            if let month = components.month, let day = components.day {
                self.relativeDateString = String(format: "%02d", month) + "-" + String(format: "%02d", day)
            } else {
                self.relativeDateString = "Error formatting date" // Fallback
            }
        } else {
            self.relativeDateString = RelativeDateTimeFormatter().localizedString(for: thread.created, relativeTo: currDate)
        }
        
        let textStorage = generateTextStorageFromJson(contentString: thread.contentString, contentAttributes: thread.contentAttributes)
        
        self.textStorage = textStorage
        self.containerWidth = containerWidth
        self.desiredHeight = textStorage.height(containerWidth: containerWidth)
        self.gameId = gameId
        self.thread = thread
        self.vote = vote
        self.author = author
        
        self.childCommentList = nil
        self.childComments = [:]
        
        self.emojis = EmojiDataStore(serializedEmojiArr: emojiArr, emojiReactionCount: emojiReactionCount, userArrPerEmoji: userArrPerEmoji, didReactToEmojiDict: didReactToEmojiDict)
        self.emojisSub = emojis.objectWillChange.receive(on: DispatchQueue.main).sink(receiveValue: {[weak self] _ in self?.objectWillChange.send()
        })
        
        self.calculateImagesDimensions(imageWidths: thread.imageWidths, imageHeights: thread.imageHeights, maxImageHeightLimit: maxImageHeight)
        
        self.mountImages()
        self.mountAuthorProfileImage()
    }
    
    deinit {
        cancelLoadingProcess()
        cancellableSet.forEach { $0.cancel() }
        cancellableSet = []
        
        self.cancelSubmitCommentProcess()
        self.cancelEmojiLoadingProcess()
        self.cancelHideProcess()
        self.cancelReportProcess()
        authorProfileImageLoaderSub?.cancel()
        imageLoaderSubs.values.forEach { $0.cancel() }
    }
    
    func cancelSubmitCommentProcess() {
        self.submitCommentProcess?.cancel()
        self.submitCommentProcess = nil
    }
    
    func cancelEmojiLoadingProcess() {
        self.emojiLoadingProcess?.cancel()
        self.emojiLoadingProcess = nil
    }
    
    func cancelHideProcess() {
        self.hideProcess?.cancel()
        self.hideProcess = nil
    }
    
    func cancelReportProcess() {
        self.sendReportProcess?.cancel()
        self.sendReportProcess = nil
    }
    
    func calculateImagesDimensions(imageWidths: ImageWidths, imageHeights: ImageHeights, maxImageHeightLimit: CGFloat) {
        var dimensions: [(width: CGFloat, height: CGFloat)] = []
        var maximumHeight: CGFloat = 0
        var totalScaledWidth: CGFloat = 0
        let numImages = imageWidths.widths.count
        let numberFormatter = NumberFormatter()

        for i in 0..<numImages {
            guard let cgHeightNumber = numberFormatter.number(from: imageHeights.heights[i]),
                  let cgWidthNumber = numberFormatter.number(from: imageWidths.widths[i]) else {
                #if DEBUG
                print("Warning: Could not parse image height/width string for image at index \(i). Skipping this image in dimension calculation.")
                #endif
                dimensions.append((0,0)) // Append zero dimensions or handle error appropriately
                continue
            }
            let cgHeight = CGFloat(truncating: cgHeightNumber)
            let cgWidth = CGFloat(truncating: cgWidthNumber)

            let scaleDownHeight = min(cgHeight, maxImageHeightLimit)
            
            let overHeightScaleDownFactor = cgHeight > 0 ? scaleDownHeight / cgHeight : 1 // Avoid division by zero
            let scaledWidth = overHeightScaleDownFactor * cgWidth
            
            totalScaledWidth += scaledWidth
            dimensions.append((scaledWidth, scaleDownHeight))
            maximumHeight = max(maximumHeight, cgHeight) // Should be scaleDownHeight?
        }
        
        let availableWidth = self.containerWidth - (CGFloat(numImages > 0 ? numImages - 1 : 0) * spacingBetweenImages) // Ensure numImages-1 is not negative
        
        var scaleFactorDueToWidthConstraint: CGFloat = 1
        if totalScaledWidth > 0 && availableWidth < totalScaledWidth { // Avoid division by zero
            scaleFactorDueToWidthConstraint = availableWidth / totalScaledWidth
        }
        
        self.maxImageHeight = 0 // Reset before recalculating
        for i in 0..<numImages {
            dimensions[i].width *= scaleFactorDueToWidthConstraint
            dimensions[i].height *= scaleFactorDueToWidthConstraint
            
            self.maxImageHeight = max(self.maxImageHeight, dimensions[i].height)
        }
        
        self.imageDimensions = dimensions
        return
    }
    
    func cancelLoadingProcess() {
        loadingProcess?.cancel()
        loadingProcess = nil
    }
    
    func addCommentToChildList(commentDataStore: CommentDataStore) {
        if self.childComments[commentDataStore.comment.id] == nil {
            if self.childCommentList != nil {
                self.childCommentList!.append(commentDataStore.comment.id)
            } else {
                self.childCommentList = [commentDataStore.comment.id]
            }
            self.childComments[commentDataStore.comment.id] = commentDataStore
        }
    }
    
    func mountImages() {
        for (index, imageUrl) in thread.imageUrls.urls.enumerated() {
            imageLoaders[index] = ImageLoader(url: imageUrl, cache: cache, whereIsThisFrom: "thread: " + String(self.thread.id) + " image: " + String(index), loadManually: true)
            self.imageLoaderSubs[index] = imageLoaders[index]?.objectWillChange.receive(on: DispatchQueue.main).sink(receiveValue: {[weak self] _ in self?.objectWillChange.send() })
            imageArr.append(index)
        }
    }
    
    func mountAuthorProfileImage() {
        if author.profileImageUrl != "" {
            self.authorProfileImageLoader = ImageLoader(url: author.profileImageUrl, cache: cache, whereIsThisFrom: "thread author profile image loader", loadManually: true)
            self.authorProfileImageLoaderSub = authorProfileImageLoader?.objectWillChange.receive(on: DispatchQueue.main).sink(receiveValue: {[weak self] _ in self?.objectWillChange.send() })
        } else {
            #if DEBUG
            print("no profile picture to mount for author \(author.username)")
            #endif
        }
    }
        
    func loadImages() {
        for index in imageArr {
            imageLoaders[index]?.load()
        }
    }
    
    func upvoteByExistingVoteId() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.upvoteByExistingVoteId) else {
            return
        }
        
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.thread.upvotes += 1
                        self.vote?.direction = 1 // Safely update if vote exists
                        if let userImage = myUserImage {
                             self.emojis.addEmojiToStore(emojiId: 0, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.upvotes)
                        } else {
                            #if DEBUG
                            print("Warning: myUserImage is nil, cannot add emoji for user.")
                            #endif
                        }
                        self.emojis.isLoading = false
                    case .failure(let error):
                        #if DEBUG
                        print("error upvoting by existing vote id: ", error)
                        #endif
                        self.emojis.isLoading = false // Reset on failure too
                    }
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func downvoteByExistingVoteId() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.downvoteByVoteId) else {
            return
        }
        
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                     guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.thread.downvotes += 1
                        self.vote?.direction = -1
                        if let userImage = myUserImage {
                            self.emojis.addEmojiToStore(emojiId: 1, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.downvotes)
                        } else {
                            #if DEBUG
                            print("Warning: myUserImage is nil, cannot add emoji for user.")
                            #endif
                        }
                        self.emojis.isLoading = false
                    case .failure(let error):
                        #if DEBUG
                        print("error downvoting by existing vote id: ", error)
                        #endif
                        self.emojis.isLoading = false
                    }
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func addNewUpvote() {
        guard self.emojiLoadingProcess == nil, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.addNewUpvoteByThreadId) else {
            return
        }
        
        let json: [String: Any] = ["thread_id": thread.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: Vote.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        // Vote object is received in receiveValue
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error adding new upvote: ", error)
                        #endif
                        self.emojis.isLoading = false
                    }
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] vote in
                    guard let self = self else { return }
                    self.vote = vote
                    self.thread.upvotes += 1
                     if let userImage = myUserImage {
                        self.emojis.addEmojiToStore(emojiId: 0, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.upvotes)
                    } else {
                        #if DEBUG
                        print("Warning: myUserImage is nil, cannot add emoji for user.")
                        #endif
                    }
                    self.emojis.isLoading = false
                })
        }
    }
    
    func switchUpvote() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.switchUpvoteByThreadId) else {
            return
        }
        
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.vote?.direction = 1
                        self.thread.upvotes += 1
                        self.thread.downvotes -= 1 // Assuming downvotes can go < 0 if logic allows
                        if let userImage = myUserImage {
                            self.emojis.removeEmojiFromStore(emojiId: 1, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.downvotes)
                            self.emojis.addEmojiToStore(emojiId: 0, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.upvotes)
                        } else {
                            #if DEBUG
                            print("Warning: myUserImage is nil during switchUpvote.")
                            #endif
                        }
                        self.emojis.isLoading = false
                    case .failure(let error):
                        #if DEBUG
                        print("error switching upvote: ", error)
                        #endif
                        self.emojis.isLoading = false
                    }
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func addNewDownvote() {
        guard self.emojiLoadingProcess == nil, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.addNewDownvoteByThreadId) else {
            return
        }
        
        let json: [String: Any] = ["thread_id": self.thread.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: Vote.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error adding new downvote: ", error)
                        #endif
                        self.emojis.isLoading = false
                    }
                     self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] vote in
                    guard let self = self else { return }
                    self.vote = vote
                    self.thread.downvotes += 1
                    if let userImage = myUserImage {
                        self.emojis.addEmojiToStore(emojiId: 1, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.downvotes)
                    } else {
                         #if DEBUG
                        print("Warning: myUserImage is nil, cannot add emoji for user.")
                        #endif
                    }
                    self.emojis.isLoading = false
                })
        }
    }
    
    func switchDownvote() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.switchDownvoteByThreadId) else {
            return
        }
        
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.vote?.direction = -1
                        self.thread.upvotes -= 1 // Assuming upvotes can go < 0 if logic allows
                        self.thread.downvotes += 1
                        if let userImage = myUserImage {
                             self.emojis.removeEmojiFromStore(emojiId: 0, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.upvotes)
                             self.emojis.addEmojiToStore(emojiId: 1, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: self.thread.downvotes)
                        } else {
                            #if DEBUG
                            print("Warning: myUserImage is nil during switchDownvote.")
                            #endif
                        }
                        self.emojis.isLoading = false
                    case .failure(let error):
                        #if DEBUG
                        print("error switching downvote: ", error)
                        #endif
                        self.emojis.isLoading = false
                    }
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func addEmojiByThreadId(emojiId: Int) {
        guard self.emojiLoadingProcess == nil, let url = self.API.generateURL(resource: Resource.emojis, endPoint: EndPoint.addEmojiByThreadId) else {
            return
        }
        
        let json: [String: Any] = ["thread_id": self.thread.id, "emoji_id": emojiId]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: EmojiResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        // EmojiResponse received in receiveValue
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error adding emoji by thread id: ", error)
                        #endif
                    }
                    self.emojis.isLoading = false // Always reset loading state
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] emojiResponse in
                    guard let self = self else { return }
                    if let userImage = myUserImage {
                        self.emojis.addEmojiToStore(emojiId: emojiId, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: emojiResponse.newEmojiCount)
                    } else {
                        #if DEBUG
                        print("Warning: myUserImage is nil, cannot add emoji for user.")
                        #endif
                    }
                })
        }
    }
    
    func removeEmojiByThreadId(emojiId: Int) {
        guard self.emojiLoadingProcess == nil, let url = self.API.generateURL(resource: Resource.emojis, endPoint: EndPoint.removeEmojiByThreadId) else {
            return
        }
        
        let json: [String: Any] = ["thread_id": self.thread.id, "emoji_id": emojiId]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: EmojiResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                     guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error removing emoji by thread id: ", error)
                        #endif
                    }
                    self.emojis.isLoading = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] emojiResponse in
                    guard let self = self else { return }
                     if let userImage = myUserImage {
                        self.emojis.removeEmojiFromStore(emojiId: emojiId, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: emojiResponse.newEmojiCount)
                    } else {
                         #if DEBUG
                        print("Warning: myUserImage is nil, cannot remove emoji for user.")
                        #endif
                    }
                })
        }
    }
    
    func deleteVote() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.deleteVoteByVoteIdThread) else {
            return
        }
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        let originalVoteDirection = self.vote?.direction // Safely get original direction
                        if originalVoteDirection == 1 {
                            self.thread.upvotes -= 1
                        } else if originalVoteDirection == -1 { // only decrement if it was -1
                            self.thread.downvotes -= 1
                        }
                        
                        self.vote?.direction = 0 // Set to neutral
                        
                        if let userImage = myUserImage, let direction = originalVoteDirection {
                             self.emojis.removeEmojiFromStore(emojiId: direction == 1 ? 0 : 1, user: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), newEmojiCount: direction == 1 ? self.thread.upvotes : self.thread.downvotes)
                        } else {
                            #if DEBUG
                            print("Warning: myUserImage or originalVoteDirection is nil, cannot remove emoji for user.")
                            #endif
                        }
                    case .failure(let error):
                        #if DEBUG
                        print("error deleting vote: ", error)
                        #endif
                    }
                    self.emojis.isLoading = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func sendReportByThreadId(reason: String, taskGroup: DispatchGroup?) {
        guard self.sendReportProcess == nil, let url = self.API.generateURL(resource: Resource.reports, endPoint: EndPoint.addReportByThreadId) else {
            taskGroup?.leave() // Ensure task group is left if guard fails early
            return
        }
        
        taskGroup?.enter()
        let json: [String: Any] = ["thread_id": self.thread.id, "report_reason": reason]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.sendReportProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { taskGroup?.leave(); processingRequestsTaskGroup.leave(); return }
                    switch completion {
                    case .finished:
                        #if DEBUG
                        print("Report has been sent for thread: ", self.thread.id)
                        #endif
                    case .failure(let error):
                        #if DEBUG
                        print("error sending report by thread id: ", error)
                        #endif
                    }
                    self.cancelReportProcess()
                    processingRequestsTaskGroup.leave()
                    taskGroup?.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func hideThread(threadId: Int) {
        guard self.hideProcess == nil, let url = API.generateURL(resource: Resource.usersProfile, endPoint: EndPoint.hideThreadByUserId) else {
            return
        }
        
        let json: [String: Any] = ["hide_thread_id": threadId]
        let request = API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.hideProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.isHidden = true
                    case .failure(let error):
                        #if DEBUG
                        print("error hiding thread: ", error)
                        #endif
                    }
                    self.cancelHideProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func unhideThread(threadId: Int) {
        guard self.hideProcess == nil, let url = API.generateURL(resource: Resource.usersProfile, endPoint: EndPoint.unhideThreadByUserId) else {
            return
        }
        
        let json: [String: Any] = ["unhide_thread_id": threadId]
        let request = API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.hideProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.isHidden = false
                    case .failure(let error):
                        #if DEBUG
                        print("error unhiding thread: ", error)
                        #endif
                    }
                    self.cancelHideProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }    
    }
    
    func postMainComment(content: NSTextStorage, containerWidth: CGFloat) {
        guard self.submitCommentProcess == nil,
              let url = API.generateURL(resource: Resource.comments, endPoint: EndPoint.postCommentByThreadId, params: ["thread_id": String(self.thread.id)])
        else {
            return
        }
        
        let json: [String: Any] = ["content_string": content.string, "content_attributes": ["attributes": TextViewHelper.parseTextStorageAttributesAsBitRep(content: content)]]
        let request = API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.submitCommentProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: NewCommentResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error posting main comment: ", error)
                        #endif
                    }
                    self.cancelSubmitCommentProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] tempNewCommentResponse in
                    guard let self = self else { return }
                    let tempMainComment = tempNewCommentResponse.commentResponse
                    let tempVote = tempNewCommentResponse.voteResponse
                    
                    guard let userImage = myUserImage else {
                        #if DEBUG
                        print("Error: myUserImage is nil, cannot create CommentDataStore for new comment.")
                        #endif
                        return
                    }
                    
                    let commentDataStore = CommentDataStore(ancestorThreadId: self.thread.id, gameId: self.gameId, comment: tempMainComment, vote: tempVote, author: User(id: keychainService.getUserId(), username: keychainService.getUserName(), profileImageUrl: userImage.profileImageUrl, profileImageWidth: userImage.profileImageWidth, profileImageHeight: userImage.profileImageHeight), containerWidth: containerWidth, hasNextPage: false)
                    
                    self.childComments[tempMainComment.id] = commentDataStore
                    if self.childCommentList != nil {
                        self.childCommentList!.insert(tempMainComment.id, at: 0)
                    } else {
                        self.childCommentList = [tempMainComment.id]
                    }
                    
                    UIApplication.shared.endEditing()
                })
        }
    }
    
    func fetchCommentTreeByThreadId(start:Int = 0, count:Int = 20, size:Int = 50, refresh: Bool = false, containerWidth: CGFloat, leadPadding: CGFloat) {
        if self.loadingProcess != nil || self.hasNextPage == false {
            return
        }
        
        if start != 0 {
            self.isLoadingNextPage = true
        }
        
        let params = ["parent_thread_id": String(self.thread.id), "start": String(start), "count": String(count), "size": String(size)]
        guard let url = API.generateURL(resource: Resource.comments, endPoint: EndPoint.getCommentTreeByThreadId, params: params) else {
            #if DEBUG
            print("Error: Failed to generate URL for fetchCommentTreeByThreadId.")
            #endif
            self.isLoadingNextPage = false
            return
        }
        let request = API.generateRequest(url: url, method: .GET)
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.loadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: CommentsResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error fetching comment tree by thread id: ", error)
                        #endif
                    }
                    self.cancelLoadingProcess()
                    self.isLoadingNextPage = false
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] serializedComments in
                    guard let self = self else { return }
                    
                    var levelArr = [Int]()
                    var levelStore = [Int: CommentDataStore]()
                    
                    var nextLevelArr = [Int]()
                    var nextLevelStore = [Int: CommentDataStore]()
                    
                    var levelCount = 0
                    var i = 0
                    var j = 0
                    
                    var x = 0 // level pointer
                    
                    var firstLevelArr = [Int]()
                    var firstLevelStore = [Int: CommentDataStore]()
                    
                    while i < serializedComments.commentsResponse.count {
                        // end of level
                        while j < serializedComments.commentBreaksArr.count && serializedComments.commentBreaksArr[j] < i {
                            if levelCount == 0 {
                                firstLevelArr = nextLevelArr
                                firstLevelStore = nextLevelStore
                                
                                levelArr = nextLevelArr
                                levelStore = nextLevelStore
                                
                                nextLevelArr = []
                                nextLevelStore = [:]
                                
                                levelCount += 1
                            } else {
                                x += 1
                                if x >= levelArr.count {
                                    levelArr = nextLevelArr
                                    levelStore = nextLevelStore
                                    
                                    nextLevelArr = []
                                    nextLevelStore = [:]
                                    
                                    x = 0
                                    levelCount += 1
                                }
                            }
                            j += 1
                        }
                        
                        let commentId = serializedComments.commentsResponse[i].id
                        nextLevelArr.append(commentId)
                        
                        var vote: Vote?
                        if serializedComments.commentsResponse[i].votes.count > 0 {
                            vote = serializedComments.commentsResponse[i].votes[0]
                        }
                        
                        let commentDataStore = CommentDataStore(ancestorThreadId: self.thread.id, gameId: self.gameId, comment:  serializedComments.commentsResponse[i], vote: vote, author: serializedComments.commentsResponse[i].users[0], containerWidth: containerWidth - leadPadding * CGFloat(levelCount), hasNextPage: serializedComments.hasNextPage)
                        
                        nextLevelStore[commentId] = commentDataStore
                        
                        if levelCount > 0 {
                             guard levelArr.indices.contains(x), let parentCommentDS = levelStore[levelArr[x]] else {
                                 #if DEBUG
                                 print("Error: Parent comment data store not found or index out of bounds.")
                                 #endif
                                 // Potentially skip this child or handle error
                                 i += 1
                                 continue
                             }
                             parentCommentDS.addCommentToChildList(commentDataStore: commentDataStore)
                        }
                        
                        i += 1
                    }
                    
                    if levelCount == 0 {
                        firstLevelArr = nextLevelArr
                        firstLevelStore = nextLevelStore
                    }
                    
                    for commentId in firstLevelArr {
                         if let store = firstLevelStore[commentId] {
                            self.childComments[commentId] = store
                        }
                    }
                    
                    if self.childCommentList == nil {
                        self.childCommentList = firstLevelArr
                    } else {
                        self.childCommentList?.append(contentsOf: firstLevelArr)
                    }
                    
                    self.hasNextPage = serializedComments.hasNextPage
                })
        }
    }
}

class CommentDataStore: ObservableObject {
    @Published private(set) var childCommentList: [Int]
    @Published var isLoadingNextPage: Bool = false
    @Published var isHidden: Bool = false
    @Published var vote: Vote?
    @Published var isVoting: Bool = false
    @Published var hasNextPage: Bool
    @Published var showChildComments: Bool = true
    
    var textStorage: NSTextStorage
    var desiredHeight: CGFloat
    
    private(set) var childComments: [Int: CommentDataStore]
    private(set) var comment: Comment
    private(set) var relativeDateString: String?
    private(set) var ancestorThreadId: Int
    private(set) var gameId: Int
    private(set) var author: User
    
    private let API = APIClient()
    private var cancellableSet: Set<AnyCancellable> = []
    private var loadingProcess: AnyCancellable?
    private var submitCommentProcess: AnyCancellable?
    private var emojiLoadingProcess: AnyCancellable?
    private var hideProcess: AnyCancellable?
    private var reportProcess: AnyCancellable?
    
    private(set) var authorProfileImageLoader: ImageLoader?
    private var authorProfileImageLoaderSub: AnyCancellable?
    @Environment(\.imageCache) private var cache: ImageCache
    
    init(ancestorThreadId: Int, gameId: Int, comment: Comment, vote: Vote?, author: User, containerWidth: CGFloat, hasNextPage: Bool) {
        self.hasNextPage = hasNextPage
        self.ancestorThreadId = ancestorThreadId
        self.gameId = gameId
        self.comment = comment
        self.vote = vote
        self.author = author
        
        let currDate = Date()
        if currDate.timeIntervalSince1970 - comment.created.timeIntervalSince1970 <= 30 {
            self.relativeDateString = "just now"
        } else if currDate.timeIntervalSince1970 - comment.created.timeIntervalSince1970 > 172800 { // longer 2 days
            let components = comment.created.get(.day, .month)
            if let month = components.month, let day = components.day {
                 self.relativeDateString = String(format: "%02d", month) + "-" + String(format: "%02d", day)
            } else {
                self.relativeDateString = "Error formatting date"
            }
        } else {
            self.relativeDateString = RelativeDateTimeFormatter().localizedString(for: comment.created, relativeTo: currDate)
        }
        
        let generatedTextStorage = generateTextStorageFromJson(contentString: comment.contentString, contentAttributes: comment.contentAttributes)
        self.textStorage = generatedTextStorage
        self.desiredHeight = generatedTextStorage.height(containerWidth: containerWidth)
        
        self.childCommentList = []
        self.childComments = [:]
        
        self.mountAuthorProfileImage()
    }
    
    deinit {
        cancelLoadingProcess()
        cancellableSet.forEach { $0.cancel() }
        cancellableSet = []
        self.cancelHideProcess()
        self.cancelReportProcess()
        self.cancelEmojiLoadingProcess()
        self.cancelSubmitCommentProcess() // Added missing cancel
        authorProfileImageLoaderSub?.cancel()
    }
    
    func cancelLoadingProcess() {
        loadingProcess?.cancel()
        loadingProcess = nil
    }
    
    func cancelEmojiLoadingProcess() {
        self.emojiLoadingProcess?.cancel()
        self.emojiLoadingProcess = nil
    }
    
    func cancelSubmitCommentProcess() {
        self.submitCommentProcess?.cancel()
        self.submitCommentProcess = nil
    }
    
    func cancelHideProcess() {
        self.hideProcess?.cancel()
        self.hideProcess = nil
    }
    
    func cancelReportProcess() {
        self.reportProcess?.cancel()
        self.reportProcess = nil
    }
    
    func toggleShowChildComments() {
        self.showChildComments.toggle()
    }
    
    func mountAuthorProfileImage() {
        if author.profileImageUrl != "" {
            self.authorProfileImageLoader = ImageLoader(url: author.profileImageUrl, cache: cache, whereIsThisFrom: "comment author profile image loader", loadManually: true)
            self.authorProfileImageLoaderSub = authorProfileImageLoader?.objectWillChange.receive(on: DispatchQueue.main).sink(receiveValue: {[weak self] _ in self?.objectWillChange.send() })
        } else {
            #if DEBUG
            print("no profile picture to mount for author \(author.username) in comment \(comment.id)")
            #endif
        }
    }
    
    func upvoteByExistingVoteId() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.upvoteByExistingVoteId) else {
            return
        }
        
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.comment.upvotes += 1
                        self.vote?.direction = 1
                    case .failure(let error):
                        #if DEBUG
                        print("error upvoting comment by existing vote id: ", error)
                        #endif
                    }
                    self.isVoting = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func downvoteByExistingVoteId() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.downvoteByVoteId) else {
            return
        }
        
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in    
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.comment.downvotes += 1
                        self.vote?.direction = -1
                    case .failure(let error):
                        #if DEBUG
                        print("error downvoting comment by existing vote id: ", error)
                        #endif
                    }
                    self.isVoting = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func addCommentToChildList(commentDataStore: CommentDataStore) {
        if self.childComments[commentDataStore.comment.id] == nil {
            self.childCommentList.append(commentDataStore.comment.id)
            self.childComments[commentDataStore.comment.id] = commentDataStore
        }
    }
    
    func addNewUpvote() {
        guard self.emojiLoadingProcess == nil, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.addNewUpvoteByCommentId) else {
            return
        }
        
        let json: [String: Any] = ["comment_id": comment.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: Vote.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error adding new upvote to comment: ", error)
                        #endif
                    }
                    self.isVoting = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] vote in
                    guard let self = self else { return }
                    self.vote = vote
                    self.comment.upvotes += 1
                    // self.isVoting = false // Already set in completion
                })
        }
    }
    
    func switchUpvote() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.switchUpvoteByCommentId) else {
            return
        }
        
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.vote?.direction = 1
                        self.comment.upvotes += 1
                        self.comment.downvotes -= 1
                    case .failure(let error):
                        #if DEBUG
                        print("error switching upvote for comment: ", error)
                        #endif
                    }
                    self.isVoting = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func addNewDownvote() {
        guard self.emojiLoadingProcess == nil, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.addNewDownvoteByCommentId) else {
            return
        }
        
        let json: [String: Any] = ["comment_id": self.comment.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: Vote.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error adding new downvote to comment: ", error)
                        #endif
                    }
                    self.isVoting = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] vote in
                    guard let self = self else { return }
                    self.vote = vote
                    self.comment.downvotes += 1
                    // self.isVoting = false // Already set in completion
                })
        }
    }
    
    func switchDownvote() {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.switchDownvoteByCommentId) else {
            return
        }
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.vote?.direction = -1
                        self.comment.upvotes -= 1
                        self.comment.downvotes += 1
                    case .failure(let error):
                        #if DEBUG
                        print("error switching downvote for comment: ", error)
                        #endif
                    }
                    self.isVoting = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func deleteVote(taskGroup: DispatchGroup? = nil) {
        guard self.emojiLoadingProcess == nil, let currentVote = self.vote, let url = self.API.generateURL(resource: Resource.votes, endPoint: EndPoint.deleteVoteByVoteIdComment) else {
            taskGroup?.leave()
            return
        }
        // taskGroup?.enter() // Should be after guard if we want to ensure leave is paired
        let json: [String: Any] = ["vote_id": currentVote.id]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.emojiLoadingProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        if self.vote?.direction == 1 {
                            self.comment.upvotes -= 1
                        } else if self.vote?.direction == -1 {
                            self.comment.downvotes -= 1
                        }
                        self.vote?.direction = 0
                    case .failure(let error):
                        #if DEBUG
                        print("error deleting vote for comment: ", error)
                        #endif
                    }
                    self.isVoting = false
                    self.cancelEmojiLoadingProcess()
                    processingRequestsTaskGroup.leave()
                    taskGroup?.leave() // Ensure taskGroup is left if provided
                }, receiveValue: { _ in
                })
        }
    }
    
    func sendReportByCommentId(reason: String, taskGroup: DispatchGroup?) {
        guard self.reportProcess == nil, let url = self.API.generateURL(resource: Resource.reports, endPoint: EndPoint.addReportByCommentId) else {
            taskGroup?.leave()
            return
        }
        
        taskGroup?.enter()
        let json: [String: Any] = ["comment_id": self.comment.id, "report_reason": reason]
        let request = self.API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.reportProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { taskGroup?.leave(); processingRequestsTaskGroup.leave(); return }
                    switch completion {
                    case .finished:
                        #if DEBUG
                        print("Report has been sent for comment: ", self.comment.id)
                        #endif
                    case .failure(let error):
                        #if DEBUG
                        print("error sending report for comment: ", error)
                        #endif
                    }
                    self.cancelReportProcess()
                    taskGroup?.leave()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func hideComment() {
        guard self.hideProcess == nil, let url = API.generateURL(resource: Resource.usersProfile, endPoint: EndPoint.hideCommentByUserId) else {
            return
        }
        
        let json: [String: Any] = ["hide_comment_id": self.comment.id]
        let request = API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.hideProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.isHidden = true
                    case .failure(let error):
                        #if DEBUG
                        print("error hiding comment: ", error)
                        #endif
                    }
                    self.cancelHideProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func unhideComment() {
        guard self.hideProcess == nil, let url = API.generateURL(resource: Resource.usersProfile, endPoint: EndPoint.unhideCommentByUserId) else {
            // Note: Endpoint in original code was unhideThreadByUserId, assuming it should be unhideCommentByUserId
            return
        }
        
        let json: [String: Any] = ["unhide_comment_id": self.comment.id] // Changed from unhide_thread_id
        let request = API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.hideProcess = session.dataTaskPublisher(for: request)
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        self.isHidden = false
                    case .failure(let error):
                        #if DEBUG
                        print("error unhiding comment: ", error)
                        #endif
                    }
                    self.cancelHideProcess()
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { _ in
                })
        }
    }
    
    func fetchCommentTreeByCommentId(start:Int = 0, count:Int = 20, size:Int = 50, refresh: Bool = false, containerWidth: CGFloat, leadPadding: CGFloat) {
        if self.loadingProcess != nil { // Consider also self.hasNextPage == false
            return
        }
        
        self.isLoadingNextPage = true
        
        let params = ["parent_comment_id": String(self.comment.id), "start": String(start), "count": String(count), "size": String(size)]
        guard let url = API.generateURL(resource: Resource.comments, endPoint: EndPoint.getCommentTreeByCommentId, params: params) else {
            #if DEBUG
            print("Error: Failed to generate URL for fetchCommentTreeByCommentId.")
            #endif
            self.isLoadingNextPage = false
            return
        }
        let request = API.generateRequest(url: url, method: .GET)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.loadingProcess = session.dataTaskPublisher(for: request)
                .map(\.data)
                .decode(type: CommentsResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break
                    case .failure(let error):
                        #if DEBUG
                        print("error fetching comment tree by comment id: ", error)
                        #endif
                    }
                    self.cancelLoadingProcess()
                    self.isLoadingNextPage = false
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] serializedComments in
                    guard let self = self else { return }
                    var levelArr = [Int]()
                    var levelStore = [Int: CommentDataStore]()
                    
                    var nextLevelArr = [Int]()
                    var nextLevelStore = [Int: CommentDataStore]()
                    
                    var levelCount = 0
                    var i = 0
                    var j = 0
                    
                    var x = 0 // level pointer
                    
                    var firstLevelArr = [Int]()
                    var firstLevelStore = [Int: CommentDataStore]()
                    
                    while i < serializedComments.commentsResponse.count {
                        while j < serializedComments.commentBreaksArr.count && serializedComments.commentBreaksArr[j] < i {
                            if levelCount == 0 {
                                firstLevelArr = nextLevelArr
                                firstLevelStore = nextLevelStore
                                levelArr = nextLevelArr
                                levelStore = nextLevelStore
                                nextLevelArr = []
                                nextLevelStore = [:]
                                levelCount += 1
                            } else {
                                x += 1
                                if x >= levelArr.count {
                                    levelArr = nextLevelArr
                                    levelStore = nextLevelStore
                                    nextLevelArr = []
                                    nextLevelStore = [:]
                                    x = 0
                                    levelCount += 1
                                }
                            }
                            j += 1
                        }
                        
                        let currentCommentResponse = serializedComments.commentsResponse[i]
                        let commentId = currentCommentResponse.id
                        nextLevelArr.append(commentId)
                        
                        var vote: Vote?
                        if currentCommentResponse.votes.count > 0 {
                            vote = currentCommentResponse.votes[0]
                        }
                        
                        let newCommentDataStore = CommentDataStore(ancestorThreadId: self.ancestorThreadId, gameId: self.gameId, comment: currentCommentResponse, vote: vote, author: currentCommentResponse.users[0], containerWidth: containerWidth - leadPadding * CGFloat(levelCount), hasNextPage: serializedComments.hasNextPage)
                        nextLevelStore[commentId] = newCommentDataStore
                        
                        if levelCount > 0 {
                             guard levelArr.indices.contains(x), let parentCommentDS = levelStore[levelArr[x]] else {
                                 #if DEBUG
                                 print("Error: Parent comment data store not found or index out of bounds in fetchCommentTreeByCommentId.")
                                 #endif
                                 i += 1
                                 continue
                             }
                             parentCommentDS.childCommentList.append(commentId)
                             parentCommentDS.childComments[commentId] = newCommentDataStore
                        }
                        i += 1
                    }
                    
                    if levelCount == 0 {
                        firstLevelArr = nextLevelArr
                        firstLevelStore = nextLevelStore
                    }
                    
                    for commentId in firstLevelArr {
                        if let store = firstLevelStore[commentId] {
                             self.childComments[commentId] = store
                        }
                    }
                    self.childCommentList.append(contentsOf: firstLevelArr)
                    self.hasNextPage = serializedComments.hasNextPage // Update hasNextPage based on response
                })
        }
    }
    
    func postChildComment(content: NSTextStorage, containerWidth: CGFloat) {
        guard self.submitCommentProcess == nil,
              let url = API.generateURL(resource: Resource.comments, endPoint: EndPoint.postCommentByParentCommentId, params: ["parent_comment_id": String(self.comment.id)])
        else {
            return
        }
        let json: [String: Any] = ["content_string": content.string, "content_attributes": ["attributes": TextViewHelper.parseTextStorageAttributesAsBitRep(content: content)]]
        let request = API.generateRequest(url: url, method: .POST, json: json)
        
        self.API.accessTokenRefreshHandler(request: request)
        
        refreshingRequestTaskGroup.notify(queue: .global()) {
            let session = self.API.generateSession()
            processingRequestsTaskGroup.enter()
            self.submitCommentProcess = session.dataTaskPublisher(for: request) // Assign to self.submitCommentProcess
                .map(\.data)
                .decode(type: NewCommentResponse.self, decoder: self.API.getJSONDecoder())
                .receive(on: RunLoop.main)
                .sink(receiveCompletion: { [weak self] completion in
                    guard let self = self else { return }
                    switch completion {
                    case .finished:
                        break // Handled in receiveValue
                    case .failure(let error):
                        #if DEBUG
                        print("error posting child comment: ", error)
                        #endif
                    }
                    self.isLoadingNextPage = false // Should this be here or related to submitCommentProcess?
                    self.cancelSubmitCommentProcess() // Cancel the process once done
                    processingRequestsTaskGroup.leave()
                }, receiveValue: { [weak self] tempNewCommentResponse in
                    guard let self = self else { return }
                    let tempChildComment = tempNewCommentResponse.commentResponse
                    let tempVote = tempNewCommentResponse.voteResponse
                    let user = tempNewCommentResponse.userResponse // Assuming userResponse is non-optional in NewCommentResponse
                    
                    let commentDataStore = CommentDataStore(ancestorThreadId: self.ancestorThreadId, gameId: self.gameId, comment: tempChildComment, vote: tempVote, author: user, containerWidth: containerWidth, hasNextPage: false)
                    
                    self.childComments[tempChildComment.id] = commentDataStore
                    
                    // Safely insert into childCommentList
                    self.childCommentList.insert(tempChildComment.id, at: 0) // Prepending to show newest first
                    
                    UIApplication.shared.endEditing()
                })
                // .store(in: &self.cancellableSet) // submitCommentProcess is now a class member, direct assignment is enough
        }
    }
}
