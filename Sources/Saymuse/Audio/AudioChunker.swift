import Foundation

/// Splits long recordings at pauses into pieces short enough for one Whisper window.
enum AudioChunker {
    /// Pieces are at most `maxSeconds` long, cut at the quietest moment in the last part of
    /// each piece (a pause between words or sentences), so no word is cut in half.
    static func split(_ samples: [Float], sampleRate: Int, maxSeconds: Double = 24, searchFrom: Double = 14) -> [[Float]] {
        let maxLen = Int(maxSeconds * Double(sampleRate))
        guard samples.count > maxLen else { return [samples] }

        let frame = sampleRate / 50   // 20 ms frames
        var pieces: [[Float]] = []
        var start = 0
        while samples.count - start > maxLen {
            let searchStart = start + Int(searchFrom * Double(sampleRate))
            let searchEnd = start + maxLen - frame
            var bestCut = searchEnd
            var bestEnergy = Float.greatestFiniteMagnitude
            // Score each candidate by the energy around it (±100 ms), so the cut lands in a pause.
            var i = searchStart
            while i < searchEnd {
                let lo = max(start, i - 5 * frame), hi = min(samples.count, i + 5 * frame)
                var sum: Float = 0
                for j in lo..<hi { sum += samples[j] * samples[j] }
                let energy = sum / Float(hi - lo)
                if energy < bestEnergy { bestEnergy = energy; bestCut = i }
                i += frame
            }
            pieces.append(Array(samples[start..<bestCut]))
            start = bestCut
        }
        // Fold a very short tail into the previous piece if it still fits; otherwise keep it.
        let tail = Array(samples[start...])
        if tail.count < sampleRate, let last = pieces.last, last.count + tail.count <= Int(29.5 * Double(sampleRate)) {
            pieces[pieces.count - 1] = last + tail
        } else {
            pieces.append(tail)
        }
        return pieces
    }
}
