const std = @import("std");
fn sieve(alloc: std.mem.Allocator, n: usize) !usize {
    const is_prime = try alloc.alloc(i64, n + 1);
    defer alloc.free(is_prime);
    for (is_prime) |*x| x.* = 1;
    is_prime[0] = 0; is_prime[1] = 0;
    var p: usize = 2;
    while (p * p <= n) : (p += 1) {
        if (is_prime[p] == 1) {
            var m: usize = p * p;
            while (m <= n) : (m += p) is_prime[m] = 0;
        }
    }
    var count: usize = 0;
    for (is_prime[2..]) |x| { if (x == 1) count += 1; }
    return count;
}
pub fn main() !void { std.debug.print("{d}\n", .{try sieve(std.heap.page_allocator, 1000000)}); }
