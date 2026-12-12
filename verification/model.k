import std;
import sql_sqlite from "..";

fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    for i in 240 { var db = sql_sqlite::Database { .. }; var st = sql_sqlite::Statement { .. }; sql_sqlite::open(":memory:", db); sql_sqlite::begin(db);
        sql_sqlite::prepare(db, "INSERT INTO items(value) VALUES (?)", st);
        let n = i % 60; let input = "012345678901234567890123456789012345678901234567890123456789"[..n];
        let ok = sql_sqlite::bind(st, i / 60, input); let result = sql_sqlite::execute(db, st);
        let valid = if ok { result == 1 && db.n == 1 && db.rows[0][..] == input } else { result == -1 && db.n == 0 };
        law(i, i / 60 == 1 && n < 58, ok, valid && sql_sqlite::rollback(db) && db.n == 0); }
    for i in 300 { replay(i); }
}
// Independent fixture writer. Header and frame words are serialized big endian.
fn emit(b: u8[:], at: i64, n: i64) {
    var x = n;
    for j in 4 { b[at + 3 - j] = (x % 256) as u8; x = x / 256; }
}
fn seal(b: u8[:], at: i64, payload: const u8[:], little: bool, x: i64&, y: i64&) {
    for i in (payload.len / 4) {
        var n = 0; var factor = 1;
        for j in 4 {
            let col = if little { j } else { 3 - j };
            n += factor * payload[i * 4 + col]; factor *= 256;
        }
        if i % 2 == 0 { x = (x + n + y) % 4294967296; }
        else { y = (y + n + x) % 4294967296; }
    }
    emit(b, at, x); emit(b, at + 4, y);
}
fn replay(i: i64) {
    let little = i % 2 == 0; let mode = i / 2 % 3; let damage = i / 6 % 10;
    let ends = [31, 32, 568, 1103, 1104]; let n = ends[i / 60];
    var base: u8[1024] = [0; 1024]; let magic = "SQLite format 3";
    for j in 15 { base[j] = magic[j]; } base[16] = 2; base[18] = 2; base[19] = 2;
    var b: u8[1104] = [0; 1104]; emit(b, 0, if little { 0x377f0682 } else { 0x377f0683 });
    emit(b, 4, 3007000); emit(b, 8, 512); emit(b, 16, 42);
    var x = 0; var y = 0; let header = str(b[..24]); seal(b, 24, header, little, x, y);
    for j in 2 {
        let at = 32 + j * 536; emit(b, at, 2); emit(b, at + 8, 42);
        if mode == 0 || mode == j + 1 { emit(b, at + 4, 2); }
        b[at + 24] = (1 + j) as u8;
        var input = str(b[at..at + 8]); input.append(b[at + 24..at + 536]);
        seal(b, at + 16, input, little, x, y);
    }
    let flips = [0, 0, 24, 40, 48, 56, 576, 584, 592, 1103];
    if damage != 0 { let k = flips[damage]; b[k] = b[k] ^ 1; }
    let valid = n >= 32 && damage != 1 && damage != 2;
    let first = n >= 568 && (damage < 3 || damage >= 6);
    let second = n == 1104 && damage == 0;
    let frames = if second && mode != 1 { 2 } else if first && mode != 2 { 1 } else { 0 };
    let commits = if frames == 2 && mode == 0 { 2 } else if frames > 0 { 1 } else { 0 };
    var out = str("before"); var r = sql_sqlite::Recovery { 7, 8, 9, 10 };
    let rc = sql_sqlite::recover_wal(base, b[..n], out, r);
    base[512] = frames as u8;
    let post = if valid { out[..] == base[..] && r.frames == frames && r.commits == commits && r.pages == 2 && r.ignored == n - 32 - 536 * frames }
        else { rc == 1 && out[..] == "before" && r.frames == 7 && r.commits == 8 && r.ignored == 9 && r.pages == 10 };
    law(i + 240, valid, rc == 0, post);
}
