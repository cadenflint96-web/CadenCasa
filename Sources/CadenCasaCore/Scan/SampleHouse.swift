import Foundation

/// A made-up house, as the scanner would see it. The simulator has no LiDAR, so it scans this one, and the tests measure it.
/// Every number is the inside face of a wall.
public enum SampleHouse {
    /// Rooms of one level in the order they are walked. A closet on level 1 is left out on purpose.
    public static func rooms(level: Int) -> [ScannedRoom] {
        func room(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ ceiling: Double, _ saw: Set<Sighting>) -> ScannedRoom {
            ScannedRoom(outline: [SketchPoint(x0, y0), SketchPoint(x1, y0), SketchPoint(x1, y1), SketchPoint(x0, y1)], ceiling: ceiling, saw: saw)
        }
        if level > 1 {
            return [room(0, 0, 13.17, 14.02, 8, [.bed, .tv]), room(13.57, 5.41, 21.52, 14.02, 8, [.toilet, .tub, .sink]),
                    room(13.57, 0, 21.52, 5.03, 6.8, []), room(0, 14.42, 12.21, 23.6, 8, [.sofa, .tv]),
                    room(12.61, 18.32, 21.52, 23.6, 8, [.toilet, .tub, .sink]), room(0, 24, 10.52, 35.08, 8, [.bed]),
                    room(10.92, 24, 21.52, 35.08, 8, [.table, .chair])]
        }
        // the bath's ceiling was not scanned: its walls end at 6.2 ft, where the camera stopped looking
        var bath = room(12.83, 20.02, 17.62, 27.31, 6.2, [.toilet, .tub, .sink])
        bath.ceilingSeen = false
        return [room(0, 0, 15.82, 14.6, 9, [.sofa, .tv]), room(16.22, 0, 27.04, 14.6, 9, [.stove, .refrigerator, .sink]),
                room(18.02, 15, 27.04, 27.31, 9, [.bed]), room(0, 15, 12.43, 27.31, 9, [.bed]), bath]
    }
}
