//
//  EmojiListView.swift
//  MetaGrab
//
//  Created by David Zeng on 2020-04-13.
//  Copyright © 2020 David Zeng. All rights reserved.
//

import SwiftUI

struct EmojiBarThreadView: View {
    @ObservedObject var threadDataStore: ThreadDataStore
    
    var turnBottomPopup: (Bool) -> Void
    var toggleBottomBarState: (BottomBarState) -> Void
    var togglePickedUser: (User) -> Void
    var togglePickedThreadId: (Int, CGFloat) -> Void
    
    private func onClickAddEmojiBubble() {
        self.togglePickedThreadId(self.threadDataStore.thread.id, CGFloat(0))
        self.toggleBottomBarState(.addEmoji)
        self.turnBottomPopup(true)
    }
    
    private func onClickEmoji(emojiId: Int) {
        switch emojiId {
        case 0:
            if let vote = self.threadDataStore.vote {
                switch vote.direction {
                case 1:
                    self.threadDataStore.deleteVote()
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
        case 1:
            if let vote = self.threadDataStore.vote {
                switch vote.direction {
                case -1:
                    self.threadDataStore.deleteVote()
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
        default:
            if self.threadDataStore.emojis.didReactToEmoji[emojiId] == true { // Assuming true if key exists and is true
                self.threadDataStore.removeEmojiByThreadId(emojiId: emojiId)
            } else {
                self.threadDataStore.addEmojiByThreadId(emojiId: emojiId)
            }
        }
    }
    
    var body: some View {
        HStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(self.threadDataStore.emojis.emojiArr.indices, id: \.self) { row in
                    HStack {
                        ForEach(self.threadDataStore.emojis.emojiArr[row], id: \.self) { emojiId in
                            VStack(alignment: .leading, spacing: 0) {
                                if emojiId == 999 {
                                    Button(action: {
                                        self.onClickAddEmojiBubble()
                                    }) {
                                        HStack {
                                            Image(systemName: "plus.bubble.fill")
                                                .resizable()
                                                .foregroundColor(Color(.secondaryLabel))
                                                .frame(width: 20, height: 20)
                                                // .buttonStyle(PlainButtonStyle()) // This modifier is for the Button itself, not the Image
                                                .cornerRadius(5)
                                        }
                                        .frame(alignment: .leading)
                                        .padding(2.5)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                } else {
                                    Button(action: {
                                        self.onClickEmoji(emojiId: emojiId)
                                    }) {
                                        HStack {
                                            // Safely unwrap emoji image
                                            if let emojiUIImage = appWideAssets.emojis[emojiId], let actualImage = emojiUIImage {
                                                Image(uiImage: actualImage)
                                                    .resizable()
                                                    .frame(width: 15, height: 15)
                                            } else {
                                                Image(systemName: "questionmark.circle") // Placeholder
                                                    .resizable()
                                                    .frame(width: 15, height: 15)
                                            }

                                            // Safely unwrap emojiCount and didReactToEmoji
                                            Text(String(self.threadDataStore.emojis.emojiCount[emojiId] ?? 0))
                                                .bold()
                                                .foregroundColor((self.threadDataStore.emojis.didReactToEmoji[emojiId] ?? false) ? Color(UIColor(named: "emojiCountPressedColor") ?? .blue) : Color(UIColor(named: "emojiCountUnpressedColor") ?? .gray))
                                        }
                                        .frame(width: 40, height: 15)
                                        .padding(5)
                                        .background((self.threadDataStore.emojis.didReactToEmoji[emojiId] ?? false) ? Color(UIColor(named: "emojiPressedBackgroundColor") ?? .lightGray) : Color(UIColor(named: "emojiUnpressedBackgroundColor") ?? .darkGray))
                                        .cornerRadius(5)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                        }
                    }
                }
            }
            
            if self.threadDataStore.emojis.emojiArr.count == 1 && self.threadDataStore.emojis.emojiArr[0][0] == 999 {
                Button(action: {
                    self.onClickAddEmojiBubble()
                }) {
                    Text("Add reactions")
                    .foregroundColor(Color.gray)
                    .bold()
                }
            }
            
            Spacer()
        }
    }
}
