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

// SQLite WAL format https://sqlite.org/fileformat.html#walformat
struct Recovery { frames: i64 = 0, commits: i64 = 0, ignored: i64 = 0, pages: i64 = 0 }
struct WalSum { a: i64 = 0, b: i64 = 0 }
fn word(data: const u8[:], at: i64, little: bool) -> i64 {
    var x = 0;
    for i in 4 { let j = if little { 3 - i } else { i }; x = x * 256 + data[at + j]; }
    return x;
}
fn checksum(data: const u8[:], little: bool, sum: WalSum&) {
    for i in (data.len / 8) {
        sum.a = (sum.a + word(data, i * 8, little) + sum.b) & 4294967295;
        sum.b = (sum.b + word(data, i * 8 + 4, little) + sum.a) & 4294967295;
    }
}
fn matches_sum(data: const u8[:], at: i64, sum: WalSum&) -> bool {
    return word(data, at, false) == sum.a && word(data, at + 4, false) == sum.b;
}
// Input must be an immutable matching pair. Never checkpoint a live database.
fn recover_wal(base: const u8[:], wal: const u8[:], out: u8[>..]&, info: Recovery&) -> i64 {
    let cap = 67108864;
    if base.len > cap || wal.len > cap { return 2; }
    if base.len < 100 || base[..16] != "SQLite format 3\0" || base[18] != 2 || base[19] != 2 { return 1; }
    var size = (base[16] as i64) * 256 + base[17];
    if size == 1 { size = 65536; }
    if size < 512 || (size & (size - 1)) != 0 || base.len % size != 0 { return 1; }
    var r = Recovery { 0, 0, 0, base.len / size };
    if wal.len == 0 { var copy = str(base); out.clear(); out.append(copy); info = r; return 0; }
    if wal.len < 32 { return 1; }
    let magic = word(wal, 0, false); let little = magic == 0x377f0682;
    if (!little && magic != 0x377f0683) || word(wal, 4, false) != 3007000 || word(wal, 8, false) != size { return 1; }
    var sum = WalSum { .. }; checksum(wal[..24], little, sum);
    if !matches_sum(wal, 24, sum) { return 1; }
    let stride = size + 24;
    for i in ((wal.len - 32) / stride) {
        let at = 32 + i * stride;
        if wal[at + 8..at + 16] != wal[16..24] { break; }
        checksum(wal[at..at + 8], little, sum); checksum(wal[at + 24..at + stride], little, sum);
        if !matches_sum(wal, at + 16, sum) { break; }
        let page = word(wal, at, false); let pages = word(wal, at + 4, false);
        if page == 0 { return 1; }
        if page > cap / size || pages > cap / size { return 2; }
        if pages != 0 { r.frames = i + 1; r.pages = pages; r.commits += 1; }
    }
    r.ignored = wal.len - 32 - stride * r.frames;
    var offsets: i64[>..] = [];
    for i in r.pages { offsets.push(-1); }
    for i in r.frames {
        let at = 32 + i * stride; let page = word(wal, at, false);
        if page <= r.pages { offsets[page - 1] = at + 24; }
    }
    var image = str("");
    for i in r.pages {
        let pos = offsets[i];
        if pos >= 0 { image.append(wal[pos..pos + size]); }
        else if (i + 1) * size <= base.len { image.append(base[i * size..(i + 1) * size]); }
        else { return 1; }
    }
    if image[..20] != base[..20] { return 1; }
    out.clear(); out.append(image); info = r; return 0;
}
