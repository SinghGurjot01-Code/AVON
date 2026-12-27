const std = @import("std");
fn collatzSteps(start: i64) i64 {
    var n = start; var steps: i64 = 0;
    while (n != 1) {
        if ((n & 1) == 0) { n >>= 1; } else { n = 3 * n + 1; }
        steps += 1;
    }
    return steps;
}
pub fn main() void {
    var total: i64 = 0;
    var i: i64 = 1;
    while (i <= 500000) : (i += 1) total += collatzSteps(i);
    std.debug.print("{d}\n", .{total});
}
