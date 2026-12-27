const std = @import("std");
fn mandel(size: i64, max_it: i64) i64 {
    var total: i64 = 0;
    var py: i64 = 0;
    while (py < size) : (py += 1) {
        const ci: f64 = @as(f64, @floatFromInt(py)) * (2.0 / @as(f64, @floatFromInt(size))) - 1.0;
        var px: i64 = 0;
        while (px < size) : (px += 1) {
            const cr: f64 = @as(f64, @floatFromInt(px)) * (2.5 / @as(f64, @floatFromInt(size))) - 2.0;
            var zr: f64 = 0.0; var zi: f64 = 0.0; var it: i64 = 0;
            while (it < max_it) : (it += 1) {
                const zr2 = zr * zr; const zi2 = zi * zi;
                if (zr2 + zi2 > 4.0) break;
                zi = 2.0 * zr * zi + ci;
                zr = zr2 - zi2 + cr;
            }
            total += it;
        }
    }
    return total;
}
pub fn main() void { std.debug.print("{d}\n", .{mandel(400, 200)}); }
