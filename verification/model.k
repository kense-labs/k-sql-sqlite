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
}
