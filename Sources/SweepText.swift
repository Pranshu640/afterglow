import AppKit
import CoreText

// The highlight draws its own copy of the line, so its font and row breaks
// have to match the SwiftUI text that reserves the space.
enum SweepText {
    static func styled(_ text:String,size:CGFloat)->NSAttributedString {
        NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:size,weight:.semibold),.foregroundColor:NSColor.white])
    }
    static func rows(_ text:NSAttributedString,width:CGFloat)->[NSRange] {
        let setter = CTTypesetterCreateWithAttributedString(text)
        var rows = [NSRange](), start = 0
        while start < text.length {
            let n = max(1,CTTypesetterSuggestLineBreak(setter,start,Double(width+1)))
            rows.append(NSRange(location:start,length:n))
            start += n
        }
        return rows
    }
}
