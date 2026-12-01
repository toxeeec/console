const std = @import("std");
const rcc = @import("stm32/rcc.zig");
const tim2 = @import("stm32/tim2.zig");

pub fn init() error{ UnsupportedSystemClockSource, InvalidTimerFrequency }!void {
    const hz = try rcc.timerGroupClockHz();
    if (hz == 0 or hz % 1000 != 0) return error.InvalidTimerFrequency;

    const prescaler = hz / 1000 - 1;
    if (prescaler > std.math.maxInt(u16)) return error.InvalidTimerFrequency;

    rcc.apb1.enableClocks(.{ .tim2 = true });
    tim2.startCounter(.{
        .prescaler = @intCast(prescaler),
        .reload = std.math.maxInt(u32),
    });
}

/// Milliseconds since init().
pub fn now() u32 {
    return tim2.count();
}
