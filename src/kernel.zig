const gpio = @import("stm32/gpio.zig");
const pwr = @import("stm32/pwr.zig");
const rcc = @import("stm32/rcc.zig");
const systick = @import("stm32/systick.zig");
const scheduler = @import("scheduler.zig");

const ld1: gpio.Pin = .{ .port = .o, .number = 1 };
const hsi_hz: u32 = 64_000_000;

var ticks: u32 = 0;
pub fn systickHandler() callconv(.c) void {
    _ = @atomicRmw(u32, &ticks, .Add, 1, .monotonic);
}

var a_stack: scheduler.Stack align(8) = undefined;
var b_stack: scheduler.Stack align(8) = undefined;

pub fn kernelMain() noreturn {
    systick.start(.{ .cycles_per_tick = hsi_hz / 1000, .interrupt = true });
    scheduler.start(&.{
        .{ .stack = &a_stack, .entry = &taskA },
        .{ .stack = &b_stack, .entry = &taskB },
    });
}

fn blinkTask() callconv(.c) noreturn {
    initLd1();

    systick.start(.{ .cycles_per_tick = hsi_hz / 1000, .interrupt = true });

    for (0..5) |_| {
        ld1.write(.high);
        delayMs(500);
        ld1.write(.low);
        delayMs(500);
    }

    systick.stop();
    while (true) asm volatile ("wfi");
}

export var a_runs: u32 = 0;
fn taskA() callconv(.c) noreturn {
    const runs: *volatile u32 = &a_runs;
    while (true) {
        runs.* +%= 1;
        scheduler.yield();
    }
}

export var b_runs: u32 = 0;
fn taskB() callconv(.c) noreturn {
    const runs: *volatile u32 = &b_runs;
    while (true) {
        runs.* +%= 1;
        scheduler.yield();
    }
}

fn delayMs(ms: u32) void {
    const start = @atomicLoad(u32, &ticks, .monotonic);
    while (@atomicLoad(u32, &ticks, .monotonic) -% start < ms) {
        asm volatile ("wfi");
    }
}

fn initLd1() void {
    rcc.ahb4.enableClocks(.{ .gpio_o = true, .pwr = true });
    pwr.vddio2.markValid();

    ld1.write(.low);
    ld1.setOutputType(.open_drain);
    ld1.setMode(.output);
}
