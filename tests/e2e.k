import std;
import os;
import sql_sqlite from "..";

fn main() {
    let av = args(); if av.len == 3 && av[1] == "busy" { assert(sql_sqlite::checkpoint_wal(av[2], "") == 5); return; }
    var db = sql_sqlite::Database { .. }; var insert = sql_sqlite::Statement { .. }; var query = sql_sqlite::Statement { .. }; var count = sql_sqlite::Statement { .. };
    assert(sql_sqlite::open(":memory:", db) && sql_sqlite::begin(db));
    assert(sql_sqlite::prepare(db, "INSERT INTO items(value) VALUES (?)", insert));
    assert(sql_sqlite::prepare(db, "SELECT value FROM items", query) && sql_sqlite::prepare(db, "SELECT count(*) FROM items", count));
    assert(!sql_sqlite::prepare(db, "SELECT 1", insert));
    assert(sql_sqlite::bind(insert, 1, "O'Brien") && sql_sqlite::execute(db, insert) == 1);
    var out: u8[>..] = []; assert(sql_sqlite::read(db, query, 0, out) && out[..] == "O'Brien");
    assert(sql_sqlite::execute(db, insert) == -1 && sql_sqlite::rollback(db) && sql_sqlite::execute(db, count) == 0);
    assert(sql_sqlite::begin(db) && sql_sqlite::bind(insert, 1, "O'Brien") && sql_sqlite::execute(db, insert) == 1 && sql_sqlite::commit(db));
    var bytes: u8[>..] = []; assert(sql_sqlite::export_sqlite(db, bytes) && bytes.len == 8192 && bytes[8185..] == "O'Brien");
    sql_sqlite::close(db); assert(!sql_sqlite::read(db, query, 0, out));
    check_replay(bytes);
    check_writer(bytes, av[0]);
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
    var s_le = sql_sqlite::WalSum { .. }; sql_sqlite::checksum(wal[..24], true, s_le); assert(s_le.a != 0 || s_le.b != 0);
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
fn check_writer(base: const u8[:], exe: const u8[:]) {
    var dir = str(""); assert(temp_dir(dir)); let file = str(dir, "/k-wal-", random_seed(), ".db");
    let path = str(file, "-wal"); let lock = str(file, ".writer");
    assert(write_file(file, base)); defer { delete_file(path); delete_file(file); }
    var first = str(base); first[8191] = 78;
    var last = str(first); last[8191] = 65; last[27] = 2; last[95] = 2;
    assert(sql_sqlite::commit_wal(file, base, first) == 0);
    assert(sql_sqlite::commit_wal(file, base, last) == 4 && sql_sqlite::checkpoint_wal(file, base) == 4);
    assert(sql_sqlite::commit_wal(file, first, first) == 0);
    var wal = str(""); assert(read_file(path, wal) && wal.len == 4152);
    assert(symlink("other", lock)); defer delete_file(lock);
    let command = if ends_with(exe, ".k") { str("k\0run\0", exe, "\0--") } else { str(exe) };
    let child = proc_spawn_ex(str(command, "\0busy\0", file, "\0\0"), "", "", true, "", true, false);
    assert(child > 0); defer proc_close(child); assert(proc_wait(child) == 0);
    assert(sql_sqlite::commit_wal(file, first, last) == 5 && delete_file(lock));
    for suffix in ["-shm", "-journal"] {
        let marker = str(file, suffix); assert(write_file(marker, ""));
        assert(sql_sqlite::commit_wal(file, first, last) == 5 && delete_file(marker));
    }
    assert(sql_sqlite::commit_wal(file, first, last) == 0);
    var log = str(""); var disk = str(""); var image = str(""); var r = sql_sqlite::Recovery { .. };
    assert(read_file(file, disk) && disk[..] == base && read_file(path, log) && log[..wal.len] == wal[..]);
    assert(sql_sqlite::recover_wal(disk, log, image, r) == 0 && image == last && r.commits == 2 && r.frames == 3);
    assert(sql_sqlite::recover_wal(disk, log[..log.len - 1], image, r) == 0 && image == first && r.commits == 1);
    assert(append_file(path, "x") && sql_sqlite::commit_wal(file, last, first) == 3 && sql_sqlite::checkpoint_wal(file, last) == 3);
    assert(write_file_atomic(path, log));
    assert(sql_sqlite::checkpoint_wal(file, last) == 0 && !file_exists(path));
    disk.clear(); assert(read_file(file, disk) && disk == last);
    // Simulate interruption after base replacement, before log removal.
    assert(write_file_atomic(path, log) && sql_sqlite::checkpoint_wal(file, last) == 0 && !file_exists(path));
    disk.clear(); assert(read_file(file, disk) && disk == last);
}
