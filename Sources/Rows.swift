import AppKit

// Breaks the lyrics into short rows, and the rows into pages, before anything
// moves. A word always has its place, so nothing shifts when the next one comes.
struct Row {
    let words:Range<Int>, line:Int, centers:[Double], widths:[Double], width:Double
}
final class Rows {
    private(set) var rows = [Row](), pages = [Range<Int>]()
    private(set) var rowOf = [Int](), pageOf = [Int]()
    private static var known = [String:Double]()
    // Widths are in ems.
    static func width(_ text:String)->Double {
        if let w = known[text] {return w}
        let line = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:100,weight:.heavy),.kern:-2.2])
        let w = Double(line.size().width)/100
        if known.count>4000 {known.removeAll()}
        known[text] = w
        return w
    }
    init(_ score:Score,caps:Bool,widest:Double,tallest:Int) {
        let space = 0.27
        for (line,range) in score.ranges.enumerated() where !range.isEmpty {
            let widths = range.map {Self.width(caps ? score.words[$0].text.uppercased():score.words[$0].text)}
            let total = widths.reduce(0,+)+space*Double(widths.count-1)
            // Even rows look better than a full one with a word left over.
            let count = max(1,Int((total/widest).rounded(.up))), aim = total/Double(count)
            var start = 0, first = rows.count
            var sum = 0.0
            func close(_ end:Int) {
                var x = 0.0,centers = [Double]()
                for k in start..<end {centers.append(x+widths[k]/2);x += widths[k]+space}
                let w = x-space
                rows.append(Row(words:range.lowerBound+start..<range.lowerBound+end,line:line,centers:centers.map {$0-w/2},widths:Array(widths[start..<end]),width:w))
                rowOf += Array(repeating:rows.count-1,count:end-start)
                start = end;sum = 0
            }
            for k in widths.indices {
                let more = sum+widths[k]+(k>start ? space:0)
                if k>start && (more>widest || more-aim>aim-sum) {close(k);sum = widths[k]} else {sum = more}
            }
            close(widths.count)
            // Split the rows of this line into pages of about the same height.
            let n = rows.count-first, parts = (n+tallest-1)/tallest
            for p in 0..<parts {
                let end = first+(n-(first-(rows.count-n)))/(parts-p)
                pages.append(first..<end)
                pageOf += Array(repeating:pages.count-1,count:rows[first..<end].reduce(0) {$0+$1.words.count})
                first = end
            }
        }
    }
}
