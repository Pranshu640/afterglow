import Foundation

struct Heard {let key:String, start:Double, end:Double, confidence:Double}

// Finds the words of the lyrics in what was recognized. The lyrics are known,
// so half-understood words still count when they fall in the right order.
enum Align {
    struct Match {var words = [Int:Double]();var offset = 0.0}

    #if QA
    static var unsure = 0.25
    #else
    private static let unsure = 0.25
    #endif

    static func likeness(_ a:String,_ b:String)->Double {
        if a == b {return 1}
        let x = Array(a),y = Array(b)
        guard x.count>=3,y.count>=3 else {return 0}
        var row = Array(0...y.count)
        for i in 1...x.count {
            var diagonal = row[0];row[0] = i
            for j in 1...y.count {
                let cost = min(row[j]+1,row[j-1]+1,diagonal+(x[i-1] == y[j-1] ? 0:1))
                diagonal = row[j];row[j] = cost
            }
        }
        let score = 1-Double(row[y.count])/Double(max(x.count,y.count))
        return score>=0.6 ? score*0.8:0
    }
    // `near` is the offset found earlier in the song, if there is one.
    static func match(_ heard:[Heard],_ words:[WordTimes.Word],near:Double?)->Match? {
        guard heard.count>=4,let first = heard.first,let last = heard.last else {return nil}
        let reach = near == nil ? 14.0:2.5, center = near ?? 0
        let low = first.start-center-reach-1, high = last.start-center+reach+1
        let slice = words.indices.filter {words[$0].time>=low && words[$0].time<=high}
        guard slice.count>=4 else {return nil}

        // Each likely pair votes for an offset. Common words vote less.
        var votes = [(Double,Double,Int)]()
        for (h,word) in heard.enumerated() {
            let pairs = slice.filter {words[$0].key == word.key && abs(word.start-words[$0].time-center)<=reach}
            for n in pairs {
                let weight = min(1,Double(word.key.count)/4)/Double(pairs.count).squareRoot()
                votes.append((word.start-words[n].time,weight,h))
            }
        }
        var best = 0.0, offset = center
        for (candidate,_,_) in votes {
            var backing = [Int:Double]()
            for (o,w,h) in votes where abs(o-candidate)<0.45 {backing[h] = max(backing[h] ?? 0,w*(1-abs(o-candidate)))}
            let score = backing.values.reduce(0,+)-abs(candidate-center)*0.04
            if score>best {best = score;offset = candidate}
        }
        guard best>=(near == nil ? 2.2+abs(offset)*0.1:1.2) else {return nil}

        // In-order matching, close to where each word is expected.
        let m = heard.count,n = slice.count
        var table = [Double](repeating:0,count:(m+1)*(n+1)), step = [UInt8](repeating:0,count:(m+1)*(n+1))
        for i in 1...m {
            for j in 1...n {
                let here = i*(n+1)+j, word = words[slice[j-1]]
                var value = table[here-(n+1)],move:UInt8 = 1
                if table[here-1]>value {value = table[here-1];move = 2}
                let drift = abs(heard[i-1].start-word.time-offset)
                if drift<1.8 {
                    let alike = likeness(heard[i-1].key,word.key)
                    if alike>0 {
                        let gain = table[here-(n+1)-1]+alike-drift*0.35
                        if gain>value {value = gain;move = 3}
                    }
                }
                table[here] = value;step[here] = move
            }
        }
        var pairs = [(Int,Int,Double)](), i = m,j = n
        while i>0 && j>0 {
            switch step[i*(n+1)+j] {
            case 3:pairs.append((i-1,slice[j-1],heard[i-1].start-words[slice[j-1]].time));i -= 1;j -= 1
            case 2:j -= 1
            default:i -= 1
            }
        }
        pairs.reverse()
        guard pairs.count>=4,pairs.count*10>=m*3 else {return nil}
        let middle = median(pairs.map(\.2))
        var result = Match(offset:middle)
        let taken = Set(pairs.map(\.1))
        for (k,pair) in pairs.enumerated() {
            // "Baby, baby": when only one was heard, it may be either. Take it only
            // if it fits its own place clearly better than the place of its twin.
            let near = pairs[max(0,k-3)...min(pairs.count-1,k+3)].filter {$0.1 != pair.1}.map(\.2)
            let local = near.count>=2 ? median(near):middle
            let own = abs(pair.2-local), start = heard[pair.0].start
            let rival = (max(0,pair.1-6)...min(words.count-1,pair.1+6)).contains { n in
                n != pair.1 && !taken.contains(n) && words[n].key == words[pair.1].key && abs(start-words[n].time-local)<own+unsure
            }
            if rival {continue}
            // Keep a word when its neighbours agree. A lone match far from its place is a coincidence.
            let beside = [k-1,k+1].contains {pairs.indices.contains($0) && abs(pairs[$0].1-pair.1)<=2 && abs(pairs[$0].2-pair.2)<0.6}
            if beside || abs(pair.2-middle)<0.35 {result.words[pair.1] = heard[pair.0].start}
        }
        return result.words.count>=4 ? result:nil
    }
    static func median(_ v:[Double])->Double {
        guard !v.isEmpty else {return 0}
        let s = v.sorted(),n = s.count
        return n%2 == 1 ? s[n/2]:(s[n/2-1]+s[n/2])/2
    }
}
