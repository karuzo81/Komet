import Foundation

// Game counters are nonnegative. At the machine limit keep playing without wrapping.
private extension Int {
    func addingCapped(_ amount: Int) -> Int {
        let (sum, overflow) = addingReportingOverflow(amount)
        return overflow ? .max : sum
    }
}

struct Point: Equatable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }

    static func + (a: Self, b: Self) -> Self { Point(a.x + b.x, a.y + b.y) }
    static func - (a: Self, b: Self) -> Self { Point(a.x - b.x, a.y - b.y) }
    static func * (v: Self, d: Double) -> Self { Point(v.x * d, v.y * d) }
    func dot(_ v: Self) -> Double { x * v.x + y * v.y }
    var length: Double { hypot(x, y) }
    var unit: Self { self * (1 / max(length, 1e-10)) }
    func bounced(_ normal: Self) -> Self { self - normal * (2 * dot(normal)) }

    // A downward drag acts like a slingshot. An upward drag points directly at the target.
    var shotDirection: Self {
        let v = y > 0 ? self * -1 : self
        return Point(v.x, min(v.y, -abs(v.x) * 0.125, -0.001)).unit
    }
}

struct Aim {
    let translation: Point
    let aboveBoard: Bool

    init(translation: Point, localY: Double) {
        self.translation = translation
        aboveBoard = localY <= 0
    }

    var shot: Point? { !aboveBoard && translation.length > 10 ? translation : nil }
}

struct Tile: Codable, Equatable {
    static let halfSide = 44.0
    let col: Int
    var row: Int
    private(set) var hp: Int  // Zero marks an extra ball.
    static let colorPeriod = 10_000
    // Interpolate the distance in HP, not the hue. This also handles 10,001 -> 10,000.
    private var pendingDamage = 0.0
    private enum CodingKeys: String, CodingKey { case col, row, hp }

    var shade: Double {
        guard hp > 0 else { return 0 }
        let index = Double((hp - 1) % Self.colorPeriod) + pendingDamage
        return 1 + index.truncatingRemainder(dividingBy: Double(Self.colorPeriod))
    }
    var isFading: Bool { pendingDamage > 0 }

    mutating func hit() {
        pendingDamage += 1
        hp -= 1
    }

    mutating func fade(decay: Double) {
        pendingDamage *= decay
        if pendingDamage < 0.001 { pendingDamage = 0 }
    }
    init(_ col: Int, _ row: Int, _ hp: Int) { self.col = col; self.row = row; self.hp = hp }
    var center: Point { Point(50 + Double(col) * 100, 50 + Double(row) * 100) }
}

struct Round: Codable, Equatable {
    static let columns = 7
    static let spawnRow = 1   // Zero-based. Leave the top lane open for bank shots.
    static let playableRows = 8

    var level = 1
    var count = 1
    var start = Game.width / 2
    var tiles = makeRow(level: 1)
    var lost: Bool { tiles.contains { $0.hp > 0 && $0.row >= Self.playableRows } }

    static func makeRow(level: Int) -> [Tile] {
        var rng = SystemRandomNumberGenerator()
        return makeRow(level: level, using: &rng)
    }

    static func makeRow<R: RandomNumberGenerator>(level: Int, using rng: inout R) -> [Tile] {
        var positions = (0..<columns).shuffled(using: &rng)
        var row: [Tile] = []
        if level > 1 { row.append(Tile(positions.removeLast(), spawnRow, 0)) }
        let blockCount = level == 1 ? 5 : Int.random(in: 2...min(5, 3 + level / 8), using: &rng)
        for col in positions.prefix(blockCount) {
            let doubled = level.isMultiple(of: 10) && Bool.random(using: &rng)
            row.append(Tile(col, spawnRow, doubled ? level.addingCapped(level) : level))
        }
        return row
    }

    // Older saves used the top lane. Move the board only as far as the first empty
    // row, so loading a save never pushes a live block across the loss line.
    mutating func freeTopLane() {
        guard !lost, tiles.contains(where: { $0.row == 0 }) else { return }
        if let gap = (1..<Self.playableRows).first(where: { row in
            !tiles.contains { $0.row == row }
        }) {
            for i in tiles.indices where tiles[i].row < gap { tiles[i].row += 1 }
            return
        }
        // A full old board holds at most 48 tiles, leaving room in the 49 new cells.
        var slots = (Self.spawnRow..<Self.playableRows).flatMap { row in
            (0..<Self.columns).compactMap { col in
                tiles.contains { $0.row == row && $0.col == col } ? nil : (col, row)
            }
        }
        for i in tiles.indices where tiles[i].row == 0 {
            guard !slots.isEmpty else { break }
            let (col, row) = slots.removeFirst()
            tiles[i] = Tile(col, row, tiles[i].hp)
        }
    }

    mutating func descend() {
        for i in tiles.indices { tiles[i].row += 1 }
        tiles.removeAll { $0.hp == 0 && $0.row >= Self.playableRows }
        guard !lost else { return }
        level = level.addingCapped(1)
        tiles += Self.makeRow(level: level)
    }
}

struct Ball {
    var position: Point
    var direction: Point
    private var horizontalBounces = 0
    // The only geometry change during a volley is the removal of tiles.
    var tilesAtPrediction = -1
    var predictedHit = Game.Hit(distance: 0, normal: Point(0,0))

    init(position: Point, direction: Point) {
        self.position = position
        self.direction = direction
    }

    mutating func bounce(off normal: Point) {
        tilesAtPrediction = -1
        direction = direction.bounced(normal).unit
        // Allow only floating-point roundoff around a perfectly horizontal path.
        guard abs(direction.y) <= 1e-12 else {
            horizontalBounces = 0
            return
        }
        horizontalBounces += 1
        guard horizontalBounces >= 3 else { return }
        let angle = 3.0 * Double.pi / 180
        let candidate = Point(direction.x < 0 ? -cos(angle) : cos(angle), sin(angle))
        // Never rotate a grazing reflection back into its contact surface.
        guard candidate.dot(normal) > 1e-8 else { return }
        direction = candidate
        horizontalBounces = 0
    }
}

struct Spark {
    var position: Point
    var velocity: Point
    let shade: Double
    var life = 0.36
}

struct Game {
    static let width = 100.0 * Double(Round.columns)
    // The ninth row is reserved for launching and catching balls.
    static let height = 100.0 * Double(Round.playableRows + 1)
    static let radius = 11.0, floor = height - radius
    static let speed = 1130.0, gap = 0.085
    enum Phase { case ready, firing, descending, over }
    enum Event { case shot, hit, burst, bonus, land, save, gameOver }
    var round: Round
    private(set) var phase: Phase
    private(set) var balls: [Ball] = []
    private(set) var sparks: [Spark] = []
    private(set) var waiting = 0
    private(set) var firstReturn: Double?
    private(set) var drop = 0.0
    private(set) var events: [Event] = []
    private(set) var bonusText: Point?
    private(set) var bonusTime = 0.0
    private var launch = Point(0, -1)
    private var untilNext = 0.0
    private var gained = 0
    private var pickups: [Point] = []
    var origin: Point { Point(round.start, Self.floor) }
    var total: Int { round.count.addingCapped(gained) }
    // Pickups join the next volley. Only count balls that have yet to launch.
    var shotsLeft: Int { phase == .firing ? waiting : round.count }
    var openingHint: Point? {
        guard round.level == 1, let block = round.tiles.first(where: { $0.hp > 0 }) else { return nil }
        return block.center - origin
    }

    init(_ snapshot: Round = Round()) {
        round = snapshot
        phase = snapshot.lost ? .over : .ready
    }

    struct Hit {
        var distance: Double
        var normal: Point
        var tile: Int?
    }

    // Sweep the ball centre against the offset faces and four circular corners.
    // Preview and actual flight use the same intersection calculations.
    func nextHit(from p: Point, along d: Point) -> Hit {
        let r = Self.radius
        var best = Hit(distance: .infinity, normal: Point(0, 0))
        func consider(_ t: Double, _ n: Point, _ index: Int? = nil) {
            guard t >= -1e-7, t < best.distance else { return }
            best = Hit(distance: max(0, t), normal: n, tile: index)
        }
        if d.x < 0 { consider((r - p.x) / d.x, Point(1, 0)) }
        if d.x > 0 { consider((Self.width - r - p.x) / d.x, Point(-1, 0)) }
        if d.y < 0 { consider((r - p.y) / d.y, Point(0, 1)) }
        if d.y > 0 { consider((Self.floor - p.y) / d.y, Point(0, -1)) }
        let half = Tile.halfSide
        let sx = d.x > 0 ? -1.0 : 1.0
        let sy = d.y > 0 ? -1.0 : 1.0
        for i in round.tiles.indices {
            let tile = round.tiles[i]
            if tile.hp == 0 { continue }
            let q = p - tile.center
            // Cull blocks outside the swept segment before checking the four corners.
            if abs(q.x + d.x * best.distance * 0.5) > half + r + abs(d.x) * best.distance * 0.5 ||
               abs(q.y + d.y * best.distance * 0.5) > half + r + abs(d.y) * best.distance * 0.5 { continue }
            if abs(d.x) > 1e-10 {
                let t = (sx * (half + r) - q.x) / d.x
                if abs(q.y + d.y * t) <= half { consider(t, Point(sx, 0), i) }
            }
            if abs(d.y) > 1e-10 {
                let t = (sy * (half + r) - q.y) / d.y
                if abs(q.x + d.x * t) <= half { consider(t, Point(0, sy), i) }
            }
            for x in [-half, half] {
                for y in [-half, half] {
                    let rel = q - Point(x, y)
                    let b = rel.dot(d)
                    if b >= 0 { continue }
                    let discriminant = b * b - rel.dot(rel) + r * r
                    if discriminant <= 0 { continue }
                    let t = -b - sqrt(discriminant)
                    let n = rel + d * t
                    if n.x * x >= 0 && n.y * y >= 0 { consider(t, n.unit, i) }
                }
            }
        }
        return best
    }

    func guideEnd(_ direction: Point) -> Point {
        let d = direction.shotDirection
        return origin + d * nextHit(from: origin, along: d).distance
    }

    mutating func shoot(_ direction: Point) {
        guard phase == .ready, direction.length > 0 else { return }
        phase = .firing
        launch = direction.shotDirection
        firstReturn = nil
        waiting = round.count
        pickups = round.tiles.filter { $0.hp == 0 }.map(\.center)
        untilNext = 0
        events = [.shot]
    }

    private mutating func burst(_ c: Point, shade: Double) {
        for _ in 0..<10 {
            let angle = Double.random(in: 0...2 * .pi)
            let v = Point(cos(angle), sin(angle)) * Double.random(in: 55...240)
            sparks.append(Spark(position: c, velocity: v, shade: shade))
        }
    }

    // A ball stays in play until its centre reaches the floor on a downward flight.
    mutating func advance(_ ball: inout Ball, by dt: Double) -> Bool {
        var remaining = Self.speed * dt
        for _ in 0..<12 {
            let p = ball.position, d = ball.direction
            if ball.tilesAtPrediction != round.tiles.count {
                ball.predictedHit = nextHit(from: p, along: d)
                ball.tilesAtPrediction = round.tiles.count
            }
            let hit = ball.predictedHit
            let travel = min(remaining, hit.distance)
            ball.position = p + d * travel
            if let i = hit.tile, hit.distance <= remaining {
                let impactShade = round.tiles[i].shade
                round.tiles[i].hit()
                if round.tiles[i].hp == 0 {
                    let destroyed = round.tiles.remove(at: i)
                    burst(destroyed.center, shade: impactShade)
                    events.append(.burst)
                } else { events.append(.hit) }
            }
            for i in pickups.indices.reversed() {
                let c = pickups[i]
                if abs(c.x - p.x) > travel + 40 || abs(c.y - p.y) > travel + 40 { continue }
                let t = max(0, min(travel, (c - p).dot(d)))
                if (p + d * t - c).length <= 40 {
                    round.tiles.removeAll { $0.hp == 0 && $0.center == c }
                    pickups.remove(at: i)
                    gained += 1
                    bonusText = c
                    bonusTime = 0.65
                    burst(c, shade: 0)
                    events.append(.bonus)
                }
            }
            if hit.distance > remaining {
                ball.predictedHit.distance -= travel
                break
            }
            if d.y > 0 && ball.position.y >= Self.floor - 1e-6 { return false }
            remaining -= hit.distance
            ball.bounce(off: hit.normal)
            if remaining <= 1e-7 { break }
        }
        return true
    }

    private mutating func finish() {
        round.start = firstReturn ?? round.start
        firstReturn = nil
        round.count = total
        gained = 0
        round.descend()
        drop = 1
        phase = .descending
        events.append(.save)
    }

    // Apply just once per displayed frame, independent of the physics multiplier.
    mutating func updateColors(_ frameTime: Double) {
        let decay = exp(-frameTime / 0.085)
        for i in round.tiles.indices where round.tiles[i].isFading {
            round.tiles[i].fade(decay: decay)
        }
    }

    mutating func update(_ dt: Double) {
        events.removeAll(keepingCapacity: true)
        bonusTime = max(0, bonusTime - dt)
        for i in sparks.indices {
            sparks[i].position = sparks[i].position + sparks[i].velocity * dt
            sparks[i].velocity.y += 400 * dt
            sparks[i].life -= dt
        }
        sparks.removeAll { $0.life <= 0 }
        if phase == .descending {
            drop = max(0, drop - dt / 0.26)
            if drop == 0 {
                sparks.removeAll()
                bonusTime = 0
                phase = round.lost ? .over : .ready
                if round.lost { events.append(.gameOver) }
            }
            return
        }
        guard phase == .firing else { return }
        untilNext -= dt
        while waiting > 0 && untilNext <= 0 {
            balls.append(Ball(position: origin, direction: launch))
            waiting -= 1
            untilNext += Self.gap
        }
        var keep = 0
        for i in balls.indices {
            var ball = balls[i]
            if advance(&ball, by: dt) {
                balls[keep] = ball
                keep += 1
            } else if firstReturn == nil {
                firstReturn = min(Self.width - Self.radius, max(Self.radius, ball.position.x))
                events.append(.land)
            }
        }
        balls.removeLast(balls.count - keep)
        if balls.isEmpty && waiting == 0 { finish() }
    }
}
