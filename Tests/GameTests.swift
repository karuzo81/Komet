import Foundation

@main
struct Tests {
    struct SeededRandom: RandomNumberGenerator {
        var state: UInt64 = 123456789
        mutating func next() -> UInt64 {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return state
        }
    }

    static func checkRows() {
        var rng = SeededRandom()
        for level in 1...501 {
            var layouts = Set<[Int]>()
            var outcomes = Set<String>()
            for _ in 0..<128 {
                let tiles = Round.makeRow(level: level, using: &rng)
                let blocks = tiles.filter { $0.hp > 0 }
                precondition(tiles.count - blocks.count == (level == 1 ? 0 : 1))
                precondition(tiles.allSatisfy { $0.row == 1 && (0..<7).contains($0.col) })
                precondition(Set(tiles.map(\.col)).count == tiles.count)
                layouts.insert(blocks.map(\.col).sorted())
                for block in blocks {
                    precondition(block.hp == level || (level % 10 == 0 && block.hp == 2 * level))
                }
                let doubled = blocks.filter { $0.hp == 2 * level }.count
                outcomes.insert(doubled == 0 ? "none" : doubled == blocks.count ? "all" : "some")
            }
            precondition(layouts.count > 1)
            precondition(outcomes == (level % 10 == 0 ? ["none", "some", "all"] : ["none"]))
        }
        var round = Round(level: 499, tiles: [Tile(2, 1, 7)])
        round.descend()
        precondition(round.level == 500 && round.tiles.contains(Tile(2, 2, 7)))
        precondition(round.tiles.filter { $0.row == 1 }.allSatisfy { [0,500,1000].contains($0.hp) })
        print("Runden 1–501: Verteilung, Blockwerte und alle Verdopplungsfälle OK")
    }

    static func checkTopLane() {
        var bank = Game(Round(tiles: [Tile(6,1,2)]))
        bank.shoot(Point(0.28, -1))
        for _ in 0..<180 {
            bank.update(1.0 / 180)
            if bank.events.contains(.hit) { break }
        }
        precondition(bank.round.tiles[0].hp == 1)
        precondition(bank.balls[0].position.y <= 95 && bank.balls[0].direction.y < 0)
        complete(&bank)

        var old = Round(tiles: [Tile(1,0,1), Tile(2,1,1), Tile(1,7,3)])
        old.freeTopLane()
        precondition(old.tiles == [Tile(1,1,1), Tile(2,2,1), Tile(1,7,3)])
        let full = (0..<8).flatMap { row in (0..<6).map { Tile($0, row, row + 1) } }
        var packed = Round(level: 100, tiles: full)
        packed.freeTopLane()
        precondition(!packed.lost && packed.tiles.allSatisfy { (1...7).contains($0.row) })
        precondition(packed.tiles.map(\.hp) == full.map(\.hp))
        precondition(Set(packed.tiles.map { $0.row * 7 + $0.col }).count == 48)
        print("Freie obere Zeile, Treffer von oben und alte Spielstände OK")
    }

    static func checkLargeValues() throws {
        var rng = SeededRandom()
        for level in [100_000, 1_000_000_000, Int.max - 7, Int.max] {
            let tiles = Round.makeRow(level: level, using: &rng)
            for block in tiles where block.hp != 0 {
                let double = level > Int.max / 2 ? Int.max : 2 * level
                precondition(block.hp == level || block.hp == double)
            }
        }
        var limit = Game(Round(level: .max, count: .max, tiles: [Tile(3, 5, 0)]))
        limit.shoot(Point(0, -1))
        for _ in 0..<60 { limit.update(1.0/180) }
        precondition(limit.total == Int.max && limit.round.tiles.isEmpty)
        limit.round.descend()
        precondition(limit.round.level == Int.max && limit.round.count == Int.max)
        let data = try JSONEncoder().encode(limit.round)
        let saved = try JSONDecoder().decode(Round.self, from: data)
        precondition(saved == limit.round)

        let strength = 1_000_000_000
        let count = 1000
        var game = Game(Round(level: strength, count: count, tiles: [Tile(3,1,strength)]))
        game.shoot(Point(0, -1))
        for _ in 0..<(90*180) {
            game.update(1.0/180)
            if game.phase == .ready { break }
        }
        precondition(game.phase == .ready && game.round.level == strength + 1)
        for _ in 0..<90 { game.updateColors(1.0 / 60) }
        let damaged = game.round.tiles.first { $0.col == 3 && $0.row == 2 }!
        precondition(damaged.hp == strength - count && damaged.shade == 9_000)
        let restored = try JSONDecoder().decode(Tile.self, from: JSONEncoder().encode(damaged))
        precondition(restored == damaged)
        print("1.000 Bälle, 1 Milliarde Trefferpunkte, Int.max und Speicherformat OK")
    }

    static func checkVolley() {
        // The second ball must fly through the block destroyed by the first one.
        var game = Game(Round(count: 2, tiles: [Tile(3,5,1), Tile(3,3,0), Tile(3,1,7)]))
        game.shoot(Point(0, -1))
        complete(&game)
        precondition(game.round.count == 3)
        let remaining = game.round.tiles.first { $0.row == 2 }!
        precondition(remaining.hp == 6 && remaining.shade == 7)
        print("Zerstörte Blöcke und Folgetreffer OK")
    }

    static func checkAimAndCounter() {
        let drag = Point(0,-150)
        precondition(Aim(translation: drag, localY: -10).shot == nil)
        precondition(Aim(translation: drag, localY: 0).shot == nil)
        precondition(Aim(translation: Point(2, 4), localY: 60).shot == nil)
        precondition(Aim(translation: Point(12, 72), localY: 520).shot == Point(12, 72))
        var game = Game(Round(count: 12, tiles: [Tile(3, 5, 0)]))
        precondition(game.shotsLeft == 12)
        game.shoot(Aim(translation: drag, localY: 30).shot!)
        game.update(1.0/180)
        precondition(game.shotsLeft == 11)
        for _ in 0..<60 { game.update(1.0/180) }
        precondition(game.total == 13 && game.round.count == 12 && game.shotsLeft == 8)
        for _ in 0..<120 { game.update(1.0/180) }
        precondition(game.shotsLeft == 0 && game.phase == .firing)
        complete(&game)
        precondition(game.shotsLeft == 13 && game.round.count == 13)
        print("Abbruch am oberen Rand, Schusszähler und Bonusball OK")
    }

    static func checkFades() throws {
        var game = Game(Round(tiles: [Tile(3,1,5), Tile(4,1,0)]))
        game.round.tiles[0].hit()
        precondition(game.round.tiles[0].hp == 4 && game.round.tiles[0].shade == 5)
        game.updateColors(1.0 / 60)
        let intermediate = game.round.tiles[0].shade
        precondition(intermediate > 4 && intermediate < 5)
        for _ in 0..<3 { game.round.tiles[0].hit() }
        precondition(game.round.tiles[0].shade == intermediate)
        let saved = try JSONEncoder().encode(game.round)
        let loaded = try JSONDecoder().decode(Round.self, from: saved)
        precondition(loaded.tiles[0].hp == 1 && loaded.tiles[0].shade == 1)
        var previous = intermediate
        for _ in 0..<90 {
            game.updateColors(1.0 / 60)
            let current = game.round.tiles[0].shade
            precondition(current <= previous && previous - current < 0.75)
            previous = current
        }
        precondition(game.round.tiles[0].shade == 1 && game.round.tiles[1].shade == 0)
        precondition(game.round == loaded)
        for hp in 1...10_000 {
            precondition(Tile(0,1,hp).shade == Double(hp))
            precondition(Tile(0,1,hp + 10_000).shade == Double(hp))
        }
        var wrap = Tile(0,1,10_001)
        wrap.hit()
        precondition(wrap.shade == 1)
        wrap.fade(decay: 0.75)
        precondition(wrap.shade == 10_000.75)
        wrap.fade(decay: 0)
        precondition(wrap.shade == 10_000)
        for strength in [10_000, 20_000, Int.max] {
            var large = Game(Round(tiles: [Tile(1,1,strength)]))
            let start = large.round.tiles[0].shade
            var last = start
            for frame in 1...300 {
                for _ in 0..<2 { large.round.tiles[0].hit() }
                large.updateColors(1.0/60)
                let shade = large.round.tiles[0].shade
                precondition(shade < last && last - shade < 2.01)
                if frame == 32 { precondition(abs(shade - start) > 0.75) }
                last = shade
            }
        }
        print("Sanfte Farbverläufe, schnelle Folgetreffer und Spielstand OK")
    }

    static func checkLongFlights() {
        let dt = 1.0 / 180
        // Close off the top lane so a ball cannot physically return for 25 s.
        var game = Game(Round(tiles: (0..<7).map { Tile($0,1,10_000) }))
        var ball = Ball(position: Point(350,55), direction: Point(0,-1))
        for _ in 1...(25 * 180) {
            precondition(game.advance(&ball, by: dt))
            precondition((10.999...99).contains(ball.position.y))
            precondition(ball.position.x == 350 && ball.direction.x == 0)
        }
        game.round.tiles.removeAll()
        // Even a very shallow incline must survive repeated wall hits and long flights.
        for slope in [-0.001, 0.001] {
            let direction = Point(1,slope).unit
            var shallow = Ball(position: Point(350,400), direction: direction)
            for _ in 0..<(25 * 180) {
                precondition(game.advance(&shallow, by: dt))
                precondition(abs(shallow.direction.y - direction.y) < 1e-12)
            }
        }
        var horizontal = Ball(position: Point(350,400), direction: Point(1,0))
        for _ in 0..<(2 * 180) { precondition(game.advance(&horizontal, by: dt)) }
        precondition(abs(horizontal.direction.y - sin(3 * Double.pi / 180)) < 1e-12)
        for initial in [ball, horizontal] {
            var flying = initial
            var landed = false
            for _ in 0..<(20 * 180) {
                if !game.advance(&flying, by: dt) {
                    precondition(abs(flying.position.y - Game.floor) < 1e-6)
                    landed = true
                    break
                }
            }
            precondition(landed)
        }
        print("Nur waagerechte Abpraller korrigiert, lange Flüge und Landung OK")
    }

    #if DEBUG
    static func checkStressTest() {
        let board = Round(level: 10_000, count: 10_000, tiles: [
            Tile(0,1,10_000), Tile(1,1,20_000), Tile(2,1,10_000), Tile(3,1,0), Tile(4,1,20_000), Tile(6,1,10_000),
            Tile(0,2,9999), Tile(2,2,8874), Tile(4,2,9999), Tile(5,2,9923),
            Tile(1,3,7683), Tile(2,3,9998), Tile(5,3,8752), Tile(6,3,9998),
            Tile(0,4,6451), Tile(4,4,9928), Tile(5,4,8775),
            Tile(1,5,5392), Tile(6,5,7606)
        ])
        var game = Game(board)
        precondition(game.round.level == 10_000 && game.total == 10_000)
        game.shoot(Point(0.05, -1))
        var peak = 0
        for _ in 0..<(880 * 180) {
            game.update(1.0 / 180)
            peak = max(peak, game.balls.count)
            if game.phase == .ready { break }
        }
        precondition(game.phase == .ready && game.round.level == 10_001)
        precondition(game.round.count == 10_001 && game.waiting == 0 && game.balls.isEmpty)
        print("Runde 10.000 abgeschlossen, maximal \(peak) Bälle gleichzeitig")
    }
    #endif

    static func complete(_ game: inout Game) {
        for _ in 0..<9000 {
            game.update(1.0 / 180)
            if game.phase == .ready || game.phase == .over { return }
        }
        fatalError("Runde endet nicht")
    }

    static func main() throws {
        checkRows()
        checkTopLane()
        try checkLargeValues()
        checkVolley()
        checkAimAndCounter()
        checkLongFlights()
        try checkFades()
        #if DEBUG
        checkStressTest()
        #endif
        var g = Game()
        precondition(g.round.level == 1 && g.round.tiles.count == 5 && g.round.count == 1)
        precondition(g.round.tiles.allSatisfy { $0.row == 1 && $0.hp == 1 })
        let aim = g.openingHint!
        let target = g.round.tiles.first!
        precondition(abs(g.guideEnd(aim).y - 205) < 0.0001)
        precondition((aim.shotDirection - (aim * -1).shotDirection).length < 0.0001)
        g.shoot(aim)
        complete(&g)
        precondition(g.round.level == 2 && g.round.count == 1)
        precondition(!g.round.tiles.contains { $0.col == target.col && $0.row == 2 })
        precondition(g.round.tiles.filter { $0.row == 2 }.count == 4)
        var pickup = Game(Round(tiles: [Tile(3, 3, 0), Tile(3, 1, 1)]))
        precondition(pickup.guideEnd(Point(0, -1)) == Point(350, 205))
        pickup.shoot(Point(0, -1))
        complete(&pickup)
        precondition(pickup.round.count == 2)
        let decoded = try JSONDecoder().decode(Round.self, from: JSONEncoder().encode(g.round))
        precondition(decoded == g.round)
        print("Zielen, Bonusball, Zerstörung, Rundenwechsel, Spielstand OK")

        var r = Round()
        r.tiles = [Tile(3, 5, 2)]
        let impact = Game(r).nextHit(from: Point(200, 700), along: Point(1,-1).unit)
        precondition(impact.tile == 0 && abs(impact.normal.x + sqrt(0.5)) < 1e-6)
        var direct = Game(r)
        direct.shoot(Point(0,-1))
        for _ in 0..<84 { direct.update(1.0/180) }
        precondition(direct.round.tiles.count == 1 && direct.round.tiles[0].hp == 1)
        complete(&direct)
        precondition(direct.round.start == 350 && direct.round.level == 2)
        print("Ecke, Trefferpunkte, Bodenrückkehr OK")

        r.tiles = []
        let slope = 0.23
        var wall = Game(r)
        precondition(abs(wall.guideEnd(Point(slope, -1)).y - Game.radius) < 1e-6)
        precondition(wall.guideEnd(Point(1, -1)) == Point(689, 550))
        precondition(wall.guideEnd(Point(-1, -1)) == Point(11, 550))
        wall.shoot(Point(slope, -1))
        complete(&wall)
        precondition(abs(wall.round.start - (2*689-350-2*878*slope)) < 1e-6)
        var first = Game(Round(count: 3, tiles: [Tile(3,5,1)]))
        first.shoot(Point(0.05,-1))
        complete(&first)
        precondition(abs(first.round.start - 378.4) < 0.0001)
        print("Wandreflexion, erster Rückkehrer OK")

        var almost = Round(tiles: [Tile(0,6,2), Tile(1,7,0)])
        almost.descend()
        precondition(!almost.lost && almost.tiles.contains(Tile(0,7,2)))
        precondition(!almost.tiles.contains { $0.row >= 8 })
        var final = Game(almost)
        final.shoot(Point(0,-1))
        complete(&final)
        precondition(final.round.tiles.contains(Tile(0,8,2)))
        precondition(final.phase == .over && Game(final.round).phase == .over)
        print("Spielende OK")
        for angle in -80...80 {
            var game = Game()
            game.shoot(Point(Double(angle)/10, -1))
            complete(&game)
            precondition(game.round.level == 2 && (11...689).contains(game.round.start))
            precondition(game.round.tiles.filter { $0.row == 1 && $0.hp == 0 }.count == 1)
        }
        print("161 Schussrichtungen OK")
    }
}
