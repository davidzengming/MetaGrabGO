//
//  TextViewHelper.swift
//  MetaGrab
//
//  Created by David Zeng on 2020-01-28.
//  Copyright © 2020 David Zeng. All rights reserved.
//

import Foundation
import SwiftUI

import UIKit

extension UIFont {
    func withTraits(traits:UIFontDescriptor.SymbolicTraits) -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(traits) else {
            // Return self or a default font if traits cannot be applied
            return self 
        }
        return UIFont(descriptor: descriptor, size: 0) //size 0 means keep the size as it is
    }

    func bold() -> UIFont {
        return withTraits(traits: .traitBold)
    }

    func italic() -> UIFont {
        return withTraits(traits: .traitItalic)
    }
}

final class TextViewHelper {
    // Consider making attrMap non-optional and initializing it fully, or handle potential nil more explicitly.
    static var attrMap : [[NSAttributedString.Key: Bool] : Int]? 
    
    static func calculateTextViewHeight(textView: UITextView) -> CGFloat {
        let newSize1 = textView.contentSize.height
        return newSize1
    }
    
    static func splitAttributedString(inputString: NSAttributedString, seperateBy: String) -> [NSAttributedString] {
        let input = inputString.string
        let separatedInput = input.components(separatedBy: seperateBy)
        var output = [NSAttributedString]()
        var start = 0
        for sub in separatedInput {
            let range = NSMakeRange(start, sub.utf16.count)
            let attribStr = inputString.attributedSubstring(from: range)
            output.append(attribStr)
            start += range.length + seperateBy.count // Ensure seperateBy.count is correct for UTF16
        }
        return output
    }
    
    static func getBulletListIndentStr() -> String {
        return ".\t"
    }
    
    static func getDashBulletListIndentStr() -> String {
        return "\t"
    }
    
    static func getDash() -> String {
        return "-"
    }
    
    static func getFormattedBulletListAttributedString(isNumbered: Bool, selectedStr: NSAttributedString) -> NSMutableAttributedString {
        let lines = splitAttributedString(inputString: selectedStr, seperateBy: "\n")
        var count : Int = 1
        let dash = NSMutableAttributedString(string: getDash(), attributes: [NSAttributedString.Key.dashHeaderInBulletList: true, NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)])
        
        let attributedRes = NSMutableAttributedString(string: "")
        for (index, line) in lines.enumerated() {
            
            let endOfLine = index == lines.count - 1 ? NSMutableAttributedString(string: "") : NSMutableAttributedString(string: "\n", attributes: [NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)])
            let attributedLine = NSMutableAttributedString(string: isNumbered ? getBulletListIndentStr() : getDashBulletListIndentStr(), attributes: [ NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)])
            
            attributedLine.append(line)
            attributedLine.append(endOfLine)
            
            attributedRes.append(isNumbered ? NSMutableAttributedString(string: String(count), attributes: [NSAttributedString.Key.numberHeaderInBulletList: true, NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)]) : dash)
            attributedRes.append(attributedLine)
            count += 1
        }
        
        if isNumbered {
            attributedRes.addAttributes([NSAttributedString.Key.paragraphStyle: getBulletListParagraphStyle(), NSAttributedString.Key.numberedListAttribute: true], range: NSMakeRange(0, attributedRes.length))
        } else {
            attributedRes.addAttributes([NSAttributedString.Key.paragraphStyle: getBulletListParagraphStyle(), NSAttributedString.Key.dashListAttribute: true], range: NSMakeRange(0, attributedRes.length))
        }
        
        return attributedRes
    }
    
    static func formatNewLineAndAdjustCursor(isNumbered: Bool, leftCaretPos: Int, enumerateKey: NSAttributedString.Key, enumerateHeaderKey: NSAttributedString.Key, textStorage: NSTextStorage, textView: UITextView) {
        let isRightSideCaret = self.isRightSideCaret(at: leftCaretPos, textStorage: textStorage)
        let lineStartIndex = getListLineStart(index: leftCaretPos, isRightSideCaret: isRightSideCaret, textStorage: textStorage, enumerateHeaderKey: enumerateHeaderKey)
        
        guard lineStartIndex != -1 else { return } // Added guard
        let currLineNumIndexes: (start: Int, end: Int) = getLineHeaderRange(enumerateHeaderKey: enumerateHeaderKey, index: lineStartIndex, textStorage: textStorage)
        
        guard let currLineNumInt = isNumbered ? convertAttributeStrToInt(s: textStorage.attributedSubstring(from: NSMakeRange(currLineNumIndexes.start, currLineNumIndexes.end - currLineNumIndexes.start + 1))) : -1 else {
             // Handle error if number conversion fails
             return
        }

        let endOfList = getListEnd(index: leftCaretPos, isRightSideCaret: TextViewHelper.isRightSideCaret(at: leftCaretPos, textStorage: textView.textStorage), textStorage: textStorage, enumerateKey: enumerateKey)
        
        var replacementTextAndOffset: (replacementText: NSAttributedString, offset: Int)
        if endOfList >= leftCaretPos {
            replacementTextAndOffset = getReplacementListNumbersTextAndInsertCursorOffset(isNumbered: isNumbered, s: textStorage.attributedSubstring(from: NSMakeRange(leftCaretPos, endOfList - leftCaretPos)), counter: currLineNumInt, isInsertingNewLine: true)
            
            textStorage.replaceCharacters(in: NSMakeRange(leftCaretPos, endOfList - leftCaretPos), with: replacementTextAndOffset.replacementText)
        } else {
            replacementTextAndOffset = getReplacementListNumbersTextAndInsertCursorOffset(isNumbered: isNumbered, s: NSAttributedString(string: ""), counter: currLineNumInt, isInsertingNewLine: true)
            textStorage.replaceCharacters(in: NSMakeRange(leftCaretPos, 0), with: replacementTextAndOffset.replacementText)
        }
        
        textView.selectedRange = NSMakeRange(leftCaretPos + replacementTextAndOffset.offset, 0)
    }
    
    static func deleteLineBackspace(isNumbered: Bool, leftCaretPos: Int, enumerateKey: NSAttributedString.Key, enumerateHeaderKey: NSAttributedString.Key, textStorage: NSTextStorage, textView: UITextView, isRightSideCaret: Bool, lineNumberRangeTuple: (start: Int, end: Int)) {
        let endOfLine = getListLineEnd(index: leftCaretPos, isRightSideCaret: isRightSideCaret, textStorage: textStorage, enumerateHeaderKey: enumerateHeaderKey)
        let endOfList = getListEnd(index: leftCaretPos, isRightSideCaret: isRightSideCaret, textStorage: textStorage, enumerateKey: enumerateKey)
        
        let startOfLine = getListLineStart(index: leftCaretPos, isRightSideCaret: isRightSideCaret, textStorage: textStorage, enumerateHeaderKey: enumerateHeaderKey)
        let startOfList = getListStart(index: leftCaretPos, isRightSideCaret: isRightSideCaret, textStorage: textStorage, enumerateKey: enumerateKey)
        
        guard let currLineNumInt = isNumbered ? convertAttributeStrToInt(s: textStorage.attributedSubstring(from: NSMakeRange(lineNumberRangeTuple.start, lineNumberRangeTuple.end - lineNumberRangeTuple.start + 1))) : -1 else {
            return // Handle error if number conversion fails
        }
        
        let currentLineString: NSMutableAttributedString
        if endOfLine < leftCaretPos {
            currentLineString = NSMutableAttributedString(string: "")
        } else if startOfLine == startOfList {
            currentLineString = NSMutableAttributedString(attributedString: textStorage.attributedSubstring(from: NSMakeRange(leftCaretPos, endOfLine != endOfList ? endOfLine - leftCaretPos: endOfLine - leftCaretPos + 1)))
            currentLineString.addAttributes([NSAttributedString.Key.paragraphStyle: TextViewHelper.getPlainParagraphStyle()], range: NSMakeRange(0, currentLineString.length))
            
            if isNumbered {
                currentLineString.removeAttribute(NSAttributedString.Key.numberedListAttribute, range: NSMakeRange(0, currentLineString.length))
            } else {
                currentLineString.removeAttribute(NSAttributedString.Key.dashListAttribute, range: NSMakeRange(0, currentLineString.length))
            }
            
        } else {
            currentLineString = NSMutableAttributedString(attributedString: textStorage.attributedSubstring(from: NSMakeRange(leftCaretPos, endOfLine != endOfList ? endOfLine - leftCaretPos: endOfLine - leftCaretPos + 1)))
            currentLineString.addAttributes([NSAttributedString.Key.paragraphStyle: TextViewHelper.getBulletListParagraphStyle()], range: NSMakeRange(0, currentLineString.length))
            
            if isNumbered {
                currentLineString.addAttributes([NSAttributedString.Key.numberedListAttribute: true], range: NSMakeRange(0, currentLineString.length))
            } else {
                currentLineString.addAttributes([NSAttributedString.Key.dashListAttribute: true], range: NSMakeRange(0, currentLineString.length))
            }
        }
        
        var replacementTextAndCursorOffsetTuple: (replacementText: NSMutableAttributedString, offset: Int)
        
        if endOfList > endOfLine && endOfList - (endOfLine + 1) + 1 > 0 { // Ensure range length is positive
            replacementTextAndCursorOffsetTuple = TextViewHelper.getReplacementListNumbersTextAndInsertCursorOffset(isNumbered: isNumbered, s: textStorage.attributedSubstring(from: NSMakeRange(endOfLine + 1, endOfList - (endOfLine + 1) + 1)), counter: currentLineString.length == 0 ? 1 : currLineNumInt, isInsertingNewLine: false)
        } else {
            replacementTextAndCursorOffsetTuple = (NSMutableAttributedString(string: ""), 0)
        }
        
        let concatNewString = currentLineString.length == 0 && replacementTextAndCursorOffsetTuple.replacementText.length != 0 ? NSMutableAttributedString(string: "\n", attributes: [NSAttributedString.Key.paragraphStyle: getPlainParagraphStyle(), NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)]) : NSMutableAttributedString(string: "")
        concatNewString.append(currentLineString)
        
        if currentLineString.length != 0 && replacementTextAndCursorOffsetTuple.replacementText.length != 0 {
            var newLineChar = NSAttributedString(string: "")
            if startOfLine != startOfList {
                newLineChar = isNumbered ? NSAttributedString(string: "\n", attributes: [NSAttributedString.Key.paragraphStyle: getBulletListParagraphStyle(), NSAttributedString.Key.numberedListAttribute: true, NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)]) : NSAttributedString(string: "\n", attributes: [NSAttributedString.Key.paragraphStyle: getBulletListParagraphStyle(), NSAttributedString.Key.dashListAttribute: true, NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)])
            } else {
                newLineChar = NSAttributedString(string: "\n", attributes: [NSAttributedString.Key.paragraphStyle: getPlainParagraphStyle(), NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)])
            }
            concatNewString.append(newLineChar)
        }
        concatNewString.append(replacementTextAndCursorOffsetTuple.replacementText)
        
        let replaceLeftPos = currentLineString.length == 0 || startOfLine == startOfList ? lineNumberRangeTuple.start : lineNumberRangeTuple.start - 1
        
        if endOfList != -1 && replaceLeftPos >= 0 && (endOfList - replaceLeftPos + 1) >= 0 { // Ensure valid range
            textStorage.replaceCharacters(in: NSMakeRange(replaceLeftPos, endOfList - replaceLeftPos + 1), with: concatNewString)
        } else if replaceLeftPos >= 0 && (leftCaretPos - replaceLeftPos - 1) >= 0 { // Ensure valid range
             textStorage.replaceCharacters(in: NSMakeRange(replaceLeftPos, leftCaretPos - replaceLeftPos - 1), with: concatNewString)
        }
        
        let newCursorPosition = currentLineString.length == 0 || startOfLine == startOfList ? lineNumberRangeTuple.start : lineNumberRangeTuple.start - 1
        textView.selectedRange = NSMakeRange(max(0, newCursorPosition), 0) // Ensure cursor is not negative
    }
    
    static func adjustLeftCursorFromForbiddenSpace(leftCaretPos: Int, textStorage: NSTextStorage, k: Int, textView: UITextView, isNumberedList: Bool) {
        let enumerateHeaderKey = isNumberedList ? NSAttributedString.Key.numberHeaderInBulletList : NSAttributedString.Key.dashHeaderInBulletList
        let indentStrLength = isNumberedList ? getBulletListIndentStr().count : getDashBulletListIndentStr().count
        
        let lineStartIndex = TextViewHelper.getListLineStart(index: leftCaretPos, isRightSideCaret: false, textStorage: textStorage, enumerateHeaderKey: enumerateHeaderKey)
        guard lineStartIndex != -1 else { return }
        let lineNumStartEnd = TextViewHelper.getLineHeaderRange(enumerateHeaderKey: enumerateHeaderKey, index: lineStartIndex, textStorage: textStorage)
        
        if lineNumStartEnd.0 <= leftCaretPos && leftCaretPos <= lineNumStartEnd.1 + indentStrLength {
            let updatedLeftCaretPosition = lineNumStartEnd.1 + indentStrLength + 1
            let newLength = k - (updatedLeftCaretPosition - leftCaretPos)
            if newLength >= 0 { // Ensure length is not negative
                 textView.selectedRange = NSMakeRange(updatedLeftCaretPosition, newLength)
            } else {
                textView.selectedRange = NSMakeRange(updatedLeftCaretPosition, 0)
            }
        }
    }
    
    static func adjustRightCursorFromForbiddenSpace(rightCaretPos: Int, textStorage: NSTextStorage, k: Int, textView: UITextView, isNumberedList: Bool) {
        let enumerateHeaderKey = isNumberedList ? NSAttributedString.Key.numberHeaderInBulletList : NSAttributedString.Key.dashHeaderInBulletList
        let indentStrLength = isNumberedList ? getBulletListIndentStr().count : getDashBulletListIndentStr().count
        
        let lineStartIndex = TextViewHelper.getListLineStart(index: rightCaretPos, isRightSideCaret: true, textStorage: textStorage, enumerateHeaderKey: enumerateHeaderKey)
        guard lineStartIndex != -1 else { return }
        let lineNumStartEnd = TextViewHelper.getLineHeaderRange(enumerateHeaderKey: enumerateHeaderKey, index: lineStartIndex, textStorage: textStorage)
        
        if lineNumStartEnd.0 <= rightCaretPos && rightCaretPos <= lineNumStartEnd.1 + indentStrLength - 1 {
            let updatedRightCaretPosition = lineNumStartEnd.1 + indentStrLength
             // The new length is k + (updatedRightCaretPosition - rightCaretPos)
            // The start position remains textView.selectedRange.location
            let newLength = k + (updatedRightCaretPosition - rightCaretPos)
            if newLength >= 0 {
                 textView.selectedRange = NSMakeRange(textView.selectedRange.location, newLength)
            } else {
                // This case should ideally not happen if logic is correct, but as a fallback:
                textView.selectedRange = NSMakeRange(textView.selectedRange.location, 0)
            }
        }
    }
    
    static func findLineAndReplaceWithBulletLine(isNumbered: Bool, leftCaretPos: Int, textStorage: NSTextStorage, uiView: UITextView) {
        if uiView.textStorage.length == 0 {
            return
        }
        
        let isRightSideCaret = TextViewHelper.isRightSideCaret(at: leftCaretPos, textStorage: uiView.textStorage)
        let pos = isRightSideCaret ? leftCaretPos - 1 : leftCaretPos
        
        var lineStartIndex: Int
        if pos < 0 { // Handle case where pos could be -1
            lineStartIndex = 0
        } else {
            let searchRange = NSMakeRange(0, min(pos + 1, uiView.textStorage.length)) // Ensure range is valid
            let newLineCharFoundRange = uiView.textStorage.mutableString.range(of: "\n", options: .backwards, range: searchRange)
            lineStartIndex = newLineCharFoundRange.location != NSNotFound ? newLineCharFoundRange.location + 1 : 0
        }
        
        var lineEndIndex: Int
        if pos >= uiView.textStorage.length { // Handle case where pos could be >= length
            lineEndIndex = uiView.textStorage.length > 0 ? uiView.textStorage.length - 1 : 0
        } else {
             let searchRange = NSMakeRange(min(pos, uiView.textStorage.length), max(0, uiView.textStorage.length - min(pos, uiView.textStorage.length))) // Ensure range is valid
            let newLineCharFoundRange = uiView.textStorage.mutableString.range(of: "\n", range: searchRange)
            lineEndIndex = newLineCharFoundRange.location != NSNotFound ? newLineCharFoundRange.location : (uiView.textStorage.length > 0 ? uiView.textStorage.length - 1 : 0)
        }
        
        let rangeLength = max(0, lineEndIndex - lineStartIndex + 1) // Ensure length is not negative
        let replacementText = TextViewHelper.getFormattedBulletListAttributedString(isNumbered: isNumbered, selectedStr: uiView.textStorage.attributedSubstring(from: NSMakeRange(lineStartIndex, rangeLength)))
        
        if uiView.textStorage.length - 1 > lineEndIndex {
            let attributesForNewline: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key.paragraphStyle: TextViewHelper.getBulletListParagraphStyle(),
                NSAttributedString.Key.font: TextViewHelper.getHelveticaNeueFont(isBold: false),
                isNumbered ? NSAttributedString.Key.numberedListAttribute : NSAttributedString.Key.dashListAttribute: true
            ]
            replacementText.append(NSMutableAttributedString(string: "\n", attributes: attributesForNewline))
        }
        
        uiView.textStorage.replaceCharacters(in: NSMakeRange(lineStartIndex, rangeLength), with: replacementText)
        uiView.selectedRange = NSMakeRange(lineStartIndex + (isNumbered ? getBulletListIndentStr().count + 1 : getDashBulletListIndentStr().count + 1), 0)
    }
    
    static var boldItalicFont = UIFont.preferredFont(forTextStyle: UIFont.TextStyle.body).bold().italic()
    static var italicFont = UIFont.preferredFont(forTextStyle: UIFont.TextStyle.body).italic()
    static var boldFont = UIFont.preferredFont(forTextStyle: UIFont.TextStyle.body).bold()
    static var normalFont = UIFont.preferredFont(forTextStyle: UIFont.TextStyle.body)
    
    static func getHelveticaNeueFont(isBold: Bool, isItalic: Bool = false) -> UIFont {
        if isItalic == true {
            return isBold ? self.boldItalicFont : self.italicFont
        } else {
            return isBold ? self.boldFont : self.normalFont
        }
    }
    
    static var bulletListParagraphStyle: NSMutableParagraphStyle = initBulletListParagraphStyle()
    static func initBulletListParagraphStyle() -> NSMutableParagraphStyle {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.firstLineHeadIndent = 10
        paragraphStyle.headIndent = 25
        paragraphStyle.lineSpacing = 3
        paragraphStyle.paragraphSpacing = 2
        paragraphStyle.paragraphSpacingBefore = 2
        return paragraphStyle
    }
    
    static func getBulletListParagraphStyle() -> NSMutableParagraphStyle {
        return bulletListParagraphStyle
    }
    
    static var plainParagraphStyle: NSMutableParagraphStyle = initPlainParagraphStyle()
    static func initPlainParagraphStyle() -> NSMutableParagraphStyle {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 5
        return paragraphStyle
    }
    
    static func getPlainParagraphStyle() -> NSMutableParagraphStyle {
        return plainParagraphStyle
    }
    
    static func isRightSideCaret(at index: Int, textStorage: NSTextStorage) -> Bool {
        if index == 0 || textStorage.length == 0 { // Added check for empty storage
            return false
        }
        // Ensure index - 1 is valid
        let prevCharRange = NSMakeRange(max(0, index - 1), 1)
        let prevChar = textStorage.attributedSubstring(from: prevCharRange).string
        
        if prevChar == "\t" || prevChar == "\n" {
            return false
        }
        return true
    }
    
    static var typingAttributes: [Int: [NSAttributedString.Key : Any]] = initTypingAttributesSettings()
    
    static func initTypingAttributesSettings() -> [Int: [NSAttributedString.Key : Any]] {
        var typingAttributesMap = [Int: [NSAttributedString.Key : Any]]() // Renamed to avoid conflict
        
        func dfs(mask: Int, i: Int, curAttributes: [NSAttributedString.Key : Any]) {
            typingAttributesMap[mask] = curAttributes
            if i == 5 { return }
            
            for j in i..<5 {
                var curAttributes2 = curAttributes
                
                if j == 0 { // Bold
                    curAttributes2[NSAttributedString.Key.font] = getHelveticaNeueFont(isBold: true, isItalic: (mask & (1 << 1)) != 0)
                } else if j == 1 { // Italic
                     curAttributes2[NSAttributedString.Key.font] = getHelveticaNeueFont(isBold: (mask & (1 << 0)) != 0, isItalic: true)
                } else if j == 2 { // Strikethrough
                    curAttributes2[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                } else if j == 3 { // Numbered List
                    curAttributes2[.paragraphStyle] = getBulletListParagraphStyle()
                    curAttributes2[NSAttributedString.Key.numberedListAttribute] = true
                    curAttributes2.removeValue(forKey: NSAttributedString.Key.dashListAttribute) // Ensure mutual exclusivity
                } else if j == 4 { // Dash List (assuming this was the intention for mask bit 4)
                    curAttributes2[.paragraphStyle] = getBulletListParagraphStyle()
                    curAttributes2[NSAttributedString.Key.dashListAttribute] = true
                     curAttributes2.removeValue(forKey: NSAttributedString.Key.numberedListAttribute) // Ensure mutual exclusivity
                }
                dfs(mask: mask | (1 << j), i: j + 1, curAttributes: curAttributes2) // Corrected mask update
            }
        }
        
        var initAttributes = [NSAttributedString.Key : Any]()
        initAttributes[NSAttributedString.Key.font] = getHelveticaNeueFont(isBold: false, isItalic: false)
        initAttributes[NSAttributedString.Key.paragraphStyle] = getPlainParagraphStyle() // Ensure default paragraph style
        
        dfs(mask: 0, i: 0, curAttributes: initAttributes)
        return typingAttributesMap
    }
    
    static func prepareTypingAttributesSetting(textView: UITextView, isBold: Bool, isItalic: Bool, isStrikethrough: Bool, isBulletList: Bool, isNumberedList: Bool) {
        var mask = 0
        if isBold { mask |= (1 << 0) }
        if isItalic { mask |= (1 << 1) }
        if isStrikethrough { mask |= (1 << 2) }
        if isNumberedList { mask |= (1 << 3) } // Numbered list takes precedence if both are true
        else if isBulletList { mask |= (1 << 4) } // Dash list
        
        if let attributes = typingAttributes[mask] {
            textView.typingAttributes = attributes
        } else {
            // Fallback or error: this mask combination wasn't precomputed.
            // This might indicate an issue in initTypingAttributesSettings's DFS.
            // For safety, set to a default plain style.
            var defaultAttributes: [NSAttributedString.Key: Any] = [
                .font: getHelveticaNeueFont(isBold: isBold, isItalic: isItalic),
                .paragraphStyle: getPlainParagraphStyle()
            ]
            if isStrikethrough { defaultAttributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            textView.typingAttributes = defaultAttributes
            #if DEBUG
            print("Warning: Typing attributes for mask \(mask) not found. Using fallback.")
            #endif
        }
    }
    
    static func getReplacementListNumbersTextAndInsertCursorOffset(isNumbered: Bool, s: NSAttributedString, counter initialCounter: Int, isInsertingNewLine: Bool) -> (NSMutableAttributedString, Int) {
        var counter = initialCounter // Use a mutable copy
        let res = NSMutableAttributedString(string: "")
        var moveCursorOffset = 0
        let dash = NSMutableAttributedString(string: getDash(), attributes: [NSAttributedString.Key.dashHeaderInBulletList: true, NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)])
        
        if isInsertingNewLine == true {
            res.append(NSMutableAttributedString(string: "\n", attributes: [NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)]))
            counter += 1
            
            res.append(isNumbered ? NSMutableAttributedString(string: String(counter), attributes: [NSAttributedString.Key.numberHeaderInBulletList: true, NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)]) : dash)
            
            res.append(isNumbered ? NSAttributedString(string: getBulletListIndentStr()) : NSAttributedString(string: getDashBulletListIndentStr()))
            moveCursorOffset = res.length
            // counter += 1 // Counter should be incremented after using it for the current line number
        }
        
        s.enumerateAttribute(isNumbered ? NSAttributedString.Key.numberHeaderInBulletList : NSAttributedString.Key.dashHeaderInBulletList, in: NSMakeRange(0, s.length), options: .longestEffectiveRangeNotRequired) {
            value, range, stop in
            
            if value == nil { // This is the body of the list item
                res.append(NSMutableAttributedString(attributedString: s.attributedSubstring(from: range)))
            } else { // This is an existing list item header
                 if !isInsertingNewLine || range.location != 0 { // Avoid re-adding header for the line we just inserted
                    counter += 1 // Increment for next list item
                    res.append(isNumbered ? NSMutableAttributedString(string: String(counter), attributes: [NSAttributedString.Key.numberHeaderInBulletList: true, NSAttributedString.Key.font: getHelveticaNeueFont(isBold: false)]) : dash)
                 }
            }
        }
        
        let paragraphStyleKey = NSAttributedString.Key.paragraphStyle
        let listAttributeKey = isNumbered ? NSAttributedString.Key.numberedListAttribute : NSAttributedString.Key.dashListAttribute
        
        res.addAttributes([paragraphStyleKey: getBulletListParagraphStyle(), listAttributeKey: true], range: NSMakeRange(0, res.length))
        
        return (res, moveCursorOffset)
    }
    
    static func getListStart(index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage, enumerateKey: NSAttributedString.Key) -> Int {
        if textStorage.length == 0 { return -1 }
        let currIndex = isRightSideCaret ? max(0, index - 1) : min(index, textStorage.length - 1)
        if currIndex < 0 { return -1 } // Should not happen with max(0,...)

        var start = -1
        textStorage.enumerateAttribute(enumerateKey, in: NSMakeRange(0, currIndex + 1), options: [.reverse, .longestEffectiveRangeNotRequired]) {
            value, range, stop in
            if value != nil {
                start = range.location
            } // Removed else { stop.pointee = true } to find the *actual* start of the list block
        }
        return start
    }
    
    static func getListEnd(index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage, enumerateKey: NSAttributedString.Key) -> Int {
        if textStorage.length == 0 { return -1 }
        let currIndex = isRightSideCaret ? max(0, index - 1) : min(index, textStorage.length) // Can be length for insertion point
        if currIndex < 0 { return -1 }
        
        var end = -1
        let searchRangeStart = min(currIndex, textStorage.length) // Ensure it doesn't exceed length
        let searchLength = max(0, textStorage.length - searchRangeStart)
        if searchLength == 0 && currIndex == textStorage.length && textStorage.attribute(enumerateKey, at: currIndex-1, effectiveRange: nil) != nil { // Check if at end of list
             return currIndex - 1
        }
        if searchLength == 0 { return -1}


        textStorage.enumerateAttribute(enumerateKey, in: NSMakeRange(searchRangeStart, searchLength), options: .longestEffectiveRangeNotRequired) {
            value, range, stop in
            if value != nil {
                end = range.location + range.length - 1
            } else {
                stop.pointee = true
            }
        }
        return end
    }
    
    static func getListLineStart(index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage, enumerateHeaderKey: NSAttributedString.Key) -> Int {
        if textStorage.length == 0 { return -1 }
        let currIndex = isRightSideCaret ? max(0, index - 1) : min(index, textStorage.length - 1)
         if currIndex < 0 { return -1 }

        var startOfLine = -1
        textStorage.enumerateAttribute(enumerateHeaderKey, in: NSMakeRange(0, currIndex + 1), options: [.reverse, .longestEffectiveRangeNotRequired]) {
            value, range, stop in
            if value != nil {
                startOfLine = range.location
                stop.pointee = true
            }
        }
        return startOfLine
    }
    
    static func getListLineEnd(index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage, enumerateHeaderKey: NSAttributedString.Key) -> Int {
        if textStorage.length == 0 { return -1 }
        let currIndex = isRightSideCaret ? max(0, index - 1) : min(index, textStorage.length - 1)
        if currIndex < 0 { return -1 }
        
        var endOfLine = -1
        let searchRangeStart = min(currIndex, textStorage.length)
        let searchLength = max(0, textStorage.length - searchRangeStart)
        if searchLength == 0 { // If at the very end
            if textStorage.attribute(enumerateHeaderKey, at: currIndex, effectiveRange: nil) != nil {
                 return currIndex // It's a header, so it's its own line end for this purpose
            }
            return -1
        }

        textStorage.enumerateAttribute(enumerateHeaderKey, in: NSMakeRange(searchRangeStart, searchLength), options: .longestEffectiveRangeNotRequired) {
            value, range, stop in
            if value == nil { // Found the content part after a header
                endOfLine = range.location + range.length - 1
                stop.pointee = true
            } else { // Still on a header, or sequence of headers
                endOfLine = range.location + range.length - 1 // Update to current header's end
            }
        }
        return endOfLine
    }
    
    static func getLastChar(index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage) -> NSAttributedString? {
        if textStorage.length == 0 { return nil }
        let effectiveIndex = isRightSideCaret ? max(0, index - 1) : min(index, textStorage.length - 1)
        if effectiveIndex < 0 || effectiveIndex >= textStorage.length { return nil } // Boundary check

        // If not right side caret and at the very end of text that is a newline, effectively no char "before" cursor for styling
        if !isRightSideCaret && index == textStorage.length && textStorage.attributedSubstring(from: NSMakeRange(effectiveIndex, 1)).string == "\n" {
            if effectiveIndex > 0 { // Try character before newline
                 return textStorage.attributedSubstring(from: NSMakeRange(effectiveIndex - 1, 1))
            }
            return nil
        }
        return textStorage.attributedSubstring(from: NSMakeRange(effectiveIndex, 1))
    }
    
    static func isLastCharAttribute(attribute: NSAttributedString.Key, index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage) -> Bool {
        guard let char = getLastChar(index: index, isRightSideCaret: isRightSideCaret, textStorage: textStorage) else {
            return false
        }
        return char.attribute(attribute, at: 0, effectiveRange: nil) != nil
    }
    
    static func isLastCharBold(index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage) -> Bool {
        guard let char = getLastChar(index: index, isRightSideCaret: isRightSideCaret, textStorage: textStorage),
              let font = char.attribute(.font, at: 0, effectiveRange: nil) as? UIFont else {
            return false
        }
        return font.isBold
    }
    
    static func isLastCharItalic(index: Int, isRightSideCaret: Bool, textStorage: NSTextStorage) -> Bool {
         guard let char = getLastChar(index: index, isRightSideCaret: isRightSideCaret, textStorage: textStorage),
              let font = char.attribute(.font, at: 0, effectiveRange: nil) as? UIFont else {
            return false
        }
        return font.isItalic
    }
    
    static func convertAttributeStrToInt(s: NSAttributedString) -> Int? { // Changed to return optional
        let numInString = s.string // string property is non-optional
        return Int(numInString)
    }
    
    static func isAllBoldInSubstring(s: NSAttributedString) -> Bool {
        if s.length == 0 { return false } // Or true, depending on desired behavior for empty string
        var isAllBolded = true
        s.enumerateAttribute(NSAttributedString.Key.font, in: NSMakeRange(0, s.length), options: .longestEffectiveRangeNotRequired) {
            value, range, stop in
            if let font = value as? UIFont {
                if !font.isBold {
                    isAllBolded = false
                    stop.pointee = true
                }
            } else { // No font attribute or not a UIFont
                isAllBolded = false 
                stop.pointee = true
            }
        }
        return isAllBolded
    }
    
    static func isAllItalicInSubstring(s: NSAttributedString) -> Bool {
        if s.length == 0 { return false }
        var isAllItalic = true
        s.enumerateAttribute(NSAttributedString.Key.font, in: NSMakeRange(0, s.length), options: .longestEffectiveRangeNotRequired) {
            value, range, stop in
            if let font = value as? UIFont {
                if !font.isItalic {
                    isAllItalic = false
                    stop.pointee = true
                }
            } else {
                isAllItalic = false
                stop.pointee = true
            }
        }
        return isAllItalic
    }
    
    static func isAllContainAttributeInSubstring(enumerateKey: NSAttributedString.Key, s: NSAttributedString) -> Bool {
        if s.length == 0 { return false }
        var isAllContainAttribute = true
        s.enumerateAttribute(enumerateKey, in: NSMakeRange(0, s.length), options: .longestEffectiveRangeNotRequired) {
            value, range, stop in
            if value == nil {
                isAllContainAttribute = false
                stop.pointee = true
            }
        }
        return isAllContainAttribute
    }
    
    static func getLineHeaderRange(enumerateHeaderKey: NSAttributedString.Key, index: Int, textStorage: NSTextStorage) -> (Int, Int) {
        var startOfNumberIndex = 0
        var endOfNumberIndex = 0
        
        guard index >= 0 && index < textStorage.length else { return (0,0) } // Basic bounds check

        textStorage.enumerateAttribute(enumerateHeaderKey, in: NSMakeRange(index, textStorage.length - index), options: [.longestEffectiveRangeNotRequired]) {
            value, range, stop in
            if value != nil { // Ensure value is not nil before assigning
                startOfNumberIndex = range.location
                endOfNumberIndex = range.location + range.length - 1
            }
            stop.pointee = true // Assuming we only need the first one found from 'index'
        }
        return (startOfNumberIndex, endOfNumberIndex)
    }
    
    static func getAttrCheckList() -> [Any] { // Consider making this a struct or enum for type safety
        let boldAttr: [NSAttributedString.Key: Any] = [NSAttributedString.Key.font: TextViewHelper.getHelveticaNeueFont(isBold: true, isItalic: false)]
        let italicAttr: [NSAttributedString.Key: Any] = [NSAttributedString.Key.font: TextViewHelper.getHelveticaNeueFont(isBold: false, isItalic: true)]
        let strikethroughAttr: [NSAttributedString.Key: Any] = [NSAttributedString.Key.strikethroughStyle: NSUnderlineStyle.single.rawValue]
        let numberHeaderAttr: [NSAttributedString.Key: Any] = [NSAttributedString.Key.numberHeaderInBulletList: true]
        let numberBodyAttr: [NSAttributedString.Key: Any] = [NSAttributedString.Key.numberedListAttribute: true]
        let dashHeaderAttr: [NSAttributedString.Key: Any] = [NSAttributedString.Key.dashHeaderInBulletList: true]
        let dashBodyAttr: [NSAttributedString.Key: Any] = [NSAttributedString.Key.dashListAttribute: true]
        
        return [boldAttr, italicAttr, strikethroughAttr, numberHeaderAttr, numberBodyAttr, dashHeaderAttr, dashBodyAttr]
    }
    
    static func getFontEncodingVal(font: UIFont) -> Int {
        if font == TextViewHelper.getHelveticaNeueFont(isBold: true, isItalic: false) { return 1 }      // 2^0
        if font == TextViewHelper.getHelveticaNeueFont(isBold: false, isItalic: true) { return 2 }     // 2^1
        if font == TextViewHelper.getHelveticaNeueFont(isBold: true, isItalic: true) { return 3 }      // 2^0 + 2^1
        return 0
    }
    
    static func parseTextStorageAttributesAsBitRep(content: NSTextStorage) -> [[Int]] {
        let attrCheckList = getAttrCheckList()
        
        // Initialize attrMap if it's nil (e.g., first call)
        if self.attrMap == nil {
            self.attrMap = [:]
            for i in 3..<attrCheckList.count { // Boolean attributes start at index 3
                if let typedAttr = attrCheckList[i] as? [NSAttributedString.Key: Bool] {
                    self.attrMap![typedAttr] = i
                }
            }
        }
        
        var rangeAttributesMap : [[Int]] = []
        
        content.enumerateAttributes(in: NSMakeRange(0, content.length), options: .longestEffectiveRangeNotRequired) {
            attributes, range, stop in
            
            var bitRep = 0
            for (key, value) in attributes {
                if key == NSAttributedString.Key.font, let font = value as? UIFont {
                    bitRep += getFontEncodingVal(font: font)
                } else if key == NSAttributedString.Key.strikethroughStyle {
                    bitRep += (1 << 2) // Strikethrough is at effective index 2 (after bold, italic)
                } else if let boolVal = value as? Bool {
                    // Check against our precomputed map for boolean attributes
                    if let mapIndex = self.attrMap?.first(where: { $0.key.keys.first == key && $0.key.values.first == boolVal })?.value {
                         bitRep += (1 << mapIndex)
                    }
                }
            }
            rangeAttributesMap.append([bitRep, range.location, range.length])
        }
        return rangeAttributesMap
    }
    
    static func generateAttributesFromEncoding(encode: Int) -> [NSAttributedString.Key: Any] {
        var currentEncode = encode // Use a mutable copy
        var attributesToBeApplied: [NSAttributedString.Key : Any] = [
            NSAttributedString.Key.font: TextViewHelper.getHelveticaNeueFont(isBold: false, isItalic: false),
            NSAttributedString.Key.paragraphStyle: TextViewHelper.getPlainParagraphStyle()
        ]
        
        let attrCheckList = getAttrCheckList()

        // Font determination (Bold/Italic)
        let isBoldEncoded = (currentEncode & (1 << 0)) != 0
        let isItalicEncoded = (currentEncode & (1 << 1)) != 0
        attributesToBeApplied[NSAttributedString.Key.font] = getHelveticaNeueFont(isBold: isBoldEncoded, isItalic: isItalicEncoded)

        // Strikethrough
        if (currentEncode & (1 << 2)) != 0 {
            if let strikethroughAttr = attrCheckList[2] as? [NSAttributedString.Key: Any] {
                 attributesToBeApplied.merge(strikethroughAttr) { (_, new) in new }
            }
        }
        
        // List Attributes (Numbered or Dash)
        let isNumberedListEncoded = (currentEncode & (1 << 3)) != 0 // Assuming bit 3 for NumberedListAttribute + NumberHeader
        let isDashListEncoded = (currentEncode & (1 << 5)) != 0 // Assuming bit 5 for DashListAttribute + DashHeader
                                                        // Need to map bits to attrCheckList indices carefully
                                                        // Index 3: numberHeaderAttr, Index 4: numberBodyAttr
                                                        // Index 5: dashHeaderAttr, Index 6: dashBodyAttr

        if isNumberedListEncoded {
            if let numberedHeader = attrCheckList[3] as? [NSAttributedString.Key: Any],
               let numberedBody = attrCheckList[4] as? [NSAttributedString.Key: Any] {
                attributesToBeApplied.merge(numberedHeader) { (_, new) in new }
                attributesToBeApplied.merge(numberedBody) { (_, new) in new }
                attributesToBeApplied[NSAttributedString.Key.paragraphStyle] = getBulletListParagraphStyle()
            }
        } else if isDashListEncoded { // Only one list type can be active
            if let dashHeader = attrCheckList[5] as? [NSAttributedString.Key: Any],
               let dashBody = attrCheckList[6] as? [NSAttributedString.Key: Any] {
                attributesToBeApplied.merge(dashHeader) { (_, new) in new }
                attributesToBeApplied.merge(dashBody) { (_, new) in new }
                attributesToBeApplied[NSAttributedString.Key.paragraphStyle] = getBulletListParagraphStyle()
            }
        }
        
        return attributesToBeApplied
    }
}
