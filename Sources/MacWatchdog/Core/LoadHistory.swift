import Foundation

/// The last ten minutes of load values (60 samples, one every 10 seconds).
struct LoadHistory {
    private(set) var samples: [Double] = []
    let capacity: Int

    init(capacity: Int = 60) { self.capacity = capacity }

    mutating func push(_ value: Double) {
        samples.append(value)
        if samples.count > capacity { samples.removeFirst(samples.count - capacity) }
    }
}
