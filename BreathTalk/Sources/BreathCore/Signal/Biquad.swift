import Foundation

/// One second-order IIR section (RBJ audio-EQ cookbook), direct form I.
public struct Biquad: Sendable {
    private let b0, b1, b2, a1, a2: Double
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    public init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }

    /// Butterworth low-pass when `q` is 1/√2.
    public static func lowPass(cutoff: Double, sampleRate: Double, q: Double = 1 / 2.0.squareRoot()) -> Biquad {
        let w0 = 2 * Double.pi * cutoff / sampleRate
        let cosw = cos(w0)
        let alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        return Biquad(
            b0: (1 - cosw) / 2 / a0,
            b1: (1 - cosw) / a0,
            b2: (1 - cosw) / 2 / a0,
            a1: -2 * cosw / a0,
            a2: (1 - alpha) / a0
        )
    }

    /// Butterworth high-pass when `q` is 1/√2.
    public static func highPass(cutoff: Double, sampleRate: Double, q: Double = 1 / 2.0.squareRoot()) -> Biquad {
        let w0 = 2 * Double.pi * cutoff / sampleRate
        let cosw = cos(w0)
        let alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        return Biquad(
            b0: (1 + cosw) / 2 / a0,
            b1: -(1 + cosw) / a0,
            b2: (1 + cosw) / 2 / a0,
            a1: -2 * cosw / a0,
            a2: (1 - alpha) / a0
        )
    }

    public mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }

    /// Puts the filter in its steady state for a constant input, so the first output has no step transient.
    public mutating func prime(_ value: Double) {
        // A high-pass's DC gain is 0: primed, its output starts at 0.
        let dcGain = (b0 + b1 + b2) / (1 + a1 + a2)
        x1 = value; x2 = value
        y1 = value * dcGain; y2 = value * dcGain
    }

    /// Magnitude response at `frequency`.
    public func gain(at frequency: Double, sampleRate: Double) -> Double {
        let w = 2 * Double.pi * frequency / sampleRate
        let nr = b0 + b1 * cos(w) + b2 * cos(2 * w)
        let ni = -(b1 * sin(w) + b2 * sin(2 * w))
        let dr = 1 + a1 * cos(w) + a2 * cos(2 * w)
        let di = -(a1 * sin(w) + a2 * sin(2 * w))
        return ((nr * nr + ni * ni) / (dr * dr + di * di)).squareRoot()
    }
}
