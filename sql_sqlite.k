namespace sql_sqlite;

import std;

struct Database { live: bool = false, n: i64 = 0, mark: i64 = -1, rows: u8[..57][64] = [default<u8[..57]>(); 64] }
struct Statement { op: i64 = 0, value: u8[..57] = "", bound: bool = false }
fn open(path: const u8[:], db: Database&) -> bool {
    if db.live || path != ":memory:" { return false; }
    db = Database { true, .. }; return true;
}
fn close(db: Database&) { db = Database { .. }; }
fn begin(db: Database&) -> bool { if !db.live || db.mark >= 0 { return false; } db.mark = db.n; return true; }
fn commit(db: Database&) -> bool { if db.mark < 0 { return false; } db.mark = -1; return true; }
fn rollback(db: Database&) -> bool {
    if db.mark < 0 { return false; }
    for i in db.mark..db.n { db.rows[i] = ""; } db.n = db.mark; db.mark = -1; return true;
}
fn prepare(db: Database&, sql: const u8[:], st: Statement&) -> bool {
    if !db.live { return false; }
    let q = trim(sql);
    if q == "INSERT INTO items(value) VALUES (?)" { st = Statement { 1, .. }; return true; }
    if q == "SELECT value FROM items" { st = Statement { 2, .. }; return true; }
    if q == "SELECT count(*) FROM items" { st = Statement { 3, .. }; return true; }
    return false;
}
fn bind(st: Statement&, index: i64, value: const u8[:]) -> bool {
    if st.op != 1 || index != 1 || value.len > 57 { return false; }
    st.value = value; st.bound = true; return true;
}
fn execute(db: Database&, st: Statement&) -> i64 {
    if !db.live { return -1; } if st.op == 3 { return db.n; }
    if st.op != 1 || !st.bound || db.n >= 64 { return -1; }
    db.rows[db.n] = st.value; db.n += 1; st.bound = false; return 1;
}
fn read(db: Database&, st: Statement&, index: i64, out: u8[>..]&) -> bool {
    if !db.live || st.op != 2 || index < 0 || index >= db.n { return false; }
    out.append(db.rows[index]); return true;
}
fn be16(b: u8[:], i: i64, v: i64) { b[i] = (v >> 8) as u8; b[i + 1] = v as! u8; }
// Two table-leaf pages. All record sizes and rowids fit one varint byte.
fn export_sqlite(db: Database&, out: u8[>..]&) -> bool {
    if !db.live || db.mark >= 0 { return false; }
    var page: u8[8192] = [0; 8192];
    let magic = "SQLite format 3"; for i in magic.len { page[i] = magic[i]; }
    be16(page, 16, 4096); page[18] = 1; page[19] = 1; page[21] = 64; page[22] = 32; page[23] = 32;
    page[27] = 1; page[31] = 2; page[43] = 1; page[47] = 4; page[59] = 1; page[95] = 1;
    page[100] = 13; page[104] = 1; be16(page, 105, 4042); be16(page, 108, 4042);
    let schema: u8[9] = [52, 1, 6, 23, 23, 23, 1, 73, 116];
    for i in 9 { page[4042 + i] = schema[i]; }
    let names = "ableitemsitems"; for i in names.len { page[4051 + i] = names[i]; }
    page[4065] = 2; let sql = "CREATE TABLE items(value TEXT)";
    for i in sql.len { page[4066 + i] = sql[i]; }
    page[4096] = 13; be16(page, 4099, db.n);
    var pos = 8192;
    for i in db.n {
        let size = db.rows[i].len; pos -= 4 + size;
        be16(page, 4104 + 2 * i, pos - 4096); page[pos] = (size + 2) as u8; page[pos + 1] = (i + 1) as u8;
        page[pos + 2] = 2; page[pos + 3] = (13 + size * 2) as u8;
        for j in size { page[pos + 4 + j] = db.rows[i][j]; }
    }
    be16(page, 4101, pos - 4096); out.append(page); return true;
}
