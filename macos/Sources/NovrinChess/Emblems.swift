import NovrinUI

extension Emblem {
    /// A knight, looking to the left.
    private static let horse = "M58 214C54 206 56 196 64 190C64 164 92 150 102 124C88 134 76 140 64 144C50 149 38 142 34 128C31 116 38 108 46 96C56 80 56 66 72 52L70 26L96 42C148 42 186 84 186 146C186 164 182 176 178 190C186 196 188 206 184 214A10 10 0 0 1 174 220H68A10 10 0 0 1 58 214Z"
    static let chess = Emblem(light: 0xF7E3BE, middle: 0xB9793F, dark: 0x4A2411, body: horse, marks: [
        Mark("M84 74a9 9 0 1 0 .1 0Z"),
        Mark("M112 54C146 64 164 98 164 142", stroke: 9, opacity: 0.8),
        Mark("M104 78C128 92 138 114 136 146", stroke: 8, opacity: 0.55),
        Mark("M68 192H174", stroke: 9),
    ])
    static let puzzles = Emblem(light: 0xFFD67A, middle: 0xD26A1D, dark: 0x5E2109, body: "M62 66H92C82 40 96 20 120 20S158 40 148 66H178A22 22 0 0 1 200 88V112C222 104 232 122 226 140S206 160 200 154V190A22 22 0 0 1 178 212H62A22 22 0 0 1 40 190V88A22 22 0 0 1 62 66Z", marks: [
        Mark("M120 96a16 16 0 1 0 .1 0Z"),
        Mark("M120 130C100 130 94 152 90 184H150C146 152 140 130 120 130Z"),
    ])
    static let games = Emblem(light: 0x9FFFF0, middle: 0x2AA195, dark: 0x0C3F47, body: folded, marks: [
        Mark("M62 88h26v26H62ZM114 88h26v26h-26ZM88 114h26v26H88ZM140 114h26v26h-26ZM62 140h26v26H62ZM114 140h26v26h-26Z", opacity: 0.9),
        Mark("M62 88h104v78H62Z", stroke: 8),
    ])
    static let learn = Emblem(light: 0xFF9CCB, middle: 0xC0286F, dark: 0x560B37, body: dome, marks: [
        Mark("M120 84C104 70 82 68 64 72v82c18-4 40-2 56 12 16-14 38-16 56-12V72c-18-4-40-2-56 12ZM120 84v82", stroke: 10),
    ])
}
