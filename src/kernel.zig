const gpio = @import("stm32/gpio.zig");
const pwr = @import("stm32/pwr.zig");
const rcc = @import("stm32/rcc.zig");
const systick = @import("stm32/systick.zig");
const timer = @import("timer.zig");
const scheduler = @import("scheduler.zig");

const ld1: gpio.Pin = .{ .port = .o, .number = 1 };
const hsi_hz: u32 = 64_000_000;

var a_stack: scheduler.Stack align(8) = undefined;
var b_stack: scheduler.Stack align(8) = undefined;

pub fn kernelMain() noreturn {
    timer.init() catch @trap();
    systick.start(.{ .cycles_per_tick = hsi_hz / 1000, .interrupt = true });
    scheduler.start(&.{
        .{ .stack = &a_stack, .entry = &taskA },
        .{ .stack = &b_stack, .entry = &taskB },
    });
}

fn blinkTask() callconv(.c) noreturn {
    initLd1();

    for (0..5) |_| {
        ld1.write(.high);
        scheduler.sleepMs(500);
        ld1.write(.low);
        scheduler.sleepMs(500);
    }

    while (true) scheduler.yield();
}

export var a_runs: u32 = 0;
fn taskA() callconv(.c) noreturn {
    const runs: *volatile u32 = &a_runs;
    while (true) {
        runs.* +%= 1;
        scheduler.sleepMs(500);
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

fn initLd1() void {
    rcc.ahb4.enableClocks(.{ .gpio_o = true, .pwr = true });
    pwr.vddio2.markValid();

    ld1.write(.low);
    ld1.setOutputType(.open_drain);
    ld1.setMode(.output);
}
