import Foundation

// Most synced lyrics carry one timestamp per line. This works out when each
// word is sung: from words heard in the audio when there are any, and from
// syllables and the pace of the song everywhere else.
enum WordTimes {
    struct Word {
        let key:String, line:Int, ordinal:Int, weight:Double
        let fraction:Double
        var time:Double
    }
    static func key(_ s:Substring)->String {
        String(s.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:nil).unicodeScalars.filter {CharacterSet.alphanumerics.contains($0)}.map(Character.init))
    }
    static func syllables(_ key:String)->Int {
        let vowels = Set("aeiouy")
        var n = 0, inside = false
        for c in key {
            let v = vowels.contains(c)
            if v && !inside {n += 1}
            inside = v
        }
        if n>1 && key.hasSuffix("e") && !key.hasSuffix("le") && !key.hasSuffix("ee") {n -= 1}
        if n>1 && key.hasSuffix("ed") && !key.hasSuffix("ted") && !key.hasSuffix("ded") {n -= 1}
        return max(1,n)
    }
    // Fitted on hand-timed songs from the open AMLL database.
    private static let base = 1.0, hold = 2.5, longest = 1.8, reach = 0.6
    #if QA
    static var tail = 1.0, squeeze = 0.35
    #else
    private static let tail = 1.0, squeeze = 0.35
    #endif

    // A line rarely lasts until the next one starts. The tightest lines give
    // the pace of the song, and that says how long the others really take.
    static func pace(_ lines:[Line])->Double {
        var rates = [Double]()
        for (a,b) in zip(lines,lines.dropFirst()) where !Score.isBreak(a.text) {
            let gap = b.time-a.time
            if gap>0.2 {rates.append(gap/total(a.text))}
        }
        guard !rates.isEmpty else {return 0.3}
        rates.sort()
        return min(0.6,max(0.1,rates[Int(Double(rates.count)*0.06)]))
    }
    private static func total(_ text:String)->Double {
        text.split(whereSeparator:{$0.isWhitespace}).reduce(hold) {$0+base+Double(syllables(key($1)))}
    }
    static func span(_ text:String,gap:Double,pace:Double)->Double {
        let own = total(text)*pace
        guard gap>0, own<gap else {return gap>0 ? gap:own}
        return own+(min(gap,own*longest)-own)*reach
    }
    static func words(_ lines:[Line],duration:Double)->[Word] {
        let pace = pace(lines)
        var result = [Word]()
        for (i,line) in lines.enumerated() where !Score.isBreak(line.text) {
            let chars = Double(line.text.count)
            let next = i+1<lines.count ? lines[i+1].time:max(duration,line.time+12)
            let span = span(line.text,gap:next-line.time,pace:pace), all = total(line.text)
            var sum = 0.0
            for (k,token) in line.text.split(whereSeparator:{$0.isWhitespace}).enumerated() {
                let key = key(token), weight = base+Double(syllables(key))
                let fraction = Double(line.text.distance(from:line.text.startIndex,to:token.startIndex))/chars
                let time = line.cues.isEmpty ? line.time+sum/all*span:line.moment(fraction,until:next)
                result.append(Word(key:key,line:i,ordinal:k,weight:weight,fraction:fraction,time:time))
                sum += weight
            }
        }
        return result
    }

    // Two heard words that leave no room for the words between them can't both be
    // right. Drop the one that disagrees with the rest of the line.
    static func agreed(_ marks:[(Int,Double)],_ weights:[Double],_ rate:Double)->[(Int,Double)] {
        var kept = marks
        while kept.count>1 {
            guard let k = kept.indices.dropFirst().first(where:{
                let need = weights[kept[$0-1].0..<kept[$0].0].reduce(0,+)*rate
                return kept[$0].1-kept[$0-1].1<max(0.05*Double(kept[$0].0-kept[$0-1].0),need*squeeze)
            }) else {break}
            func strain(_ i:Int)->Double {
                let sum = weights[0..<kept[i].0].reduce(0,+)
                return Align.median(kept.indices.filter {$0 != i}.map { j in
                    abs((kept[i].1-kept[j].1)-(sum-weights[0..<kept[j].0].reduce(0,+))*rate)
                })
            }
            kept.remove(at:strain(k)>=strain(k-1) ? k:k-1)
        }
        return kept
    }

    // Rebuild the lines with a timestamp on every word. `heard` holds the time
    // of each word that was recognized, `shift` moves the ones that were not.
    static func retimed(_ lines:[Line],duration:Double,heard:[Int:Double] = [:],shift:Double = 0)->[Line] {
        let words = words(lines,duration:duration)
        guard !words.isEmpty else {return lines}
        let pace = pace(lines)
        var ranges = [Int:Range<Int>]()
        for (n,w) in words.enumerated() {ranges[w.line] = (ranges[w.line]?.lowerBound ?? n)..<(n+1)}
        // A chorus is usually sung the same way each time.
        var spoken = [String:[(Int,Double)]]()
        for (_,r) in ranges {
            let known = r.filter {heard[$0] != nil}
            guard known.count*10 >= r.count*6, known.count>=2 else {continue}
            let text = r.map {words[$0].key}.joined(separator:" ")
            if (spoken[text]?.count ?? 0)<known.count {spoken[text] = known.map {($0-r.lowerBound,heard[$0]!)}}
        }
        // Lines that were heard also show how fast this singer really goes.
        var rates = [Double]()
        for (_,r) in ranges {
            let known = r.filter {heard[$0] != nil}
            guard known.count>=3,let a = known.first,let b = known.last else {continue}
            let weight = (a..<b).reduce(0) {$0+words[$1].weight}
            if heard[b]!>heard[a]! {rates.append((heard[b]!-heard[a]!)/weight)}
        }
        let tempo = rates.count>=3 ? min(0.8,max(0.08,rates.sorted()[rates.count/2])):nil
        var out = lines
        var starts = lines.map {$0.time+shift}
        var plan = [Int:[Double]](), ends = [Int:Double]()
        for (i,r) in ranges {
            var marks = [(Int,Double)]()
            for n in r {if let t = heard[n] {marks.append((n-r.lowerBound,t))}}
            let base = words[r.lowerBound].time+shift
            if marks.isEmpty, let twin = spoken[r.map {words[$0].key}.joined(separator:" ")], let first = twin.first {
                // Line up the borrowed phrasing with this line's own start.
                let origin = base+(words[r.lowerBound+first.0].time-words[r.lowerBound].time)
                marks = twin.map {($0.0,origin+$0.1-first.1)}
            }
            marks = agreed(marks,r.map {words[$0].weight},tempo ?? pace)
            var times = r.map {words[$0].time+shift}
            if marks.isEmpty,let tempo,lines[i].cues.isEmpty {
                let own = r.reduce(0) {$0+words[$1].weight}*tempo
                let gap = i+1<lines.count ? lines[i+1].time-lines[i].time:own
                let rate = gap>0.2 && gap<own ? gap/own*tempo:tempo
                var at = base
                for k in times.indices {times[k] = at;at += words[r.lowerBound+k].weight*rate}
                ends[i] = at+hold*0.5*rate
            }
            if let first = marks.first {
                var prefix = [0.0]
                for n in r {prefix.append(prefix.last!+words[n].weight)}
                let known = marks.count>1 ? (marks.last!.1-first.1)/max(0.1,prefix[marks.last!.0]-prefix[first.0]):(tempo ?? pace)
                let usual = tempo ?? pace, rate = min(usual*2.2,max(usual*0.5,known))
                if first.0>0 {
                    // Trust the published start unless the singer got there first.
                    let begin = min(first.1-0.08*Double(first.0),max(base,first.1-prefix[first.0]*rate*1.6))
                    for k in 0..<first.0 {times[k] = begin+(first.1-begin)*prefix[k]/prefix[first.0]}
                }
                for (a,b) in zip(marks,marks.dropFirst()) {
                    for k in a.0..<b.0 {times[k] = a.1+(b.1-a.1)*(prefix[k]-prefix[a.0])/max(0.1,prefix[b.0]-prefix[a.0])}
                }
                let last = marks.last!
                for k in last.0..<r.count {times[k] = last.1+(prefix[k]-prefix[last.0])*rate*tail}
                ends[i] = times.last!+(words[r.upperBound-1].weight+hold)*rate
            }
            for k in times.indices.dropFirst() {times[k] = max(times[k],times[k-1]+0.03)}
            plan[i] = times;starts[i] = times[0]
        }
        for i in starts.indices.dropFirst() {starts[i] = max(starts[i],starts[i-1])}
        for (i,r) in ranges {
            let next = i+1<starts.count ? starts[i+1]:max(duration,starts[i]+12)
            let close = next>starts[i] ? next:Double.infinity
            var times = plan[i]!
            // Late words never spill into the next line.
            let limit = close-0.05
            if let end = times.last, end>limit, limit>starts[i], end>starts[i] {
                times = times.map {starts[i]+($0-starts[i])*(limit-starts[i])/(end-starts[i])}
            }
            times[0] = max(0,starts[i])
            for k in times.indices.dropFirst() {times[k] = max(times[k],times[k-1])}
            let natural = ends[i] ?? times[0]+span(lines[i].text,gap:close.isFinite ? close-times[0]:12,pace:pace)
            var cues = r.enumerated().map {Line.Cue(time:times[$0.offset],fraction:words[$0.element].fraction)}
            cues.append(Line.Cue(time:min(close,max(times.last!+0.12,natural)),fraction:1))
            out[i] = Line(time:times[0],text:lines[i].text,cues:cues)
        }
        for i in out.indices where ranges[i] == nil {out[i].time = max(0,starts[i])}
        return out
    }
}

extension Line {
    // When the highlight reaches a point in the line.
    func moment(_ fraction:Double,until next:Double)->Double {
        var a = Cue(time:time,fraction:0)
        for cue in cues {
            if cue.fraction>=fraction-0.0001 {
                let part = (fraction-a.fraction)/max(0.0001,cue.fraction-a.fraction)
                return a.time+(cue.time-a.time)*min(1,max(0,part))
            }
            a = cue
        }
        let end = sweepEnd(until:next)
        return a.time+(end-a.time)*(fraction-a.fraction)/max(0.0001,1-a.fraction)
    }
}
