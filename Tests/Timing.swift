import Foundation

// Compares estimated word times with songs timed by hand. See timing.sh.
struct Reference:Decodable {let file:String, lines:[[Entry]]
    struct Entry:Decodable {let text:String,start:Double
        init(from d:Decoder) throws {var c = try d.unkeyedContainer();text = try c.decode(String.self);start = try c.decode(Double.self)}}
}
@main struct Timing {
    static func main() throws {
        let songs = try JSONDecoder().decode([Reference].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
        for (name,retime) in [("one timestamp per line, spread evenly",false),("syllables and pace",true)] {
            var errors = [Double]()
            for song in songs {
                let plain = song.lines.map {Line(time:$0[0].start,text:$0.map(\.text).joined(separator:" "))}
                let end = song.lines.last!.last!.start+4
                let score = Score(retime ? WordTimes.retimed(plain,duration:end):plain,duration:end)
                for word in score.words where word.ordinal>0 {
                    let line = song.lines[word.line]
                    if line.count == score.ranges[word.line].count {errors.append(word.start-line[word.ordinal].start)}
                }
            }
            report(name,errors)
        }
        // First play: the first part of the song was heard, the rest was not yet.
        var errors = [Double]()
        for song in songs {
            let plain = song.lines.map {Line(time:$0[0].start,text:$0.map(\.text).joined(separator:" "))}
            let end = song.lines.last!.last!.start+4, half = plain.count/3
            var heard = [Int:Double]()
            for (n,w) in WordTimes.words(plain,duration:end).enumerated() where w.line<half && song.lines[w.line].indices.contains(w.ordinal) {heard[n] = song.lines[w.line][w.ordinal].start}
            let score = Score(WordTimes.retimed(plain,duration:end,heard:heard),duration:end)
            for word in score.words where word.ordinal>0 && word.line>=half {
                let line = song.lines[word.line]
                if line.count == score.ranges[word.line].count {errors.append(word.start-line[word.ordinal].start)}
            }
        }
        report("after hearing the first third",errors)
    }
    static func report(_ name:String,_ errors:[Double]) {
        let size = errors.map(abs).sorted(),n = size.count
        print(String(format:"%@: median %.3f s, 90%% within %.2f s, %.0f%% within 0.15 s, bias %+.3f s, %d words",name,size[n/2],size[n*9/10],Double(size.filter {$0<0.15}.count)*100/Double(n),errors.sorted()[n/2],n))
    }
}
