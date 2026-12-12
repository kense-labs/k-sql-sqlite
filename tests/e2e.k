import std;
import sql_sqlite from "..";

fn main() {
    var db = sql_sqlite::Database { .. }; var insert = sql_sqlite::Statement { .. }; var query = sql_sqlite::Statement { .. }; var count = sql_sqlite::Statement { .. };
    assert(sql_sqlite::open(":memory:", db) && sql_sqlite::begin(db));
    assert(sql_sqlite::prepare(db, "INSERT INTO items(value) VALUES (?)", insert));
    assert(sql_sqlite::prepare(db, "SELECT value FROM items", query) && sql_sqlite::prepare(db, "SELECT count(*) FROM items", count));
    assert(sql_sqlite::bind(insert, 1, "O'Brien") && sql_sqlite::execute(db, insert) == 1);
    var out: u8[>..] = []; assert(sql_sqlite::read(db, query, 0, out) && out[..] == "O'Brien");
    assert(sql_sqlite::execute(db, insert) == -1 && sql_sqlite::rollback(db) && sql_sqlite::execute(db, count) == 0);
    assert(sql_sqlite::begin(db) && sql_sqlite::bind(insert, 1, "O'Brien") && sql_sqlite::execute(db, insert) == 1 && sql_sqlite::commit(db));
    var bytes: u8[>..] = []; assert(sql_sqlite::export_sqlite(db, bytes) && bytes.len == 8192 && bytes[8185..] == "O'Brien");
    sql_sqlite::close(db); assert(!sql_sqlite::read(db, query, 0, out));
    check_replay(bytes);
    print("E2E OK");
}

fn put32(b: u8[:], at: i64, n: i64) {
    for j in 4 { b[at + j] = (n >> (24 - j * 8)) as! u8; }
}
fn check_replay(db: u8[>..]&) {
    var r = sql_sqlite::Recovery { .. }; var out = str("old");
    assert(sql_sqlite::recover_wal(db, "", out, r) == 1 && out[..] == "old");
    db[18] = 2; db[19] = 2;
    assert(sql_sqlite::recover_wal(db, "", out, r) == 0 && out == db);
    var wal: u8[4152] = [0; 4152]; put32(wal, 0, 0x377f0683); put32(wal, 4, 3007000); put32(wal, 8, 4096);
    var sum = sql_sqlite::WalSum { .. }; sql_sqlite::checksum(wal[..24], false, sum);
    put32(wal, 24, sum.a); put32(wal, 28, sum.b);
    put32(wal, 32, 2); put32(wal, 36, 2);
    for i in 4096 { wal[56 + i] = db[4096 + i]; }
    wal[4151] = 78;
    sql_sqlite::checksum(wal[32..40], false, sum); sql_sqlite::checksum(wal[56..], false, sum);
    put32(wal, 48, sum.a); put32(wal, 52, sum.b);
    for n in 32..4152 {
        assert(sql_sqlite::recover_wal(db, wal[..n], out, r) == 0 && out == db && r.ignored == n - 32 && r.commits == 0);
    }
    assert(sql_sqlite::recover_wal(db, wal, out, r) == 0 && out[8185..] == "O'BrieN" && r.commits == 1 && r.ignored == 0);
    wal[0] = 0;
    assert(sql_sqlite::recover_wal(db, wal, out, r) == 1 && r.commits == 1 && out[8185..] == "O'BrieN");
}
