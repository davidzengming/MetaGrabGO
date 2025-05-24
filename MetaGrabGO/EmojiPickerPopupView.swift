//
//  EmojiModalView.swift
//  MetaGrab
//
//  Created by David Zeng on 2020-03-30.
//  Copyright © 2020 David Zeng. All rights reserved.
//

import SwiftUI

struct EmojiPickerPopupView: View {
    @ObservedObject var forumDataStore: ForumDataStore
    
    @Binding var pickedThreadId: Int
    
    var turnBottomPopup: (Bool) -> Void
    var toggleBottomBarState: (BottomBarState) -> Void
    var togglePickedUser: (User) -> Void
    var togglePickedThreadId: (Int, CGFloat) -> Void
    
    private func dismissView() {
        self.togglePickedThreadId(-1, CGFloat(0))
        self.toggleBottomBarState(.inActive)
        self.turnBottomPopup(false)
    }
    
    private func addEmoji(emojiId: Int) {
        guard let threadDataStore = self.forumDataStore.threadDataStores[self.pickedThreadId] else {
            // If the threadDataStore for pickedThreadId doesn't exist, we can't proceed.
            print("Error: ThreadDataStore not found for pickedThreadId: \(self.pickedThreadId)")
            self.dismissView()
            return
        }

        switch emojiId {
        case 0: // Upvote
            if let vote = threadDataStore.vote {
                switch vote.direction {
                case 1:
                    break // Already upvoted
                case 0:
                    threadDataStore.upvoteByExistingVoteId()
                case -1:
                    threadDataStore.switchUpvote()
                default:
                    print("Invalid vote direction.")
                }
            } else {
                threadDataStore.addNewUpvote()
            }
        case 1: // Downvote
            if let vote = threadDataStore.vote {
                switch vote.direction {
                case -1:
                    break // Already downvoted
                case 0:
                    threadDataStore.downvoteByExistingVoteId()
                case 1:
                    threadDataStore.switchDownvote()
                default:
                    print("Invalid vote direction.")
                }
            } else {
                threadDataStore.addNewDownvote()
            }
        default: // Other emojis
            if threadDataStore.emojis.didReactToEmoji[emojiId] == true { // Assuming true if key exists and is true
                // Potentially remove, but current logic is to break if already reacted
                break
            }
            
            let rowCount = threadDataStore.emojis.emojiArr.count
            // Ensure emojiArr is not empty before accessing last element
            guard !threadDataStore.emojis.emojiArr.isEmpty, let lastRow = threadDataStore.emojis.emojiArr.last else {
                print("Error: Emoji array is empty.")
                self.dismissView()
                return
            }
            let colCount = lastRow.count
            
            if rowCount == 2 && colCount >= 3 && threadDataStore.emojis.emojiCount[emojiId] == nil {
                // Ensure emojiArr[0] exists before accessing
                guard threadDataStore.emojis.emojiArr.indices.contains(0) else {
                     print("Error: Emoji array first row is missing for count check.")
                     self.dismissView()
                     return
                }
                let firstRowInEmojiArr = threadDataStore.emojis.emojiArr[0]

                let hasUpvote = firstRowInEmojiArr.indices.contains(0) && firstRowInEmojiArr[0] == 0
                let hasDownvote = (firstRowInEmojiArr.indices.contains(0) && firstRowInEmojiArr[0] == 1) || (firstRowInEmojiArr.indices.contains(1) && firstRowInEmojiArr[1] == 1)
                
                if !hasUpvote && !hasDownvote && (emojiId != 0 && emojiId != 1) {
                    // print("Too many emojis, don't have both upvote or downvotes need 2 spots for them.")
                    self.dismissView() // Dismiss as the action cannot be completed
                    return
                } else if colCount == threadDataStore.emojis.maxEmojiCountPerRow && ((!hasUpvote && emojiId != 0) || (!hasDownvote  && emojiId != 1)) {
                    // print("Too many emojis, don't have upvote or downvote and needs 1 spot for it.")
                    self.dismissView() // Dismiss as the action cannot be completed
                    return
                }
            }
            threadDataStore.addEmojiByThreadId(emojiId: emojiId)
        }
        
        self.dismissView()
    }
    
    var body: some View {
        GeometryReader { a in
            VStack {
                HStack(alignment: .center) {
                    Image(systemName: "multiply")
                        .resizable()
                        .frame(width: a.size.height * 0.1, height: a.size.height * 0.1)
                        .foregroundColor(.white)
                        .onTapGesture {
                            self.dismissView()
                    }
                    Spacer()
                }
                .frame(width: a.size.width * 0.95, height: a.size.height * 0.1, alignment: .leading)
                .padding(.horizontal, a.size.width * 0.05)
                .padding(.vertical, a.size.height * 0.1)
                
                VStack(spacing: 0){
                    ScrollView(.vertical) {
                        HStack(spacing: 0) {
                            ForEach(appWideAssets.emojiArray, id: \.self) { emojiId in
                                // Safely unwrap emoji image
                                if let emojiUIImage = appWideAssets.emojis[emojiId], let actualImage = emojiUIImage {
                                    Image(uiImage: actualImage)
                                        .resizable()
                                        .frame(width: 25, height: 25)
                                        .padding(.horizontal, 3)
                                        .onTapGesture {
                                            self.addEmoji(emojiId: emojiId)
                                    }
                                } else {
                                    Image(systemName: "questionmark.circle") // Placeholder
                                        .resizable()
                                        .frame(width: 25, height: 25)
                                        .padding(.horizontal, 3)
                                        .onTapGesture {
                                            // Optionally handle tap on placeholder, or disable it
                                            print("Attempted to use a missing emoji: ID \(emojiId)")
                                        }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
    }
}

struct EmojiPickerPopupViewThreadVer: View {
    @ObservedObject var threadDataStore: ThreadDataStore
    
    @Binding var pickedThreadId: Int // Although present, not directly used by `addEmoji` in this version
    var turnBottomPopup: (Bool) -> Void
    var toggleBottomBarState: (BottomBarState) -> Void
    var togglePickedUser: (User) -> Void
    var togglePickedThreadId: (Int, CGFloat) -> Void
    var togglePickedCommentId: (CommentDataStore?, CGFloat) -> Void
    
    func dismissView() {
        self.togglePickedThreadId(-1, CGFloat(0))
        self.togglePickedCommentId(nil, CGFloat(0))
        self.toggleBottomBarState(.inActive)
        self.turnBottomPopup(false)
    }
    
    func addEmoji(emojiId: Int) {
        // This version directly uses self.threadDataStore passed in
        let taskGroup = DispatchGroup() // taskGroup is initialized but not used for its notification features here.
        
        switch emojiId {
        case 0: // Upvote
            if let vote = self.threadDataStore.vote {
                switch vote.direction {
                case 1:
                    break
                case 0:
                    self.threadDataStore.upvoteByExistingVoteId()
                case -1:
                    self.threadDataStore.switchUpvote()
                default:
                    print("Invalid vote direction.")
                }
            } else {
                self.threadDataStore.addNewUpvote()
            }
        case 1: // Downvote
            if let vote = self.threadDataStore.vote {
                switch vote.direction {
                case -1:
                    break // Corrected: was return, should be break to allow dismissView
                case 0:
                    self.threadDataStore.downvoteByExistingVoteId()
                case 1:
                    self.threadDataStore.switchDownvote()
                default:
                    print("Invalid vote direction.")
                }
            } else {
                self.threadDataStore.addNewDownvote()
            }
        default: // Other emojis
            if self.threadDataStore.emojis.didReactToEmoji[emojiId] == true { // Assuming true if key exists and is true
                break
            }
            
            let rowCount = self.threadDataStore.emojis.emojiArr.count
            guard !self.threadDataStore.emojis.emojiArr.isEmpty, let lastRow = self.threadDataStore.emojis.emojiArr.last else {
                print("Error: Emoji array is empty.")
                self.dismissView()
                return
            }
            let colCount = lastRow.count
            
            if rowCount == 2 && colCount >= 3 && self.threadDataStore.emojis.emojiCount[emojiId] == nil {
                 guard self.threadDataStore.emojis.emojiArr.indices.contains(0) else {
                     print("Error: Emoji array first row is missing for count check.")
                     self.dismissView()
                     return
                }
                let firstRowInEmojiArr = self.threadDataStore.emojis.emojiArr[0]

                let hasUpvote = firstRowInEmojiArr.indices.contains(0) && firstRowInEmojiArr[0] == 0
                let hasDownvote = (firstRowInEmojiArr.indices.contains(0) && firstRowInEmojiArr[0] == 1) || (firstRowInEmojiArr.indices.contains(1) && firstRowInEmojiArr[1] == 1)

                if !hasUpvote && !hasDownvote && (emojiId != 0 && emojiId != 1) {
                    // print("Too many emojis, don't have both upvote or downvotes need 2 spots for them.")
                    self.dismissView()
                    return
                } else if colCount ==  self.threadDataStore.emojis.maxEmojiCountPerRow && ((!hasUpvote && emojiId != 0) || (!hasDownvote  && emojiId != 1)) {
                    // print("Too many emojis, don't have upvote or downvote and needs 1 spot for it.")
                    self.dismissView()
                    return
                }
            }
            self.threadDataStore.addEmojiByThreadId(emojiId: emojiId)
        }
        
        // taskGroup.notify is called, but no enter() was called, so it will notify immediately.
        // This might be intentional if dismissView() should always happen.
        taskGroup.notify(queue: .global()) { // Consider .main if dismissView() has UI updates
            self.dismissView()
        }
    }
    
    var body: some View {
        GeometryReader { a in
            VStack {
                HStack(alignment: .center) {
                    Image(systemName: "multiply")
                        .resizable()
                        .frame(width: a.size.height * 0.1, height: a.size.height * 0.1)
                        .foregroundColor(.white)
                        .onTapGesture {
                            self.dismissView()
                    }
                    Spacer()
                }
                .frame(width: a.size.width * 0.95, height: a.size.height * 0.1, alignment: .leading)
                .padding(.horizontal, a.size.width * 0.05)
                .padding(.vertical, a.size.height * 0.1)
                
                VStack(spacing: 0){
                    ScrollView(.vertical) {
                        HStack(spacing: 0) {
                            ForEach(appWideAssets.emojiArray, id: \.self) { emojiId in
                                 // Safely unwrap emoji image
                                if let emojiUIImage = appWideAssets.emojis[emojiId], let actualImage = emojiUIImage {
                                    Image(uiImage: actualImage)
                                        .resizable()
                                        .frame(width: 25, height: 25)
                                        .padding(.horizontal, 3)
                                        .onTapGesture {
                                            self.addEmoji(emojiId: emojiId)
                                    }
                                } else {
                                    Image(systemName: "questionmark.circle") // Placeholder
                                        .resizable()
                                        .frame(width: 25, height: 25)
                                        .padding(.horizontal, 3)
                                        .onTapGesture {
                                            // Optionally handle tap on placeholder, or disable it
                                            print("Attempted to use a missing emoji: ID \(emojiId)")
                                        }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
    }
}
