import Foundation

// Estimate periodicity from changes in loudness, with one value every 10 ms.
// Only the last eight seconds of onset strength are needed.
struct TempoMeter {
    private var energy = [Double]()
    private var last = 0.0
    private var ticks = 0
    mutating func add(_ level:Double)->Double? {
        energy.append(max(0,level-last))
        last = level
        ticks += 1
        guard ticks % 100 == 0, energy.count>=400 else {return nil}
        if energy.count>800 {energy.removeFirst(energy.count-800)}
        var best = 0.20, winner = 0
        for lag in 32...85 {
            var dot = 0.0,x = 0.0,y = 0.0
            for i in lag..<energy.count {
                let a = energy[i],b = energy[i-lag]
                dot += a*b;x += a*a;y += b*b
            }
            let correlation = dot/sqrt(max(1e-10,x*y))
            let strength = correlation*(1-abs(50-Double(lag))*0.002)
            if strength>best {best = strength;winner = lag}
        }
        return winner == 0 ? nil:(6000/Double(winner)).rounded()
    }
}
