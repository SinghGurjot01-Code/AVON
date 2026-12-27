const std = @import("std");
fn qsortArr(a: []i64, lo: i64, hi: i64) void {
    if (lo >= hi) return;
    const pivot = a[@intCast((lo + hi) >> 1)];
    var i = lo; var j = hi;
    while (i <= j) {
        while (a[@intCast(i)] < pivot) i += 1;
        while (a[@intCast(j)] > pivot) j -= 1;
        if (i <= j) {
            const tmp = a[@intCast(i)];
            a[@intCast(i)] = a[@intCast(j)];
            a[@intCast(j)] = tmp;
            i += 1; j -= 1;
        }
    }
    if (lo < j) qsortArr(a, lo, j);
    if (i < hi) qsortArr(a, i, hi);
}
pub fn main() !void {
    const n: usize = 50000;
    const a = try std.heap.page_allocator.alloc(i64, n);
    defer std.heap.page_allocator.free(a);
    var seed: i64 = 123456789;
    for (a) |*x| { seed = (seed * 1103515245 + 12345) & 2147483647; x.* = seed; }
    qsortArr(a, 0, @intCast(n - 1));
    var chk: i64 = 0;
    for (a, 0..) |v, idx| chk = (chk + v * (@as(i64, @intCast(idx)) + 1)) & 2147483647;
    std.debug.print("{d}\n", .{chk});
}
