// mTRIM — synchronisation audio multicam par corrélation croisée (Accelerate / vDSP) sur les enveloppes sonores.
import Accelerate
import Foundation

enum MulticamSync {
    struct SyncResult: Sendable {
        var offsetSeconds: Double   // instant dans la piste = instant dans le maître + offsetSeconds
        var confidence: Double      // 0…1
    }

    /// Calcule le décalage optimal entre `master` et `track` dans une fenêtre ±maxLagSeconds (défaut ±30 s).
    static func align(master: LoudnessProfile, track: LoudnessProfile, maxLagSeconds: Double = 30.0) -> SyncResult {
        let a = normalizeZeroMean(master.envelope)
        let b = normalizeZeroMean(track.envelope)
        let nA = min(a.count, 12000) // jusqu'à 5 min d'enveloppe à 40 Hz (25 ms)
        let nB = min(b.count, 12000)
        guard nA > 20, nB > 20 else { return SyncResult(offsetSeconds: 0, confidence: 0) }

        let maxLag = min(Int(maxLagSeconds / LoudnessProfile.hop), min(nA, nB) / 2)
        var bestLag = 0
        var bestScore: Float = -1

        for lag in -maxLag ... maxLag {
            let aStart = max(0, lag)
            let bStart = max(0, -lag)
            let len = min(nA - aStart, nB - bStart)
            if len < 40 { continue }

            var dot: Float = 0
            a.withUnsafeBufferPointer { ap in
                b.withUnsafeBufferPointer { bp in
                    vDSP_dotpr(ap.baseAddress! + aStart, 1, bp.baseAddress! + bStart, 1, &dot, vDSP_Length(len))
                }
            }
            let score = dot / Float(len)
            if score > bestScore {
                bestScore = score
                bestLag = lag
            }
        }

        // a[i + lag] ≈ b[i] : la piste a démarré `lag` après le maître, donc son temps est en retard d'autant.
        let offset = -Double(bestLag) * LoudnessProfile.hop
        let conf = min(max(Double(bestScore) * 1.4, 0), 1)
        return SyncResult(offsetSeconds: offset, confidence: conf)
    }

    private static func normalizeZeroMean(_ x: [Float]) -> [Float] {
        guard !x.isEmpty else { return [] }
        var mean: Float = 0
        vDSP_meanv(x, 1, &mean, vDSP_Length(x.count))
        var negMean = -mean
        var centered = [Float](repeating: 0, count: x.count)
        vDSP_vsadd(x, 1, &negMean, &centered, 1, vDSP_Length(x.count))
        var sqSum: Float = 0
        vDSP_svesq(centered, 1, &sqSum, vDSP_Length(x.count))
        let std = sqrt(sqSum / Float(x.count))
        guard std > 1e-5 else { return centered }
        var invStd = 1 / std
        var out = [Float](repeating: 0, count: x.count)
        vDSP_vsmul(centered, 1, &invStd, &out, 1, vDSP_Length(x.count))
        return out
    }
}
