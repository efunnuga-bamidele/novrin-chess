import ChessCore
import Foundation
let t = Date(); print(Position.start.perft(5), Date().timeIntervalSince(t))
let t2 = Date(); print(try! Position(fen:"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1").perft(5), Date().timeIntervalSince(t2))
