//
//  UserDataStore.swift
//  MetaGrab
//
//  Created by David Zeng on 2019-08-17.
//  Copyright © 2019 David Zeng. All rights reserved.
//

import Foundation
import SwiftUI
import Combine
import Cloudinary

struct KeyChainService {
    func getUserName() -> String? {
        guard let usernameData = KeyChain.load(key: "metagrab.username") else { return nil }
        return String(data: usernameData, encoding: .utf8)
    }
    
    func getPassword() -> String? {
        guard let passwordData = KeyChain.load(key: "metagrab.password") else { return nil }
        return String(data: passwordData, encoding: .utf8)
    }
    
    func getAccessToken() -> String? {
        guard let tokenAccessData = KeyChain.load(key: "metagrab.tokenaccess") else { return nil }
        return String(data: tokenAccessData, encoding: .utf8)
    }
    
    func getRefreshToken() -> String? {
        guard let tokenRefreshData = KeyChain.load(key: "metagrab.tokenrefresh") else { return nil }
        return String(data: tokenRefreshData, encoding: .utf8)
    }
    
    func getUserId() -> Int? {
        guard let userIdData = KeyChain.load(key: "metagrab.userid"),
              let userIdString = String(data: userIdData, encoding: .utf8) else { return nil }
        return Int(userIdString)
    }
    
    func getAccessExpDateEpoch() -> Int? {
        guard let accessExpData = KeyChain.load(key: "metagrab.accessExpDateEpoch"),
              let accessExpString = String(data: accessExpData, encoding: .utf8) else { return nil }
        return Int(accessExpString)
    }
    
    func getRefreshExpDateEpoch() -> Int? {
        guard let refreshExpData = KeyChain.load(key: "metagrab.refreshExpDateEpoch"),
              let refreshExpString = String(data: refreshExpData, encoding: .utf8) else { return nil }
        return Int(refreshExpString)
    }
    
    func getEmail() -> String? {
        guard let emailData = KeyChain.load(key: "metagrab.email") else { return nil }
        return String(data: emailData, encoding: .utf8)
    }
}

// Consider making MyUserImage a struct if it doesn't need class semantics (e.g., identity)
// And potentially make its properties non-optional if they are always expected to exist once created.
final class MyUserImage {
    var profileImageUrl: String
    var profileImageWidth: String
    var profileImageHeight: String
    
    init(profileImageUrl: String, profileImageWidth: String, profileImageHeight: String) {
        self.profileImageUrl = profileImageUrl
        self.profileImageWidth = profileImageWidth
        self.profileImageHeight = profileImageHeight
    }
}

// Global variable 'myUserImage' is problematic for state management and testability.
// It should ideally be a property of UserDataStore or managed through a dependency injection system.
var myUserImage: MyUserImage?

final class UserDataStore: ObservableObject {
    
    var profileImageLoader: ImageLoader?
    var profileImageLoaderSub: AnyCancellable?
    
    @Published private(set) var isAuthenticated: Bool = false
    @Environment(\.imageCache) private var cache: ImageCache // This will only work if UserDataStore is used in a View's environment.
    @Published private(set) var isLoadingPicture: Bool = false
    
    @Published var loginError: String? = nil
    
    private let API = APIClient()
    private(set) var isAutologinEnabled = true
    
    private var loginProcess: AnyCancellable?
    private var updateProfileImageProcess: AnyCancellable?
    
    deinit {
        cancelLoginProcess() // Added missing cancel
        cancelUpdateProfileImageProcess()
        profileImageLoaderSub?.cancel() // Ensure subscription is cancelled
    }
    
    func logout() {
        self.isAutologinEnabled = false
        myUserImage = nil // Clear global user image on logout
        
        // Clear relevant keychain items
        _ = KeyChain.delete(key: "metagrab.tokenaccess")
        _ = KeyChain.delete(key: "metagrab.tokenrefresh")
        _ = KeyChain.delete(key: "metagrab.userid")
        _ = KeyChain.delete(key: "metagrab.accessExpDateEpoch")
        _ = KeyChain.delete(key: "metagrab.refreshExpDateEpoch")
        // Note: username, password, email, and hasLoggedInBefore are kept for potential auto-login convenience.

        withAnimation(.easeIn) {
            self.isAuthenticated = false
        }
        
        self.profileImageLoader?.cancelProcess() // Cancel any ongoing image load
        self.profileImageLoader = nil
        self.profileImageLoaderSub?.cancel()
        self.profileImageLoaderSub = nil
        
        self.cancelLoginProcess()
        self.cancelUpdateProfileImageProcess()
    }
    
    func autologin() {
        if self.isAutologinEnabled == true {
            // Check if essential tokens exist, not just 'hasLoggedInBefore'
            if KeyChain.load(key: "metagrab.hasLoggedInBefore") != nil,
               keychainService.getAccessToken() != nil, // Check if token exists
               keychainService.getRefreshToken() != nil {
                login()
            } else {
                // If tokens are missing, treat as not logged in.
                self.isAutologinEnabled = false 
                self.isAuthenticated = false
            }
        }
    }
    
    func cancelLoginProcess() {
        self.loginProcess?.cancel()
        self.loginProcess = nil
    }
    
    func cancelUpdateProfileImageProcess() {
        self.updateProfileImageProcess?.cancel()
        self.updateProfileImageProcess = nil
    }
    
    enum HTTPError: LocalizedError {
        case statusCode
        // Add other potential errors like invalidURL, noData, decodingError etc.
        case invalidURL
        case noData
        case requestFailed(Error)
        case decodingError(Error)
    }

    func login(taskGroup: DispatchGroup? = nil, username: String? = nil, password: String? = nil) {
        if loginProcess != nil {
            return
        }
        
        taskGroup?.enter() // Enter task group if provided

        guard let loginUrl = API.generateURL(resource: Resource.api, endPoint: EndPoint.acquireToken) else {
            #if DEBUG
            print("Login failed: Could not generate login URL.")
            #endif
            self.loginError = "Login failed: Internal server error (URL generation)."
            taskGroup?.leave()
            return
        }
        
        let effectiveUsername: String
        if let providedUsername = username {
            effectiveUsername = providedUsername
        } else if let storedUsername = keychainService.getUserName() {
            effectiveUsername = storedUsername
        } else {
            #if DEBUG
            print("Login failed: Username not available.")
            #endif
            self.loginError = "Login failed: Username not found."
            taskGroup?.leave()
            return
        }
        
        let effectivePassword: String
        if let providedPassword = password {
            effectivePassword = providedPassword
        } else if let storedPassword = keychainService.getPassword() {
            effectivePassword = storedPassword
        } else {
            #if DEBUG
            print("Login failed: Password not available.")
            #endif
            self.loginError = "Login failed: Password not found."
            taskGroup?.leave()
            return
        }
        
        let request = API.generateRequest(url: loginUrl, method: .POST, json: nil, bodyData: "username=\(effectiveUsername)&password=\(effectivePassword)")
        
        self.loginProcess = URLSession.shared.dataTaskPublisher(for: request)
            .mapError { error -> UserDataStore.HTTPError in // Explicitly map to your HTTPError
                return .requestFailed(error)
            }
            .tryMap { output in // tryMap to handle potential empty data or response issues
                guard let httpResponse = output.response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                     // You might want to parse specific error messages from the server here if available
                    throw HTTPError.statusCode 
                }
                return output.data
            }
            .decode(type: Token.self, decoder: self.API.getJSONDecoder())
            .mapError { error -> UserDataStore.HTTPError in // Map decoding error
                if error is DecodingError {
                    return .decodingError(error)
                }
                return error as? UserDataStore.HTTPError ?? .requestFailed(error) // Keep existing HTTPError or wrap
            }
            .receive(on: RunLoop.main)
            .sink(receiveCompletion: { [weak self] completion in
                guard let self = self else { taskGroup?.leave(); return }
                switch completion {
                case .finished:
                    // Handled in receiveValue if successful
                    break
                case .failure(let error):
                    self.isAutologinEnabled = false // Disable auto-login on any failure
                    self.isAuthenticated = false // Ensure not authenticated on failure
                    #if DEBUG
                    print("Login failed: \(error.localizedDescription)")
                    #endif
                    // Provide more specific error messages based on HTTPError type
                    switch error {
                    case .statusCode:
                        self.loginError = "Login failed: Invalid credentials or server error."
                    case .decodingError:
                         self.loginError = "Login failed: Could not process server response."
                    default:
                        self.loginError = "Login failed: An unexpected error occurred."
                    }
                }
                self.cancelLoginProcess() // Ensure process is cancelled
                taskGroup?.leave()
            }, receiveValue: { [weak self] token in
                guard let self = self else { return }
                self.loginError = nil
                self.isAuthenticated = true
                
                // Safely save data to keychain
                if let trueData = "true".data(using: .utf8) { _ = KeyChain.save(key: "metagrab.hasLoggedInBefore", data: trueData) }
                if let usernameData = effectiveUsername.data(using: .utf8) { _ = KeyChain.save(key: "metagrab.username", data: usernameData) }
                if let passwordData = effectivePassword.data(using: .utf8) { _ = KeyChain.save(key: "metagrab.password", data: passwordData) }
                if let accessTokenData = token.access.data(using: .utf8) { _ = KeyChain.save(key: "metagrab.tokenaccess", data: accessTokenData) }
                if let refreshTokenData = token.refresh.data(using: .utf8) { _ = KeyChain.save(key: "metagrab.tokenrefresh", data: refreshTokenData) }
                if let userIdData = String(token.userId).data(using: .utf8) { _ = KeyChain.save(key: "metagrab.userid", data: userIdData) }
                if let accessExpData = String(token.accessExpDateEpoch).data(using: .utf8) { _ = KeyChain.save(key: "metagrab.accessExpDateEpoch", data: accessExpData) }
                if let refreshExpData = String(token.refreshExpDateEpoch).data(using: .utf8) { _ = KeyChain.save(key: "metagrab.refreshExpDateEpoch", data: refreshExpData) }
                if let emailData = token.email.data(using: .utf8) { _ = KeyChain.save(key: "metagrab.email", data: emailData) }
                
                myUserImage = MyUserImage(profileImageUrl: token.profileImageUrl, profileImageWidth: token.profileImageWidth, profileImageHeight: token.profileImageHeight)
                
                if !token.profileImageUrl.isEmpty, let userImage = myUserImage {
                    self.profileImageLoader = ImageLoader(url: userImage.profileImageUrl, cache: self.cache, whereIsThisFrom: "profile image loader", loadManually: true)
                    self.profileImageLoaderSub = self.profileImageLoader?.objectWillChange.receive(on: DispatchQueue.main).sink(receiveValue: {[weak self] _ in self?.objectWillChange.send() })
                    self.profileImageLoader?.load() // Explicitly load after setup
                }
                
                #if DEBUG
                print("Saved to keychain credentials and user image updated.")
                #endif
            })
    }
    
    func register(username: String, password: String, email: String) {
        guard let registerUrl = API.generateURL(resource: Resource.users, endPoint: EndPoint.empty) else {
             #if DEBUG
            print("Registration failed: Could not generate registration URL.")
            #endif
            // Optionally set an error message for the UI here
            return
        }
        let request = API.generateRequest(url: registerUrl, method: .POST, bodyData: "username=\(username)&password=\(password)&email=\(email)")
        
        // Using a separate cancellable for registration if needed, or manage with loginProcess if sequential
        URLSession.shared.dataTask(with: request) { [weak self] (data, response, error) in
            guard let self = self else { return }
            if let error = error {
                #if DEBUG
                print("Registration request error: \(error.localizedDescription)")
                #endif
                // Handle UI update for error on main thread
                DispatchQueue.main.async { self.loginError = "Registration failed." }
                return
            }
            
            // Basic check for data, more robust validation might be needed
            if let data = data, String(data: data, encoding: .utf8) != nil {
                DispatchQueue.main.async {
                    self.login(username: username, password: password)
                }
            } else {
                 #if DEBUG
                print("Registration response data was nil or not a valid string.")
                #endif
                DispatchQueue.main.async { self.loginError = "Registration failed: Invalid server response." }
            }
        }.resume()
    }
    
    func uploadProfilePicture(data: Data) {
        if self.updateProfileImageProcess != nil {
            #if DEBUG
            print("Image uploading already in process")
            #endif
            return
        }
        
        self.isLoadingPicture = true
        let cloudinary = CLDCloudinary(configuration: CLDConfiguration(cloudName: "dzengcdn", apiKey: "348513889264333", secure: true))
        let taskGroup = DispatchGroup() // taskGroup for Cloudinary upload
        var uploadedImageUrl: String?
        var uploadedProfileImageWidth: String?
        var uploadedProfileImageHeight: String?

        taskGroup.enter()
        let preprocessChain = CLDImagePreprocessChain()
            .addStep(CLDPreprocessHelpers.limit(width: 300, height: 300))
            .addStep(CLDPreprocessHelpers.dimensionsValidator(minWidth: 100, maxWidth: 800, minHeight: 100, maxHeight: 800))
        _ = cloudinary.createUploader().upload(data: data, uploadPreset: "cyr1nlwn", preprocessChain: preprocessChain)
            .response({ [weak self] response, error in
                defer { taskGroup.leave() }
                guard let self = self else { return }

                if let error = error {
                    #if DEBUG
                    print("Cloudinary upload error: \(error.localizedDescription)")
                    #endif
                    DispatchQueue.main.async { self.isLoadingPicture = false }
                    return
                }
                
                if let resp = response, let sUrl = resp.secureUrl, let w = resp.width, let h = resp.height {
                    uploadedImageUrl = sUrl
                    uploadedProfileImageWidth = String(w)
                    uploadedProfileImageHeight = String(h)
                } else {
                    #if DEBUG
                    print("Cloudinary response missing required fields.")
                    #endif
                    DispatchQueue.main.async { self.isLoadingPicture = false }
                }
            })
        
        taskGroup.notify(queue: DispatchQueue.global()) { [weak self] in
            guard let self = self, let userId = keychainService.getUserId(),
                  let finalImageUrl = uploadedImageUrl,
                  let finalImageWidth = uploadedProfileImageWidth,
                  let finalImageHeight = uploadedProfileImageHeight else {
                DispatchQueue.main.async { self?.isLoadingPicture = false }
                #if DEBUG
                print("User ID or Cloudinary response details missing for profile picture update.")
                #endif
                return
            }

            let params = ["user_id": String(userId)]
            let json: [String: Any] = ["profile_image_url": finalImageUrl, "profile_image_width": finalImageWidth, "profile_image_height": finalImageHeight]
            
            guard let url = self.API.generateURL(resource: Resource.usersProfile, endPoint: EndPoint.uploadProfileImage, params: params) else {
                #if DEBUG
                print("Failed to generate URL for profile image upload.")
                #endif
                DispatchQueue.main.async { self.isLoadingPicture = false }
                return
            }
            let request = self.API.generateRequest(url: url, method: .POST, json: json)
            
            self.API.accessTokenRefreshHandler(request: request) // Ensure token is fresh
            
            refreshingRequestTaskGroup.notify(queue: .global()) { // Wait for potential token refresh
                let session = self.API.generateSession()
                processingRequestsTaskGroup.enter()
                self.updateProfileImageProcess = session.dataTaskPublisher(for: request)
                    .receive(on: RunLoop.main)
                    .sink(receiveCompletion: { [weak self] completion in
                        guard let self = self else { processingRequestsTaskGroup.leave(); return }
                        switch completion {
                        case .finished:
                            // Success, myUserImage and profileImageLoader updated in receiveValue
                            break
                        case .failure(let error):
                            #if DEBUG
                            print("Failed to update profile image on server: \(error.localizedDescription)")
                            #endif
                        }
                        self.isLoadingPicture = false
                        self.cancelUpdateProfileImageProcess()
                        processingRequestsTaskGroup.leave()
                    }, receiveValue: { [weak self] _ in // Assuming successful response means it's updated
                        guard let self = self else { return }
                        myUserImage = MyUserImage(profileImageUrl: finalImageUrl, profileImageWidth: finalImageWidth, profileImageHeight: finalImageHeight)
                        
                        self.profileImageLoader?.cancelProcess() // Cancel old loader if any
                        self.profileImageLoader = ImageLoader(url: finalImageUrl, cache: self.cache, whereIsThisFrom: "profile image loader reupload", loadManually: false) // Will load automatically
                        self.profileImageLoaderSub?.cancel() // Cancel old subscription
                        self.profileImageLoaderSub = self.profileImageLoader?.objectWillChange.receive(on: DispatchQueue.main).sink(receiveValue: {[weak self] _ in self?.objectWillChange.send() })
                    })
            }
        }
    }
}

// Helper extension for KeyChain to include delete, useful for logout
extension KeyChain {
    class func delete(key: String) -> OSStatus {
        let query = [
            kSecClass as String       : kSecClassGenericPassword as String,
            kSecAttrAccount as String : key
        ] as [String : Any]
        return SecItemDelete(query as CFDictionary)
    }
}
