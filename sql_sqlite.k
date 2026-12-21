namespace sql_sqlite;

import std;
import os;

struct Database { live: bool = false, n: i64 = 0, mark: i64 = -1, rows: u8[..57][64] = [default<u8[..57]>(); 64] }
struct Statement { op: i64 = 0, value: u8[..57] = "", bound: bool = false }
inline fn open(path: const u8[:], db: Database&) -> bool {
    if db.live || path != ":memory:" { return false; }
    db = Database { true, .. }; return true;
}
inline fn close(db: Database&) { db = Database { .. }; }
inline fn begin(db: Database&) -> bool { if !db.live || db.mark >= 0 { return false; } db.mark = db.n; return true; }
inline fn commit(db: Database&) -> bool { if db.mark < 0 { return false; } db.mark = -1; return true; }
inline fn rollback(db: Database&) -> bool {
    if db.mark < 0 { return false; }
    for i in db.mark..db.n { db.rows[i & 63] = ""; } db.n = db.mark; db.mark = -1; return true;
}
inline fn prepare(db: Database&, sql: const u8[:], st: Statement&) -> bool {
    if !db.live { return false; }
    let q = trim(sql);
    if q == "INSERT INTO items(value) VALUES (?)" { st = Statement { 1, .. }; return true; }
    if q == "SELECT value FROM items" { st = Statement { 2, .. }; return true; }
    if q == "SELECT count(*) FROM items" { st = Statement { 3, .. }; return true; }
    return false;
}
inline fn bind(st: Statement&, index: i64, value: const u8[:]) -> bool {
    if st.op != 1 || index != 1 || value.len > 57 { return false; }
    st.value = value; st.bound = true; return true;
}
inline fn execute(db: Database&, st: Statement&) -> i64 {
    if !db.live { return -1; } if st.op == 3 { return db.n; }
    if st.op != 1 || !st.bound || db.n < 0 || db.n >= 64 { return -1; }
    db.rows[db.n & 63] = st.value; db.n += 1; st.bound = false; return 1;
}
inline fn read(db: Database&, st: Statement&, index: i64, out: u8[>..]&) -> bool {
    if !db.live || st.op != 2 || index < 0 || index >= db.n { return false; }
    out.append(db.rows[index & 63]); return true;
}
inline fn be16(b: u8[:], i: i64, v: i64) { b[i] = (v >> 8) as u8; b[i + 1] = v as! u8; }
// Two table-leaf pages. All record sizes and rowids fit one varint byte.
fn export_sqlite(db: Database&, out: u8[>..]&) -> bool {
    if !db.live || db.mark >= 0 || db.n < 0 || db.n > 64 { return false; }
    var page: u8[8192] = [0; 8192];
    let magic = "SQLite format 3"; for i in 15 { page[i] = magic[i]; }
    be16(page, 16, 4096); page[18] = 1; page[19] = 1; page[21] = 64; page[22] = 32; page[23] = 32;
    page[27] = 1; page[31] = 2; page[43] = 1; page[47] = 4; page[59] = 1; page[95] = 1;
    page[100] = 13; page[104] = 1; be16(page, 105, 4042); be16(page, 108, 4042);
    let schema: u8[9] = [52, 1, 6, 23, 23, 23, 1, 73, 116];
    for i in 9 { page[4042 + i] = schema[i]; }
    let names = "ableitemsitems"; for i in 14 { page[4051 + i] = names[i]; }
    page[4065] = 2; let sql = "CREATE TABLE items(value TEXT)";
    for i in 30 { page[4066 + i] = sql[i]; }
    page[4096] = 13; be16(page, 4099, db.n);
    var pos = 8192;
    for i in db.n {
        let row = db.rows[i & 63][..]; let size = row.len; pos -= 4 + size;
        let p = pos & 8191;
        be16(page, 4104 + 2 * i, pos - 4096); page[p] = (size + 2) as u8; page[(p + 1) & 8191] = (i + 1) as u8;
        page[(p + 2) & 8191] = 2; page[(p + 3) & 8191] = (13 + size * 2) as u8;
        for j in size { page[(p + 4 + j) & 8191] = row[j]; }
    }
    be16(page, 4101, pos - 4096); out.append(page); return true;
}

// SQLite WAL format https://sqlite.org/fileformat.html#walformat
struct Recovery { frames: i64 = 0, commits: i64 = 0, ignored: i64 = 0, pages: i64 = 0 }
struct WalSum { a: i64 = 0, b: i64 = 0 }
inline fn word(data: const u8[:], at: i64, little: bool) -> i64 {
    let w = data[at..at + 4];
    let x: u32 = if little {
        (w[0] as u32) | ((w[1] as u32) << 8) | ((w[2] as u32) << 16) | ((w[3] as u32) << 24)
    } else {
        ((w[0] as u32) << 24) | ((w[1] as u32) << 16) | ((w[2] as u32) << 8) | (w[3] as u32)
    };
    return x as i64;
}
inline fn checksum(data: const u8[:], little: bool, sum: WalSum&) {
    var a: u32 = sum.a as! u32; var b: u32 = sum.b as! u32;
    let blocks = data.len >> 3;
    let src = data[..blocks * 8];
    var off = 0;
    if little {
        for i in blocks {
            let x0: u32 = (src[off] as u32) | ((src[off + 1] as u32) << 8) | ((src[off + 2] as u32) << 16) | ((src[off + 3] as u32) << 24);
            let x1: u32 = (src[off + 4] as u32) | ((src[off + 5] as u32) << 8) | ((src[off + 6] as u32) << 16) | ((src[off + 7] as u32) << 24);
            a = a + x0 + b; b = b + x1 + a;
            off += 8;
        }
    } else {
        for i in blocks {
            let x0: u32 = ((src[off] as u32) << 24) | ((src[off + 1] as u32) << 16) | ((src[off + 2] as u32) << 8) | (src[off + 3] as u32);
            let x1: u32 = ((src[off + 4] as u32) << 24) | ((src[off + 5] as u32) << 16) | ((src[off + 6] as u32) << 8) | (src[off + 7] as u32);
            a = a + x0 + b; b = b + x1 + a;
            off += 8;
        }
    }
    sum.a = a as i64; sum.b = b as i64;
}
inline fn matches_sum(data: const u8[:], at: i64, sum: WalSum&) -> bool {
    return word(data, at, false) == sum.a && word(data, at + 4, false) == sum.b;
}
// Input must be an immutable matching pair. Never checkpoint a live database.
fn recover_wal(base: const u8[:], wal: const u8[:], out: u8[>..]&, info: Recovery&) -> i64 {
    let cap = 67108864;
    if base.len > cap || wal.len > cap { return 2; }
    if base.len < 100 || base[..16] != "SQLite format 3\0" || base[18] != 2 || base[19] != 2 { return 1; }
    var size = ((base[16] as i64) << 8) | (base[17] as i64);
    if size == 1 { size = 65536; }
    if size < 512 || (size & (size - 1)) != 0 || (base.len & (size - 1)) != 0 { return 1; }
    var r = Recovery { 0, 0, 0, base.len / size };
    if wal.len == 0 { var copy = str(base); out.clear(); out.append(copy); info = r; return 0; }
    if wal.len < 32 { return 1; }
    let magic = word(wal, 0, false); let little = magic == 0x377f0682;
    if (!little && magic != 0x377f0683) || word(wal, 4, false) != 3007000 || word(wal, 8, false) != size { return 1; }
    var sum = WalSum { .. }; checksum(wal[..24], little, sum);
    if !matches_sum(wal, 24, sum) { return 1; }
    let salt = wal[16..24];
    let stride = size + 24;
    let nframes = (wal.len - 32) / stride;
    for i in nframes {
        let at = 32 + i * stride;
        let fr = wal[at..at + stride];
        if fr[8..16] != salt { break; }
        checksum(fr[..8], little, sum); checksum(fr[24..], little, sum);
        if !matches_sum(fr, 16, sum) { break; }
        let page = word(fr, 0, false); let pages = word(fr, 4, false);
        if page == 0 { return 1; }
        if page > cap / size || pages > cap / size { return 2; }
        if pages != 0 { r.frames = i + 1; r.pages = pages; r.commits += 1; }
    }
    r.ignored = wal.len - 32 - stride * r.frames;
    var offsets: i64[>..] = [];
    for i in r.pages { offsets.push(-1); }
    for i in r.frames {
        let at = 32 + i * stride; let page = word(wal, at, false);
        if page >= 1 && page <= offsets.len { offsets[page - 1] = at + 24; }
    }
    var image: u8[>..] = [];
    for i in offsets.len {
        let pos = offsets[i];
        if pos >= 0 && pos + size <= wal.len { image.append(wal[pos..pos + size]); }
        else if (i + 1) * size <= base.len { image.append(base[i * size..(i + 1) * size]); }
        else { return 1; }
    }
    if image.len < 20 || image[..20] != base[..20] { return 1; }
    out.clear(); out.append(image); info = r; return 0;
}

inline fn store32(dst: u8[:], pos: i64, v: i64) {
    let w = dst[pos..pos + 4];
    w[0] = (v >> 24) as! u8; w[1] = (v >> 16) as! u8; w[2] = (v >> 8) as! u8; w[3] = v as! u8;
}
inline fn new_log(size: i64, log: u8[>..]&, sum: WalSum&) {
    var h: u8[32] = [0; 32];
    store32(h, 0, 0x377f0683); store32(h, 4, 3007000); store32(h, 8, size);
    let seed = random_seed();
    for j in 8 { h[16 + j] = (seed >> (j * 8)) as! u8; }
    checksum(h[..24], false, sum); store32(h, 24, sum.a); store32(h, 28, sum.b);
    log.append(h);
}
// Append changed pages to a verified log. A commit page count is only set on
// the last frame. Caller supplies the complete proposed database image.
fn encode_delta(current: const u8[:], wal: const u8[:], target: const u8[:], out: u8[>..]&) -> i64 {
    if target.len > 67108864 { return 2; }
    if current.len < 100 || target.len < 100 || target[..21] != current[..21] { return 1; }
    var size = ((current[16] as i64) << 8) | (current[17] as i64); if size == 1 { size = 65536; }
    if size < 512 || (size & (size - 1)) != 0 || (wal.len != 0 && (wal.len < 32 || (wal.len - 32) % (size + 24) != 0)) { return 1; }
    let pages = target.len / size;
    if (target.len & (size - 1)) != 0 || pages != word(target, 28, false) { return 1; }
    var changed: i64[>..] = [];
    for i in pages {
        let at = i * size;
        if at + size > current.len || target[at..at + size] != current[at..at + size] { changed.push(i); }
    }
    if changed.len == 0 && current.len != target.len { changed.push(0); }
    if changed.len == 0 { var copy = str(wal); out.clear(); out.append(copy); return 0; }
    let start = if wal.len == 0 { 32 } else { wal.len };
    if start + changed.len * (size + 24) > 67108864 { return 2; }
    var log = str(wal); var sum = WalSum { .. };
    if wal.len == 0 { new_log(size, log, sum); }
    else {
        let pos = if wal.len == 32 { 24 } else { wal.len - size - 8 };
        sum = WalSum { word(wal, pos, false), word(wal, pos + 4, false) };
    }
    let little = log[3] == 130;
    for j in changed.len {
        let i = changed[j]; let payload = target[i * size..(i + 1) * size];
        var frame: u8[24] = [0; 24]; store32(frame, 0, i + 1);
        if j + 1 == changed.len { store32(frame, 4, pages); }
        for k in 8 { frame[8 + k] = log[16 + k]; }
        checksum(frame[..8], little, sum); checksum(payload, little, sum);
        store32(frame, 16, sum.a); store32(frame, 20, sum.b);
        log.append(frame); log.append(payload);
    }
    out.clear(); out.append(log); return 0;
}
fn extend_wal(base: const u8[:], wal: const u8[:], expected: const u8[:], target: const u8[:], out: u8[>..]&) -> i64 {
    var current: u8[>..] = []; var r = Recovery { .. };
    let rc = recover_wal(base, wal, current, r); if rc != 0 { return rc; }
    if r.ignored != 0 { return 3; }
    if current[..] != expected { return 4; }
    return encode_delta(current, wal, target, out);
}
// Cooperating K processes only. Never share an active database with another driver.
fn update_store(file: const u8[:], expected: const u8[:], target: const u8[:], checkpoint: bool) -> i64 {
    if file.len == 0 || file.len > 3800 || contains(file, 0) { return 1; }
    let lock = str(file, ".writer"); let path = str(file, "-wal");
    if !symlink(str("writer-", random_seed()), lock) { return if stat_kind(lock, false) != 0 { 5 } else { 6 }; }
    defer delete_file(lock);
    if stat_kind(str(file, "-shm"), false) != 0 || stat_kind(str(file, "-journal"), false) != 0 { return 5; }
    let kind = stat_kind(path, false);
    if stat_kind(file, false) != 1 || (kind != 0 && kind != 1) { return 6; }
    if stat_size(file, false) > 67108864 || (kind == 1 && stat_size(path, false) > 67108864) { return 2; }
    var base: u8[>..] = []; var wal: u8[>..] = [];
    if !read_file(file, base) || (kind == 1 && !read_file(path, wal)) { return 6; }
    var current: u8[>..] = []; var r = Recovery { .. };
    let rc = recover_wal(base, wal, current, r); if rc != 0 { return rc; }
    if r.ignored != 0 { return 3; }
    if current[..] != expected { return 4; }
    if checkpoint {
        if wal.len == 0 { return 0; }
        if !write_file_atomic(file, current) { return 6; }
        if !delete_file(path) { return 7; }
        return 0;
    }
    var log: u8[>..] = []; let result = encode_delta(current, wal, target, log);
    if result != 0 { return result; }
    if log.len != wal.len && !write_file_atomic(path, log) { return 6; }
    return 0;
}
inline fn commit_wal(file: const u8[:], expected: const u8[:], target: const u8[:]) -> i64 {
    return update_store(file, expected, target, false);
}
inline fn checkpoint_wal(file: const u8[:], expected: const u8[:]) -> i64 {
    return update_store(file, expected, "", true);
}
