/// Made by `ChessLab`, see docs/design.md. The numbers in front stay: solved puzzles are remembered by them.
enum PuzzleList {
    static let text = """
    1|mate1|1|1k2K3/1p6/p4q1p/P7/7b/8/8/8 b - - 4 50|f6e7
    2|mate1|1|1k6/1p1K4/p6p/P5q1/7b/8/8/8 b - - 2 49|g5e7
    3|mate1|1|2k5/8/8/p4q1p/7K/4p3/8/1n6 b - - 0 72|f5g4
    4|win|1|2r1k2r/pp2R3/3p4/7p/2PP4/4PP2/PP2K2P/8 b k - 0 21|e8e7
    5|mate1|1|3k4/7R/3K4/8/8/8/8/8 w - - 13 79|h7h8
    6|mate1|1|3k4/8/3p4/4p1b1/2p5/3q4/8/4K3 b - - 6 53|g5h4
    7|mate1|1|6k1/8/5PK1/8/8/7Q/5P2/8 w - - 7 73|h3c8
    8|mate1|1|8/1R6/4P3/8/2KB4/k7/8/8 w - - 1 88|b7a7
    9|mate1|1|8/3k1b2/8/5p2/5P2/2p1K3/4p3/3q4 b - - 1 53|e2e1q
    10|win|1|8/3kn3/8/P1p1Q2p/4P3/N6P/1P3P1q/4KB2 b - - 1 28|h2e5
    11|mate1|1|8/7p/p7/4k2P/8/1P6/r6P/2rR3K b - - 2 35|c1d1
    12|mate1|1|8/8/7p/3pk3/3n4/3K4/2p5/1q6 b - - 1 68|c2c1q
    13|mate1|1|8/kp1K4/p4q1p/P7/7b/8/8/8 b - - 6 51|f6c6
    14|mate1|1|8/kpK5/p7/P5bp/8/8/3q4/8 b - - 1 56|d2d8
    15|win|1|R7/6p1/6k1/8/r7/5K2/8/8 w - - 0 60|a8a4
    16|mate1|1|k1r5/1pBR3p/p4p2/2p1p3/P1P5/KP6/7P/1q6 b - - 3 42|b1a1
    17|win|1|r2r2k1/pp1b1pp1/n3p2p/2p5/2P2b2/P1qP1N1P/3Q2P1/3RKB1R w K - 0 19|d2c3
    18|mate1|1|4k3/8/3p4/p1pbb3/8/3KP3/7r/8 b - - 7 51|c5c4
    19|win|1|4r1k1/R2r1pp1/1p1ppn1p/4p2P/4P1P1/2P2B2/5P2/2Q1K3 b - - 2 29|d7a7
    20|mate1|1|6k1/5p1p/4p3/2pp2p1/6P1/4P2P/r4P2/q2BKQ2 b - - 1 24|a1c3
    21|mate1|1|8/3k4/2p5/8/2bq4/8/2Kp4/8 b - - 5 62|d2d1q
    22|mate1|1|4r2k/6pp/b2NR3/2pp4/3p4/P2P1P1P/1rP3P1/R2K4 w - - 0 25|e6e8
    23|mate1|1|r7/7p/3k4/1p4p1/1P6/5b2/1r6/6K1 b - - 4 45|a8a1
    24|mate1|1|8/3k4/8/3P1p1b/2p1p3/1q2P3/p4P2/2K5 b - - 1 34|b3c3
    25|win|1|rn2k1nr/pp2qp1p/2p5/3pN1P1/1b4bP/8/P1PPP3/RNBQKB1R w KQkq - 1 8|e5g4
    26|mate1|1|8/3k4/8/3P1p1b/2p1p3/4P3/pK3P2/3q4 b - - 3 35|a2a1q
    27|mate1|1|8/7p/1R4p1/3kpb2/8/3p1P1r/5PK1/4q3 b - - 9 44|e1h1
    28|mate1|1|6k1/1R2Q3/4N3/3Pp2p/4q3/6PK/r6P/8 b - - 1 42|e4g4
    29|win|1|r1bqkb1r/ppppp2p/2n3p1/5pQ1/2P1nP2/3PP3/PP4PP/RNB1KBNR b KQkq - 0 6|e4g5
    30|mate1|1|r1bqkbnr/ppppp3/5ppp/5P1Q/1n2P3/8/P1PP2PP/RNB1KBNR w KQkq - 0 6|h5g6
    31|mate1|1|1r5k/4N3/3p1r2/2p3Bp/p1P5/3Q1P2/6PP/6KR w - - 0 25|g5f6
    32|mate1|1|2kr4/2p1n2p/p4pp1/4p3/1P2P1P1/p1n2P1b/2P4P/2K5 b - - 0 27|d8d1
    33|mate1|1|5k2/2R5/8/R4N2/4P3/8/p1r3P1/3b2K1 w - - 10 49|a5a8
    34|mate1|1|7k/2R4p/5Np1/5pP1/3P4/B7/3PPK2/1r6 w - - 3 37|c7h7
    35|mate1|1|7r/3bkq2/Q1n1p1p1/p2pPp2/2PP1P1r/N2B4/P6P/2R3RK b - - 0 26|h4h2
    36|mate1|1|8/1p2kp2/p4n2/P4Pr1/3p4/7K/8/1r6 b - - 1 42|b1h1
    37|win|1|Qnbqk2r/3pn1pp/1p1p4/p4p2/3Pp3/2P4N/PP2PPPP/R3KB1R w KQk - 0 10|a8b8
    38|mate1|1|rn2k1nr/pp3p2/2p5/3p2P1/1b4pP/2P5/PB1PP3/RN1QKB1q b Qkq - 1 12|h1h4
    39|mate1|1|1r5k/p1pb2p1/p6p/2P5/8/8/P1PP3P/R1K1Qr2 b - - 2 27|f1e1
    40|mate1|1|1rb1k2r/2p1n3/p3p3/2P4p/2N2P2/P2P4/6PP/q3R2K b k - 1 23|a1e1
    41|mate1|1|2r1kb2/2p1ppp1/p1n5/1p1n4/1P1Pp1b1/P3P3/1QP5/R1K1B1qB b - - 3 21|g1e1
    42|mate1|1|1k4r1/5p2/7p/pq6/1b5P/4PB2/R1Q2P2/3K2R1 b - - 0 27|g8g1
    43|win|1|1rb1n2r/1p1k3p/pP2p1qQ/3pP3/5PP1/2P1PK2/2P5/R1B4R w - - 3 22|h6g6
    44|win|1|rq3rk1/p1n1p1bp/3pp1p1/8/5B2/2P2PPP/PQ1R4/R3K1N1 b Q - 0 18|b8b2
    45|mate1|1|5r2/8/p1R1Bp2/1p4pp/k2B1P2/2P2KP1/P6P/7R w - - 0 32|c6a6
    46|mate1|1|r3kb1r/pp1n3p/n1p3p1/3P4/6P1/2NPp1q1/PPP3B1/R4KNR b kq - 1 14|g3f2
    47|mate1|1|r4rk1/3b1p1p/p2p1bp1/1ppPp3/2P4P/1PNPq1P1/P6K/1R1Q3R b - - 1 21|e3f2
    48|win|1|1k6/1p4p1/3p1q2/2p1p3/2PPP3/PR5r/8/1K4Q1 b - - 0 47|h3b3
    49|win|1|r1b1k1r1/1p3q1p/p2p2pb/2pPnp2/4P2P/1PN1B3/P1P1B1pR/R2QK1N1 w Qq - 4 17|e3h6
    50|win|1|5r2/8/8/4N3/4kP1P/8/5K1P/8 b - - 0 50|f8f4 f2g3 e4e5
    51|mate1|1|8/4k1p1/4bn1p/5p2/5P1P/6P1/r7/1rR1K3 b - - 19 45|b1c1
    52|mate1|1|r2q1rk1/1pp2ppp/p7/3Pp3/4n3/P4nPb/PR1PN2P/2BQR2K b - - 3 17|e4f2
    53|mate1|2|r3k2r/pp2ppbp/n1pq4/5b2/2PP2nP/N4NP1/P2BP3/R2QKB1R b KQkq - 0 13|d6g3
    54|mate2|2|3B4/8/1p1p4/p1p1k3/4PP2/2P3K1/1q5r/8 b - - 0 44|e5e4 c3c4 b2g2
    55|win|2|4r3/R1p4p/2Pk3p/8/1P1N2P1/2r2P2/6K1/8 w - - 0 48|d4b5 d6c6 b5c3
    56|mate2|2|4k3/2R5/2p5/3p4/8/3b3q/8/6K1 b - - 3 48|h3g3 g1h1 d3e4
    57|mate2|2|2k5/2N1PR2/8/8/3B1PK1/3q4/P7/8 w - - 0 52|e7e8q c8b7 e8a8
    58|mate2|2|4k3/6R1/2p5/3p4/8/3bP3/5q2/7K b - - 1 46|d3e4 g7g2 f2g2
    59|win|2|7k/4P2p/6p1/K7/5q2/P6P/7P/4R3 b - - 0 48|f4d2 a5b5 d2e1
    60|mate2|2|8/6P1/7p/6k1/3Q2p1/8/4KP2/8 w - - 3 49|g7g8q g5f5 g8g4
    61|win|2|2r2k2/8/pp4p1/3p1p2/P2p1B2/8/P1B5/3K3R w - - 0 31|h1h8 f8f7 h8c8
    62|mate2|2|4k3/4P3/8/2P1Q3/p7/8/1R2K2B/7r w - - 2 43|b2b8 e8f7 e7e8q
    63|mate2|2|6k1/1R6/1pp2R2/8/1K1P1P1p/1PB2P1P/8/8 w - - 1 36|f6c6 b6b5 c6c8
    64|mate2|2|6r1/p7/8/R6p/3k4/3p1KP1/3Pr3/8 b - - 4 40|g8f8 a5f5 f8f5
    65|mate2|2|8/3k1b2/2pq4/8/8/8/2Kp4/8 b - - 1 60|d2d1q c2b2 d6b4
    66|mate2|2|4r1r1/2pk4/1B1p4/pP1R1p2/P7/2P3p1/7p/7K b - - 0 47|e8e1 h1g2 h2h1q
    67|mate2|2|6k1/1R6/4Nq2/3Pp2p/1Q2P3/6P1/2r2PKP/8 b - - 0 36|f6f2 g2h3 f2h2
    68|mate2|2|8/1k6/R3Q3/8/8/8/6K1/8 w - - 5 55|e6c6 b7b8 a6a8
    69|mate2|2|8/6B1/8/2PQ3p/1P4kP/8/4K3/8 w - - 3 58|d5f3 g4h4 g7f6
    70|mate2|2|1n2kb2/2p4R/8/8/3p1qP1/8/4P3/4KB2 b - - 1 33|f8b4 e1d1 f4d2
    71|mate2|2|2k1r3/1p4R1/3Kn1np/p7/2P3bP/1P4P1/1B6/8 b - - 2 36|e8d8 g7d7 d8d7
    72|mate2|2|r1q3kr/4Qp2/1p3n1p/2pp4/5P2/p1PP1pPR/P1P2P2/B4R1K b - - 0 26|c8h3 h1g1 h3g2
    73|mate2|2|2r5/3R3p/p7/4k2P/8/1P6/r6P/7K b - - 0 34|c8c1 d7d1 c1d1
    74|mate2|2|8/1r5p/p4k2/P4P2/P2pPP1P/3Pb1r1/4K3/8 b - - 0 33|b7b2 e2d1 g3g1
    75|mate2|2|2b1k3/1Q2bp1r/p2p3n/B5p1/2P1P2p/1P1B1P1P/6PR/6K1 w - - 7 41|b7c8 e7d8 c8d8
    76|mate2|2|3k4/1p2Rp2/p4n2/P4Pr1/3p4/8/7K/1r6 b - - 5 41|d8e7 h2h3 b1h1
    77|win|2|r3kb2/pp1b1p2/n1p1pnp1/3p4/2PP1B2/1P1N1P2/P2NP2q/R2QKB2 b Qq - 3 13|h2h4 d3f2 h4f4
    78|mate2|2|1r3r1k/p1pb2p1/p3p2p/2P5/8/4Q3/P1PP3P/R1K5 b - - 2 25|f8f1 e3e1 f1e1
    79|mate2|2|6k1/2R4p/6p1/3N1pP1/3P4/B7/3PPK2/1r6 w - - 1 36|d5f6 g8h8 c7h7
    80|mate2|2|1n1q4/4k1nQ/3p2p1/3B2P1/2p5/8/P2B3P/5KNR w - - 3 30|h7g7 e7e8 g7f7
    81|mate2|2|2r1kb2/3r4/3p1p2/pQ4pp/R1P1q3/2BP1p2/2P4K/8 b - - 0 36|e4e2 h2g1 e2g2
    82|mate2|2|5r1k/4N2p/p2nN3/5p2/1p6/1Q3P2/3PK1PP/7r w - - 3 29|b3b2 f8f6 b2f6
    83|win|2|8/3R4/k7/3P4/7R/8/7K/q7 b - - 2 52|a1e5 h2h3 e5f5 h3g3 f5d7
    84|mate2|3|8/6b1/6k1/1p1qp1p1/p5P1/P1P2P1r/1PN5/6K1 b - - 0 31|d5f3 b2b3 h3h1
    85|mate2|3|8/6kp/2p3p1/1bn5/7P/P1P5/3r1p2/1K2b3 b - - 1 43|b5d3 b1a1 c5b3
    86|mate2|3|7k/1p4Rp/6p1/pr3p2/3Bp2P/8/1PNK4/4R3 w - - 3 34|g7g6 b5e5 d4e5
    87|mate2|3|r2q1rk1/1pp2ppp/p7/3Pp1n1/4n3/P5Pb/PR1PN2P/2BQR1K1 b - - 1 16|g5f3 g1h1 e4f2
    88|mate2|3|2kr4/1p4pp/p7/R6P/2p5/2P2b2/1n1r4/6K1 b - - 3 32|d2g2 g1f1 d8d1
    89|mate2|3|2k5/2N1P2R/8/8/3BKP2/8/Pp1P4/8 w - - 0 46|e7e8q c8b7 e8a8
    90|mate2|3|8/6kp/2p3p1/1bn2p2/8/P1P4P/3r4/1K2b3 b - - 0 38|b5d3 b1a1 c5b3
    91|mate2|3|8/7p/1R4p1/3kpb2/7r/3p1PK1/5P2/4q3 b - - 7 43|h4h3 g3g2 e1h1
    92|win|3|R7/8/3n2k1/6p1/6Pp/7P/5K2/8 w - - 0 50|a8a6 g6f6 a6d6
    93|mate2|3|8/2pk3p/3b4/2p3p1/3pK1RP/p1q5/P1P2P2/6r1 b - - 5 37|c3c2 e4f3 c2d3
    94|mate2|3|R5Q1/8/b7/1p1p1k2/p7/3p4/P1P1N1B1/4K3 w - - 1 36|a8f8 f5e5 g8d5
    95|mate2|3|4r1k1/1p1Rn3/p5pp/2q5/2N5/P3PP1b/1R2QP2/6K1 b - - 0 31|c5g5 g1h1 g5g2
    96|mate2|3|1rb1k2r/2p1n3/p3p3/2P4p/2Nq1P2/P2PR3/6PP/R6K b k - 0 22|d4a1 e3e1 a1e1
    97|mate2|3|3k4/8/8/5p1b/2p2P2/5q2/3Kp3/8 b - - 3 46|e2e1q d2e1 f3e2
    98|mate2|3|8/1k6/p1p1p3/P1P5/1P1q4/7r/4K3/8 b - - 0 50|d4b2 e2d1 h3h1
    99|win|3|r1bqkbnr/pp3p2/3p1n1p/2pBp1p1/4P1P1/2NP3N/PPP2P1P/R1BQK2R b KQkq - 0 8|c8g4 f2f3 g4h3
    100|mate2|3|1k6/8/p1p1p3/2P5/PP1q4/7r/4K3/8 b - - 1 49|d4b2 e2d1 h3h1
    101|mate2|3|1r6/4k1p1/4bn1p/2R2p2/5P1P/6P1/r7/4K3 b - - 17 44|b8b1 c5c1 b1c1
    102|mate2|3|5rkr/ppN2pp1/8/2b1R2p/P1P5/3Q1b1P/3n1P1K/q7 b - - 1 22|a1e5 h2g1 e5g3
    103|mate2|3|8/8/8/8/4k3/7K/1r6/8 b - - 25 97|e4f4 h3h4 b2h2
    104|mate2|3|8/6B1/8/1PP4Q/7P/4k3/8/4K3 w - - 1 63|h5g4 e3d3 g4e2
    105|mate2|3|4k3/4P3/8/2P5/8/p7/R3K2Q/8 w - - 0 45|h2e5 e8d7 e7e8q
    106|mate2|3|3k4/8/8/3K4/6Q1/8/8/8 w - - 36 76|d5d6 d8e8 g4g8
    107|mate3|3|8/8/4k3/2p5/8/3P3K/1r3p2/8 b - - 1 52|f2f1q h3g3 b2g2 g3h3 f1h1
    108|mate2|3|8/4R3/6p1/7p/5PkP/4p1P1/4N1K1/8 w - - 12 52|e7e5 g6g5 e5g5
    109|mate2|3|8/8/2q3p1/4K3/7k/8/1p6/8 b - - 3 69|b2b1q e5d4 b1e4
    110|mate2|3|6k1/8/7P/5Q2/3K4/8/8/8 w - - 1 74|f5f6 g8h7 f6g7
    111|mate2|3|8/3k1b2/2pq4/8/8/3p4/8/3K4 b - - 9 59|d6h2 d1c1 h2c2
    112|mate2|3|8/5R2/8/k7/3BP3/3K4/8/8 w - - 19 84|d3c4 a5a4 f7a7
    113|mate2|3|8/3k4/8/5p1b/2p2P2/5q2/2K1p3/8 b - - 1 45|e2e1q c2b2 f3b3
    114|mate2|3|8/8/1p6/3k4/8/4q3/2p4K/8 b - - 1 72|c2c1q h2g2 c1g1
    115|mate2|3|8/7P/8/3K4/8/4Q3/8/5k2 w - - 1 85|h7h8q f1g2 h8h3
    116|mate2|3|1k4r1/5pr1/7p/pq6/1b5P/4PB2/R1Q2P2/3K3R b - - 1 26|g7g1 h1g1 g8g1
    117|mate2|3|8/1k6/p1p5/P1P1p3/1q6/5r2/7K/8 b - - 1 53|b4g4 h2h1 f3h3
    118|mate3|3|7Q/4k3/8/4N3/3K4/8/8/8 w - - 1 83|h8g7 e7e6 g7f7 e6d6 f7d7
    119|mate2|3|2k5/8/8/8/4R2P/2P1P1p1/4B1K1/3R4 w - - 3 39|e4e7 c8b8 d1d8
    120|mate2|3|r3k1r1/1p5p/p7/P4P2/3p4/P2PbP2/4P1BP/5KR1 b - - 4 25|a8c8 h2h3 c8c1
    121|mate3|3|8/6k1/4Q3/7P/3K4/8/8/8 w - - 1 72|h5h6 g7h7 e6f6 h7g8 f6g7
    122|mate2|3|2k5/8/4R3/3R4/7P/2P1P1p1/4B1K1/8 w - - 7 41|e6e7 c8b8 d5d8
    123|mate2|3|8/P3k3/5p2/KP6/4q3/4b1p1/5p2/8 b - - 0 58|f2f1q b5b6 e3d2
    124|mate3|3|R7/8/6kp/8/3bK1P1/5Q2/8/8 w - - 0 55|a8g8 g6h7 f3f7 d4g7 f7g7
    125|mate2|3|r6k/3q2pp/2p5/2P1R1p1/p2P4/2Q3P1/PP3r1P/5bRK b - - 3 27|f2h2 h1h2 d7h3
    126|mate2|3|rn1k4/1p3p1p/p1p5/3p1b2/PP6/2RP1PP1/2P1rP1P/6KR b - - 0 17|f5h3 d3d4 e2e1
    127|mate3|3|8/6k1/R6p/8/3bK1P1/5Q2/8/8 w - - 2 56|e4d4 h6h5 f3b7 g7f8 a6a8
    128|mate2|3|5b2/5k2/p5p1/2p3P1/P1n1p3/2P2q2/7P/4K3 b - - 0 27|f8g7 h2h3 g7c3
    129|mate2|4|1k1r3r/p4b2/1nQ3p1/p2p1p1p/N4P1P/N1P5/1P4PR/3K1B2 w - - 1 28|a4c5 a7a6 c6b7
    130|mate3|4|2k5/5nR1/8/5p2/4p1pP/2P1P3/4B3/3R2K1 w - - 3 35|g7f7 g4g3 e2a6 c8b8 d1d8
    131|mate3|4|r3k1r1/1p5p/p7/P4P2/3p1b2/P2P1P2/4PKBP/6R1 b - - 2 24|f4e3 f2e1 a8c8 h2h3 c8c1
    132|mate3|4|4k3/3bbp1r/p1Qp3n/B5p1/2P1P2p/1P1B1P1P/6PR/6K1 w - - 9 42|c6a8 d7c8 a8c8 e7d8 c8d8
    133|win|4|r4rk1/p1p2p1p/bp2p1pb/3pq2n/7P/NPPPP1P1/P1Q1BP2/1RB2RK1 w - - 2 14|d3d4 e5g7 e2a6
    134|mate3|4|5r1k/4Nn1p/p7/5p2/1p3N2/1Q3P2/3PK1PP/7r w - - 1 28|b3b2 f7e5 b2e5 f8f6 e5f6
    135|mate3|4|2bk4/1Q2bp1r/p2p3n/6p1/2P1P2p/1PBB1P1P/6PR/6K1 w - - 5 40|c3a5 d8e8 b7c8 e7d8 c8d8
    136|mate3|4|6k1/1R6/4N3/3Pp2p/1Q2P3/6PK/r4q1P/8 w - - 6 40|b7g7 g8h8 b4b8 f2f8 b8f8
    137|mate2|4|1n2k2r/5pp1/2p4p/qp1pN3/3PnB2/3KP2P/3b1PP1/r4BR1 b k - 3 20|a1e1 f2f3 a5c3
    138|mate3|4|1r1q1r1k/p1pb1p2/5p1N/n1p4Q/4Pp2/P1P5/6PP/R3KB1R w KQ - 0 26|h6f5 h8g8 h5g4 g8h7 g4g7
    139|mate3|4|2r1kb2/2p1ppp1/p1n5/1p1n1b2/1P1Pp3/P3P3/1QP5/R2KB1qB b - - 1 20|f5g4 h1f3 g4f3 d1c1 g1e1
    140|mate3|4|8/8/4b3/8/8/4k3/5p2/3K4 b - - 1 75|e3d3 d1c1 d3c3 c1d1 f2f1q
    141|mate3|4|6k1/6p1/1R6/5K2/8/8/8/8 w - - 17 69|f5g6 g8f8 b6e6 f8g8 e6e8
    142|mate3|4|8/8/7r/8/4k3/8/8/4K3 b - - 3 86|e4e3 e1d1 h6c6 d1e1 c6c1
    143|win|4|2bqk2r/4bpp1/2p1pn2/1p1p3p/r2Pn2P/1QB1PBPN/P2N1P2/R4K1R b k - 2 16|a4a3 b3b2 e4c3
    144|win|4|r3kb1r/ppp2pp1/2n5/4p2p/P1P2nb1/1P1q1N2/3P1PPP/RNBQR1K1 b kq - 2 10|f4h3 g2h3 g4f3 d1f3 d3f3
    145|mate3|4|1k6/8/2Q5/3K4/8/8/8/8 w - - 32 74|c6d7 b8a8 d5c6 a8b8 d7b7
    146|mate3|4|2k5/8/p7/n6p/4p3/3r4/1p3K2/8 b - - 1 46|b2b1q f2e2 b1c2 e2e1 d3d1
    147|mate3|4|7k/4Q3/8/8/3K4/8/8/8 w - - 24 90|d4e5 h8g8 e5f6 g8h8 e7g7
    148|mate3|4|8/8/p2k4/1p6/8/3pq3/6K1/8 b - - 1 58|d3d2 g2f1 d2d1q f1g2 d1g1
    149|mate3|4|8/8/7P/3K4/8/4Q3/6k1/8 w - - 1 84|h6h7 g2f1 h7h8q f1g2 h8h3
    150|mate3|5|8/5p2/1p1N3k/p3PB2/P2R3p/1P5P/2P5/2K5 w - - 2 43|d4g4 f7f6 d6f7 h6h5 f5g6
    151|mate3|5|3k4/7R/N7/1p2P3/3B1P2/3K4/P2P4/8 w - - 3 42|e5e6 b5b4 d4f6 d8c8 h7c7
    152|mate3|5|1k5r/4bp2/p3p1p1/2p1Pb1p/2P2K1P/1r4P1/3P4/R7 b - - 1 33|h8d8 d2d3 d8d3 a1d1 d3f3
    153|mate3|5|2k5/2N4R/4P3/8/3BKP2/1p6/P2P4/8 w - - 0 45|e6e7 b3b2 e7e8q c8b7 e8a8
    154|mate3|5|3r3k/5Qpp/b2Np3/2pp4/3p4/P2P1P1P/1rP3P1/R2KR3 w - - 1 23|d6e8 b2b1 a1b1 h7h6 f7g7
    """
}
