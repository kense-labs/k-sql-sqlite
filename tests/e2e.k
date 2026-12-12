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
    print("E2E OK");
}
