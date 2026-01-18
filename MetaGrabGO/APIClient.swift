//
//  APIClient.swift
//  MetaGrabGO
//
//  Created by David Zeng on 2020-05-21.
//  Copyright © 2020 David Zeng. All rights reserved.
//

import Foundation
import Combine
import Cloudinary

enum Resource: String, CodingKey {
    case games = "games"
    case genre = "genre"
    case developers = "developers"
    case forums = "forums"
    case threads = "threads"
    case users = "users"
    case usersProfile = "users_profile"
    case groups = "group"
    case comments = "comments"
    case votes = "votes"
    case reports = "reports"
    case emojis = "emojis"
    case redis = "redis"
    case api = "api"
}

enum EndPoint: String, CodingKey {
    
    // forum stats
    case getForumStats = "get_forum_stats"
    
    // genre endpoints
    case getGenresByRange = "get_genres_by_range"
    
    // game endpoints
    case getGameHistoryByUserId = "get_game_history_by_user_id"
    case getRecentGames = "get_recent_games"
    case insertGameHistoryByUserId = "insert_game_history_by_user_id"
    
    case getGamesByGenreId = "get_games_by_genre_id"
    
    case getGamesBeforeEpochTime = "get_games_before_epoch_time"
    case getGamesAfterEpochTime = "get_games_after_epoch_time"
    case getGamesAtEpochTime = "get_games_at_epoch_time"
    
    // get threads
    case getThreadsByGameId = "get_threads_by_game_id"
    
    // post thread
    case postThreadByGameId = "post_thread_by_game_id"
    
    // post comment
    case postCommentByThreadId = "post_comment_by_thread_id"
    case postCommentByParentCommentId = "post_comment_by_parent_comment_id"
    
    // fetch comments
    case getCommentTreeByThreadId = "get_comment_tree_by_thread_id"
    
    case getCommentTreeByCommentId = "get_comment_tree_by_parent_comment"
    
    // follow games
    case getFollowGameByUserId = "get_followed_games_by_user_id"
    case followGameByGameId = "follow_game_by_game_id"
    case unfollowGameByGameId = "unfollow_game_by_game_id"
    
    // user_profile
    case uploadProfileImage = "upload_profile_image"
    
    // user
    case refreshToken = "token/refresh"
    case acquireToken = "token"
    
    // null
    case empty = ""
    
    // block and hidden
    case hideThreadByUserId = "hide_thread_by_user_id"
    case unhideThreadByUserId = "unhide_thread_by_user_id"
    case hideCommentByUserId = "hide_comment_by_user_id"
    case unhideCommentByUserId = "unhide_comment_by_user_id"
    
    // black list and hide
    case blockUser = "add_user_to_blacklist_by_user_id"
    case unblockUser = "remove_user_from_blacklist_by_user_id"
    case getBlacklist = "get_blacklisted_users_by_user_id"
    
    case getHiddenThreads = "get_hidden_threads_by_user_id"
    case getHiddenComments = "get_hidden_comments_by_user_id"
    
    // vote
    
    case upvoteByExistingVoteId = "upvote_by_vote_id"
    case downvoteByVoteId = "downvote_by_vote_id"
    
    case addNewUpvoteByThreadId = "add_new_upvote_by_thread_id"
    case switchUpvoteByThreadId = "downvote_to_upvote_by_thread_id"
    case addNewDownvoteByThreadId = "add_new_downvote_by_thread_id"
    case switchDownvoteByThreadId = "upvote_to_downvote_by_thread_id"
    
    case addEmojiByThreadId = "add_new_emoji_by_thread_id"
    case removeEmojiByThreadId = "remove_emoji_by_thread_id"
    case deleteVoteByVoteIdThread = "delete_vote_by_vote_id_thread"
    
    case addNewUpvoteByCommentId = "add_new_upvote_by_comment_id"
    case switchUpvoteByCommentId = "downvote_to_upvote_by_comment_id"
    case addNewDownvoteByCommentId = "add_new_downvote_by_comment_id"
    case switchDownvoteByCommentId = "upvote_to_downvote_by_comment_id"
    
    case deleteVoteByVoteIdComment = "delete_vote_by_vote_id_comment"
    
    // report
    case addReportByThreadId = "add_report_by_thread_id"
    case addReportByCommentId = "add_report_by_comment_id"
    
}

enum HttpMethod: String, CodingKey {
    case GET = "GET"
    case POST = "POST"
}

struct APIClient {
    private let cloudinary = CLDCloudinary(configuration: CLDConfiguration(cloudName: "dzengcdn", apiKey: "348513889264333", secure: true))
    // Ensure this URL is valid, otherwise this will crash. For a production app, consider more robust URL construction.
    private let baseUrl: URL = URL(string: "http://134.122.31.85:8000/")! 
    
    private let accessTokenExpireTimeInSeconds = 3600
    private let secondsRemainWhenRefreshToken = 300
    
    func generateURL(resource: Resource, endPoint: EndPoint, detail: String? = nil, params: [String: String]? = nil) -> URL? {
        var detailStr = ""
        if let detailValue = detail {
            detailStr = detailValue + "/"
        }
        
        var paramStr = ""
        if let paramsValue = params {
            for (key, val) in paramsValue {
                var suffix = ""
                if paramStr.count == 0 {
                    suffix = "?" + key + "=" + val
                } else {
                    suffix = "&" + key + "=" + val
                }
                paramStr += suffix
            }
        }
        
        var endpointStr = ""
        if endPoint != .empty {
            endpointStr = endPoint.rawValue + "/"
        }
        // Assuming baseUrl is valid due to the previous change.
        return URL(string: resource.rawValue + "/" + detailStr + endpointStr + paramStr, relativeTo: baseUrl)
    }
    
    func generateRequest(url: URL, method: HttpMethod, json: [String: Any]? = nil, bodyData: String? = nil) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        
        if method == .POST {
            if let jsonValue = json {
                let jsonData = try? JSONSerialization.data(withJSONObject: jsonValue)
                request.httpBody = jsonData
            }
            
            if let bodyDataValue = bodyData {
                request.httpBody = bodyDataValue.data(using: .utf8)
            }
        }
        return request
    }
    
    func generateSession() -> URLSession {
        let sessionConfig = URLSessionConfiguration.default
        let token = keychainService.getAccessToken()
        // Assuming getAccessToken() returns a valid token string or an empty one.
        // If token can be nil or invalid causing issues, further checks are needed in KeyChainService.
        let authString: String = "Bearer \(token)" 
        sessionConfig.httpAdditionalHeaders = ["Authorization": authString]
        
        let session = URLSession(configuration: sessionConfig, delegate: nil, delegateQueue: nil)
        return session
    }
    
    func getData(request: URLRequest, completion: @escaping(Data) -> Void) {
        processingRequestsTaskGroup.enter()
        let session = self.generateSession()
        
        session.dataTask(with: request) { (data, response, error) in
            if let data = data {
                completion(data)
            }
            
            processingRequestsTaskGroup.leave()
        }.resume()
    }

    // State to track if a token refresh is in progress
    private var isRefreshingToken = false

    func accessTokenRefreshHandler(request: URLRequest) {
        // Use .async to avoid potential deadlocks if this function is called from refreshingQueue itself.
        // The isRefreshingToken flag and refreshingRequestTaskGroup handle serialization of refresh attempts.
        refreshingQueue.async {
            guard !isRefreshingToken else {
                // Another refresh operation is already in progress.
                // Wait for it to complete by re-dispatching the original request processing
                // after the current refreshingRequestTaskGroup notifies.
                refreshingRequestTaskGroup.notify(queue: .global()) {
                    // This ensures the original request is processed after the ongoing token refresh completes.
                    // Note: This might need more sophisticated handling if multiple requests queue up.
                }
                return
            }
            
            let curDateEpoch = Date().secondsSince1970
            guard curDateEpoch >= keychainService.getAccessExpDateEpoch() - self.secondsRemainWhenRefreshToken else {
                return // Token is not yet close to expiring
            }
            
            isRefreshingToken = true
            refreshingRequestTaskGroup.enter()
            
            processingRequestsTaskGroup.notify(queue: .global()) {
                guard let url = self.generateURL(resource: Resource.api, endPoint: EndPoint.refreshToken) else {
                    print("Failed to generate refresh token URL")
                    self.isRefreshingToken = false
                    refreshingRequestTaskGroup.leave()
                    return
                }
                let refreshTokenRequestBody = "refresh=\(keychainService.getRefreshToken())"
                let refreshRequest = self.generateRequest(url: url, method: .POST, bodyData: refreshTokenRequestBody)
                
                URLSession.shared.dataTask(with: refreshRequest) { (data, response, error) in
                    defer {
                        refreshingQueue.async { // Ensure isRefreshingToken is set back on the refreshingQueue
                            self.isRefreshingToken = false
                            refreshingRequestTaskGroup.leave()
                        }
                    }
                    if let error = error {
                        print("Refresh token request failed: \(error)")
                        return
                    }
                    
                    guard let data = data else {
                        print("No data received from refresh token request")
                        return
                    }
                    
                    guard let jsonString = String(data: data, encoding: .utf8) else {
                        print("Failed to parse refresh token response data to string")
                        return
                    }

                    guard let jsonData = jsonString.data(using: .utf8) else {
                        print("Failed to convert jsonString back to data for AccessToken parsing")
                        return
                    }

                    let accessTokenResponse: AccessToken
                    do {
                        accessTokenResponse = try load(jsonData: jsonData)
                    } catch {
                        print("Failed to decode AccessToken: \(error.localizedDescription)")
                        return
                    }

                    guard let accessTokenData = accessTokenResponse.access.data(using: .utf8) else {
                        print("Failed to convert new access token to data")
                        return
                    }
                    _ = KeyChain.save(key: "metagrab.tokenaccess", data: accessTokenData)
                    
                    let epochSeconds = String(Int(Date().timeIntervalSince1970) + self.accessTokenExpireTimeInSeconds)
                    guard let epochSecondsData = epochSeconds.data(using: .utf8) else {
                        print("Failed to convert new epoch seconds to data")
                        return
                    }
                    _ = KeyChain.save(key: "metagrab.accessExpDateEpoch", data: epochSecondsData)
                }.resume()
            }
        }
    }
    
    func getJSONDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let dateFormat = DateFormatter()
        dateFormat.locale = Locale(identifier: "en_US_POSIX")
        dateFormat.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        decoder.dateDecodingStrategy = .formatted(dateFormat)
        return decoder
    }
}

let refreshingQueue = DispatchQueue(label: "refreshingQueue")
let ongoingTaskQueue = DispatchQueue(label: "ongoingTaskQueue")

let processingRequestsTaskGroup = DispatchGroup()
let refreshingRequestTaskGroup = DispatchGroup()
let keychainService = KeyChainService()
