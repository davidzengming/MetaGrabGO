//
//  CommentView.swift
//  MetaGrab
//
//  Created by David Zeng on 2019-08-22.
//  Copyright © 2019 David Zeng. All rights reserved.
//

import Foundation
import SwiftUI


struct CommentView : View {
    @ObservedObject private var commentDataStore: CommentDataStore
    @State private var isEditable: Bool = false
    @State private var rotation = 0.0
    
    private var ancestorThreadId: Int
    // private let formatter = RelativeDateTimeFormatter() // Not used
    private var width: CGFloat
    private var height: CGFloat
    private var leadPadding: CGFloat
    private let level: Int
    private let leadLineWidth: CGFloat = 4
    private let verticalPadding: CGFloat = 10
    // private let outerPadding : CGFloat = 0 // Not used
    
    private var turnBottomPopup: (Bool) -> Void
    private var toggleBottomBarState: (BottomBarState) -> Void
    private var togglePickedUser: (User) -> Void
    private var togglePickedCommentId: (CommentDataStore?, CGFloat) -> Void
    private var toggleDidBecomeFirstResponder: () -> Void
    
    private let avatarWidth = UIFont.preferredFont(forTextStyle: .body).pointSize * 2
    private let avatarPadding: CGFloat = 10
    
    init(commentDataStore: CommentDataStore, ancestorThreadId: Int, width: CGFloat, height: CGFloat, leadPadding: CGFloat, level: Int, turnBottomPopup: @escaping (Bool) -> Void, toggleBottomBarState: @escaping (BottomBarState) -> Void, togglePickedUser: @escaping (User) -> Void, togglePickedCommentId: @escaping (CommentDataStore?, CGFloat) -> Void, toggleDidBecomeFirstResponder: @escaping () -> Void) {
        self.commentDataStore = commentDataStore
        self.ancestorThreadId = ancestorThreadId
        self.width = width
        self.height = height
        self.leadPadding = leadPadding
        self.level = level
        
        self.turnBottomPopup = turnBottomPopup
        self.toggleBottomBarState = toggleBottomBarState
        self.togglePickedUser = togglePickedUser
        self.togglePickedCommentId = togglePickedCommentId
        self.toggleDidBecomeFirstResponder = toggleDidBecomeFirstResponder
    }
    
    private func onClickUser() {
        // Assuming keychainService.getUserId() always returns a valid Int or handles its own errors.
        // If getUserId() can fail or return nil, that needs to be handled here or in KeyChainService.
        if let currentUserId = keychainService.getUserId(), self.commentDataStore.author.id == currentUserId {
            print("Cannot report self.")
            return
        }
        
        self.togglePickedUser(self.commentDataStore.author)
        self.toggleBottomBarState(.blockUser)
        self.turnBottomPopup(true)
    }
        
    private func onClickUpvoteButton() {
        if let vote = self.commentDataStore.vote {
            if vote.direction == 1 {
                self.commentDataStore.deleteVote()
            } else if vote.direction == 0 {
                self.commentDataStore.upvoteByExistingVoteId()
            } else { // direction == -1
                self.commentDataStore.switchUpvote()
            }
        } else {
            self.commentDataStore.addNewUpvote()
        }
    }
    
    private func onClickDownvoteButton() {
        if let vote = self.commentDataStore.vote {
            if vote.direction == -1 {
                self.commentDataStore.deleteVote()
            } else if vote.direction == 0 {
                self.commentDataStore.downvoteByExistingVoteId()
            } else { // direction == 1
                self.commentDataStore.switchDownvote()
            }
        } else {
            self.commentDataStore.addNewDownvote()
        }
    }
    
    var body: some View {
        Group {
            HStack(spacing: 0) {
                if level != 0 {
                    Spacer()
                }
                
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        if self.level > 0 {
                            RoundedRectangle(cornerRadius: 25, style: .continuous)
                                .fill(appWideAssets.leadingLineColors[self.level % appWideAssets.leadingLineColors.count])
                                .frame(width: self.leadLineWidth, height: self.commentDataStore.desiredHeight + (self.isEditable ? 20 : 0)
                                    + self.height * 0.04 + 10 // Base height for header (avatar + text)
                                    + 20 // Height for action buttons (Hide, Report, etc.)
                                    + 10 // Padding around FancyPantsEditorView
                                    + 5) // Bottom padding
                                .padding(.trailing, 10)
                        }
                        
                        VStack(alignment: .leading, spacing: 0) {
                            VStack(alignment: .trailing, spacing: 0) { // This VStack seems redundant
                                VStack(alignment: .trailing, spacing: 0) { // This VStack also seems redundant
                                    HStack(spacing: 0) {
                                        HStack(spacing: avatarPadding) {
                                            VStack(spacing: 0) {
                                                if let loader = self.commentDataStore.authorProfileImageLoader {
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
                                                        // .onAppear part for loader was here, but loader is nil
                                                }
                                            }
                                            .animation(.easeIn)
                                            .frame(height: self.avatarWidth)
                                            
                                            VStack(alignment: .leading, spacing: 0) {
                                                HStack {
                                                    Button(action: {
                                                        self.onClickUser()
                                                    }) {
                                                        Text(self.commentDataStore.author.username)
                                                        .fontWeight(.medium)
                                                    }
                                                    .buttonStyle(PlainButtonStyle())
                                                    
                                                    Spacer()
                                                }
                                                
                                                Text(self.commentDataStore.relativeDateString ?? "some time ago") // Provide default
                                                    .font(.subheadline)
                                                    .foregroundColor(Color(.secondaryLabel))
                                            }
                                            
                                            Spacer()
                                            
                                            HStack {
                                                Button(action: {
                                                    self.onClickUpvoteButton()
                                                }) {
                                                    // Assuming ":thumbs_up:" image exists and is not nil in appWideAssets
                                                    Image(uiImage: appWideAssets.emojis[0]??. UIImage(systemName: "hand.thumbsup.fill") ?? UIImage())
                                                        .resizable()
                                                        .frame(width: self.width * 0.025, height: self.width * 0.025)
                                                        .padding(5)
                                                        .background(self.commentDataStore.vote?.direction == 1 ? Color(UIColor(named: "emojiPressedBackgroundColor") ?? .blue) : Color(UIColor(named: "emojiUnpressedBackgroundColor") ?? .gray))
                                                        .cornerRadius(5)
                                                }
                                                .buttonStyle(PlainButtonStyle())
                                                
                                                Text(String(self.commentDataStore.comment.upvotes - self.commentDataStore.comment.downvotes))
                                                    .font(.body)
                                                    .frame(width: 20) // Consider dynamic width or ensure this is enough
                                                
                                                Button(action: {
                                                    self.onClickDownvoteButton()
                                                }) {
                                                    // Assuming ":thumbs_down:" image exists
                                                    Image(uiImage: appWideAssets.emojis[1]??. UIImage(systemName: "hand.thumbsdown.fill") ?? UIImage())
                                                        .resizable()
                                                        .frame(width: self.width * 0.025, height: self.width * 0.025)
                                                        .padding(5)
                                                        .background(self.commentDataStore.vote?.direction == -1 ? Color(UIColor(named: "emojiPressedBackgroundColor") ?? .blue) : Color(UIColor(named: "emojiUnpressedBackgroundColor") ?? .gray))
                                                        .cornerRadius(5)
                                                }
                                                .buttonStyle(PlainButtonStyle())
                                            }
                                            .frame(height: self.height * 0.04, alignment: .top)
                                        }
                                        .frame(width: self.width - self.leadPadding - (self.level > 0 ? self.leadLineWidth + 10: 0), height: self.height * 0.04)
                                        
                                    }
                                    .padding(.vertical, 5)
                                    
                                    Button(action: {
                                        self.togglePickedCommentId(self.commentDataStore, self.width - self.leadPadding - 10 - self.leadLineWidth - 20 - self.avatarWidth - self.avatarPadding)
                                        self.toggleDidBecomeFirstResponder()
                                    }) {
                                        FancyPantsEditorView(existedTextStorage: self.$commentDataStore.textStorage, desiredHeight: self.$commentDataStore.desiredHeight, newTextStorage: .constant(NSTextStorage(string: "")), isEditable: self.$isEditable, isFirstResponder: .constant(false), didBecomeFirstResponder: .constant(false), showFancyPantsEditorBar: .constant(false), isNewContent: false, isThread: false, isOmniBar: false, width: self.width, height: self.height) // Ensure width/height here are appropriate
                                            .frame(width: self.width - self.leadPadding - (self.level > 0 ? self.leadLineWidth + 10: 0) - self.avatarWidth - self.avatarPadding, height: self.commentDataStore.desiredHeight + (self.isEditable ? 20 : 0), alignment: .leading)
                                            .padding(.top, 10)
                                            .padding(.bottom, 5)
                                    }
                                    
                                    HStack {
                                        HStack {
                                            if self.commentDataStore.isHidden == true {
                                                Button(action: {
                                                    self.commentDataStore.unhideComment()
                                                }) {
                                                    Text("Unhide")
                                                        .bold()
                                                }
                                                .buttonStyle(PlainButtonStyle())
                                            } else {
                                                Button(action: {
                                                    self.commentDataStore.hideComment()
                                                }) {
                                                    Text("Hide")
                                                        .bold()
                                                }
                                                .buttonStyle(PlainButtonStyle())
                                            }
                                        }
                                        
                                        HStack {
                                            Button(action: {
                                                self.togglePickedCommentId(self.commentDataStore, self.width - self.leadPadding - 10 - self.leadLineWidth - 20) // Ensure width passed is correct
                                                self.toggleBottomBarState(.reportThread)
                                                self.turnBottomPopup(true)
                                            }) {
                                                Text("Report")
                                                    .bold()
                                            }
                                            .buttonStyle(PlainButtonStyle())
                                        }
                                        
                                        if self.commentDataStore.comment.numChilds > 0 || self.commentDataStore.childCommentList.count > 0 {
                                            Button(action: {
                                                self.commentDataStore.toggleShowChildComments()
                                                if self.commentDataStore.showChildComments {
                                                    self.rotation = 0
                                                } else {
                                                    self.rotation = -90
                                                }
                                            }) {
                                                HStack {
                                                    Text(String(self.commentDataStore.childCommentList.count))
                                                        .bold()
                                                    
                                                    Image(systemName: "arrowtriangle.down.fill")
                                                        .resizable()
                                                        .scaledToFit()
                                                        .frame(height: 12)
                                                        .rotationEffect(.degrees(rotation))
                                                    
                                                    Text(self.rotation == 0 ? "Collapse" : "Show")
                                                    .bold()
                                                }
                                                .onAppear() {
                                                    if self.rotation == 0 && self.commentDataStore.showChildComments == false {
                                                        self.rotation = -90
                                                    }
                                                }
                                            }
                                            .buttonStyle(PlainButtonStyle())
                                        }
                                        
                                        Spacer()
                                    }
                                    .foregroundColor(Color(.systemGray2))
                                    .frame(width: self.width - self.leadPadding - (self.level > 0 ? self.leadLineWidth + 10: 0) - self.avatarWidth - self.avatarPadding, height: 20)
                                }
                            }
                            .frame(width: self.width - self.leadPadding - (self.level > 0 ? self.leadLineWidth + 10: 0),
                                   height: self.height * 0.04 + self.commentDataStore.desiredHeight + (self.isEditable ? 20 : 0) + 10 + 20 + 10 + 5, // Adjusted height calculation
                                   alignment: .leading)
                        }
                        .padding(.vertical, self.verticalPadding)
                    }
                }
            }
            .frame(width: self.width)
            .modifier(CenterModifier())
            
            if self.commentDataStore.showChildComments == true {
                if self.commentDataStore.childCommentList.count < self.commentDataStore.comment.numChilds {
                    if self.commentDataStore.isLoadingNextPage == true {
                        ActivityIndicator()
                            .frame(width: self.width * 0.1, height: self.height * 0.1) // Ensure height is appropriate
                            .modifier(CenterModifier())
                            .foregroundColor(appWideAssets.colors["darkButNotBlack"] ?? .gray) // Provide default color
                    } else {
                        HStack {
                            Spacer()
                            MoreCommentsView(commentDataStore: self.commentDataStore, width: self.width - self.leadPadding - 10 - self.leadLineWidth - 20, leadLineWidth: self.leadLineWidth, verticalPadding: self.verticalPadding, level: self.level + 1)
                        }
                        .frame(width: self.width)
                        .modifier(CenterModifier())
                    }
                }
                
                if self.commentDataStore.childCommentList.count > 0 {
                    ForEach(self.commentDataStore.childCommentList, id: \.self) { commentId in
                        // Safely unwrap child comment from dictionary
                        if let childCommentDataStore = self.commentDataStore.childComments[commentId] {
                            CommentView(commentDataStore: childCommentDataStore, ancestorThreadId: self.ancestorThreadId, width: self.width, height: self.height, leadPadding: self.leadPadding + 20, level: self.level + 1, turnBottomPopup: { state in self.turnBottomPopup(state) }, toggleBottomBarState: { state in self.toggleBottomBarState(state) }, togglePickedUser: { user in self.togglePickedUser(user) }, togglePickedCommentId: { (commentId, futureContainerWidth) in self.togglePickedCommentId(commentId, futureContainerWidth) }, toggleDidBecomeFirstResponder: self.toggleDidBecomeFirstResponder)
                        } else {
                             // Placeholder or error view if child comment is unexpectedly missing
                            Text("Error loading comment...")
                                .foregroundColor(.red)
                                .padding()
                        }
                    }
                }
            }
        }
    }
}
