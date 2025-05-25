//
//  ThreadRow.swift
//  MetaGrab
//
//  Created by David Zeng on 2019-08-17.
//  Copyright © 2019 David Zeng. All rights reserved.
//

import SwiftUI

struct ThreadRow : View {
    @ObservedObject private var threadDataStore: ThreadDataStore
    
    private var turnBottomPopup: (Bool) -> Void
    private var toggleBottomBarState: (BottomBarState) -> Void
    private var togglePickedUser: (User) -> Void
    private var togglePickedThreadId: (Int, CGFloat) -> Void
    private var width: CGFloat
    private var height: CGFloat
    private var toggleImageModal: (ThreadDataStore?, Int) -> Void
    
    // private let formatter = RelativeDateTimeFormatter() // Not used

    // private let threadsFromBottomToGetReadyToLoadNextPage = 1 // Not used
    // private let threadsPerNewPageCount = 10 // Not used
    private let avatarWidth = UIFont.preferredFont(forTextStyle: .body).pointSize * 2
    private let avatarPadding: CGFloat = 10
    
    init(threadDataStore: ThreadDataStore, turnBottomPopup: @escaping (Bool) -> Void, toggleBottomBarState: @escaping (BottomBarState) -> Void, togglePickedUser: @escaping (User) -> Void, togglePickedThreadId: @escaping (Int, CGFloat) -> Void, width: CGFloat, height: CGFloat, toggleImageModal: @escaping (ThreadDataStore?, Int) -> Void) {
        self.threadDataStore = threadDataStore
        self.turnBottomPopup = turnBottomPopup
        self.toggleBottomBarState = toggleBottomBarState
        self.togglePickedUser = togglePickedUser
        self.togglePickedThreadId = togglePickedThreadId
        self.width = width
        self.height = height
        self.toggleImageModal = toggleImageModal
    }
    
    private func onClickUser() {
        // Assuming keychainService.getUserId() always returns a valid Int or handles its own errors.
        // If getUserId() can fail or return nil, that needs to be handled here or in KeyChainService.
        if let currentUserId = keychainService.getUserId(), self.threadDataStore.author.id == currentUserId {
            print("Cannot report self.")
            return
        }
        
        self.togglePickedUser(self.threadDataStore.author)
        self.toggleBottomBarState(.blockUser)
        self.turnBottomPopup(true)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: self.avatarPadding) {
                VStack(spacing: 0) {
                    if let loader = self.threadDataStore.authorProfileImageLoader {
                        if let image = loader.downloadedImage {
                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: avatarWidth, height: avatarWidth)
                                .clipShape(Circle())
                        } else {
                            Circle()
                                .fill(Color(.systemGray5))
                                .frame(width: avatarWidth, height: avatarWidth)
                                .onAppear() {
                                    loader.load()
                                }
                        }
                    } else {
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(Color.orange)
                            // .onAppear was here for loader, but loader is nil.
                    }
                }
                .animation(.easeIn) // Consider if animation is needed for placeholder changes
                
                VStack(alignment: .leading, spacing: 0) {
                    Button(action: {
                        self.onClickUser()
                    }) {
                        Text(self.threadDataStore.author.username)
                            .fontWeight(.medium)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Text("sent " + (self.threadDataStore.relativeDateString ?? "some time ago")) // Provide default
                        .font(.subheadline)
                        .foregroundColor(Color(.secondaryLabel))
                }
                Spacer()
            }
            .frame(width: self.width, height: self.avatarWidth, alignment: .leading)
            .padding(.bottom, 20)
            
            ZStack { // Used for NavigationLink overlay
                VStack(alignment: .leading, spacing: 0) {
                    if self.threadDataStore.thread.title.count > 0 {
                        Text(self.threadDataStore.thread.title)
                            .fontWeight(.medium)
                            .fixedSize(horizontal: false, vertical: true) // Allow text to wrap
                            .lineLimit(nil) // Ensure it can use multiple lines if needed
                            .frame(width: self.width, alignment: .leading) // Constrain width, let height be dynamic
                    }
                    
                    FancyPantsEditorView(existedTextStorage: self.$threadDataStore.textStorage, desiredHeight: self.$threadDataStore.desiredHeight,  newTextStorage: .constant(NSTextStorage(string: "")), isEditable: .constant(false), isFirstResponder: .constant(false), didBecomeFirstResponder: .constant(false), showFancyPantsEditorBar: .constant(false), isNewContent: false, isThread: true, threadId: self.threadDataStore.thread.id, isOmniBar: false, width: self.width, height: self.height) // Ensure width/height are appropriate
                        .frame(width: self.width, height: min(self.threadDataStore.desiredHeight, 200), alignment: .leading)
                }
                
                NavigationLink(destination: LazyView{ ThreadView(threadDataStore: self.threadDataStore)}) {
                    EmptyView()
                }
                .frame(width: 0, height: 0) // Make it take no space
                .opacity(0) // Make it invisible
                // .buttonStyle(PlainButtonStyle()) // Not needed for EmptyView
            }
            .padding(.bottom, 20)
            
            if self.threadDataStore.imageArr.count > 0 {
                HStack(spacing: 10) { // spacingBetweenImages
                    ForEach(self.threadDataStore.imageArr, id: \.self) { index in
                        VStack {
                            // Safely access imageLoaders and their downloadedImage
                            if let imageLoader = self.threadDataStore.imageLoaders[index] {
                                if let downloadedImage = imageLoader.downloadedImage {
                                    Button(action: {
                                        self.toggleImageModal(self.threadDataStore, index)
                                    }) {
                                        Image(uiImage: downloadedImage)
                                            .resizable()
                                            .frame(width: self.threadDataStore.imageDimensions[index].width, height: self.threadDataStore.imageDimensions[index].height)
                                            .aspectRatio(contentMode: .fit)
                                            .cornerRadius(5)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                } else {
                                    Button(action: {
                                        self.toggleImageModal(self.threadDataStore, index)
                                    }) {
                                        Rectangle()
                                            .fill(Color(.systemGray3))
                                            .frame(width: self.threadDataStore.imageDimensions[index].width, height: self.threadDataStore.imageDimensions[index].height)
                                            .aspectRatio(contentMode: .fit)
                                            .cornerRadius(5)
                                            .onAppear() {
                                                imageLoader.load()
                                        }
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            } else {
                                // Placeholder if imageLoader itself is missing for an index
                                Rectangle()
                                    .fill(Color.red.opacity(0.5)) // Error placeholder
                                    .frame(width: self.threadDataStore.imageDimensions.indices.contains(index) ? self.threadDataStore.imageDimensions[index].width : 50, 
                                           height: self.threadDataStore.imageDimensions.indices.contains(index) ? self.threadDataStore.imageDimensions[index].height : 50)
                                    .aspectRatio(contentMode: .fit)
                                    .cornerRadius(5)
                                    .overlay(Text("Error").foregroundColor(.white))
                            }
                        }
                        .animation(.easeIn(duration: 0.25))
                    }
                }
                .frame(width: self.width, height: self.threadDataStore.maxImageHeight, alignment: .leading)
                .padding(.bottom, 20)
            }
            
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: "bubble.right.fill")
                    Text(String(self.threadDataStore.thread.numSubtreeNodes))
                        .font(.body)
                        .bold()
                    Text("Comments")
                        .bold()
                }
                .frame(height: self.height * 0.025, alignment: .leading)
                
                HStack {
                    if self.threadDataStore.isHidden == true {
                        Button(action: {
                            self.threadDataStore.unhideThread(threadId: self.threadDataStore.thread.id)
                        }) {
                            Text("Unhide")
                                .bold()
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        Button(action: {
                            self.threadDataStore.hideThread(threadId: self.threadDataStore.thread.id)
                        }) {
                            Text("Hide")
                                .bold()
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                
                HStack {
                    Button(action: {
                        self.togglePickedThreadId(self.threadDataStore.thread.id, CGFloat(0))
                        self.toggleBottomBarState(.reportThread)
                        self.turnBottomPopup(true)
                    }) {
                        Text("Report")
                            .bold()
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                
                Spacer()
            }
            .foregroundColor(Color(.systemGray2))
            .frame(width: self.width, height: self.height * 0.025)
            .padding(.bottom, 10)
            
            EmojiBarThreadView(threadDataStore: self.threadDataStore, turnBottomPopup: { state in self.turnBottomPopup(state)}, toggleBottomBarState: {state in self.toggleBottomBarState(state)}, togglePickedUser: { pickedUser in self.togglePickedUser(pickedUser)}, togglePickedThreadId: { (pickedThreadId, futureContainerWidth) in self.togglePickedThreadId(pickedThreadId, futureContainerWidth) })
        }
        .padding(.vertical, 30)
        // Removed the explicit .frame(height: ...) modifier to allow SwiftUI to calculate height.
        // The width is still constrained.
        .frame(width: self.width, alignment: .center)
        .buttonStyle(PlainButtonStyle()) // Apply to VStack to affect all buttons within if desired, or individually
    }
}
