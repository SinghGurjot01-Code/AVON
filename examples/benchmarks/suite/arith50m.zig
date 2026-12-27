const std = @import("std");
fn runLoop(limit: i64) i64 {
    var acc: i64 = 0;
    var i: i64 = 0;
    while (i < limit) : (i += 1) acc = (acc + ((i * 3) ^ (i >> 2))) & 2147483647;
    return acc;
}
pub fn main() void { std.debug.print("{d}\n", .{runLoop(50000000)}); }
