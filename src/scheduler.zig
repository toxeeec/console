const std = @import("std");
const scb = @import("stm32/scb.zig");

pub const Stack = [4096]u8;
pub const TaskConfig = struct {
    stack: *align(8) Stack,
    entry: *const fn () callconv(.c) noreturn,
};

const TaskStackFrame = extern struct {
    r4: u32 = 0,
    r5: u32 = 0,
    r6: u32 = 0,
    r7: u32 = 0,
    r8: u32 = 0,
    r9: u32 = 0,
    r10: u32 = 0,
    r11: u32 = 0,

    r0: u32 = 0,
    r1: u32 = 0,
    r2: u32 = 0,
    r3: u32 = 0,
    r12: u32 = 0,
    lr: u32,
    pc: u32,
    xpsr: u32 = 1 << 24, // Start in Thumb state.
};
comptime {
    std.debug.assert(@sizeOf(TaskStackFrame) == 64);
    std.debug.assert(@offsetOf(TaskStackFrame, "r0") == 32);
}

const Task = extern struct {
    saved_frame: *TaskStackFrame,
    limit: usize,
    sleep_start: u32,
    sleep_duration: u32, // Zero means runnable.
};

var tasks: []Task = undefined;
var current: usize = 0;
var ticks: u32 = 0;

pub fn systickHandler() callconv(.c) void {
    _ = @atomicRmw(u32, &ticks, .Add, 1, .monotonic);
}

pub fn start(comptime configs: []const TaskConfig) noreturn {
    if (configs.len == 0) @compileError("the scheduler needs at least one task");
    scb.setPriority(.pend_sv, 15);
    scb.setPriority(.sys_tick, 14);

    const Storage = struct {
        var tasks: [configs.len]Task = undefined;
    };
    tasks = &Storage.tasks;

    for (configs, tasks, 0..) |config, *task, i| {
        task.limit = @intFromPtr(config.stack);
        task.sleep_duration = 0;
        // The first task starts directly; PendSV saves its frame on first yield.
        if (i != 0) task.saved_frame = prepareTaskStack(config.stack, config.entry);
    }
    startOnPsp(configs[0].stack, configs[0].entry);
}

fn prepareTaskStack(stack: *align(8) Stack, entry: *const fn () callconv(.c) noreturn) *TaskStackFrame {
    const top = @intFromPtr(stack) + stack.len;
    const frame: *TaskStackFrame = @ptrFromInt(top - @sizeOf(TaskStackFrame));
    frame.* = .{
        .pc = @intFromPtr(entry) & ~@as(u32, 1),
        .lr = @intFromPtr(&taskReturned),
    };
    return frame;
}

fn taskReturned() callconv(.c) noreturn {
    @trap();
}

fn startOnPsp(stack: *align(8) Stack, entry: *const fn () callconv(.c) noreturn) noreturn {
    const limit = @intFromPtr(stack);
    const top = limit + stack.len;

    asm volatile (
        \\msr psplim, %[limit]
        \\msr psp, %[top]
        \\mrs r3, control
        \\orr r3, r3, #2
        \\msr control, r3
        \\isb
        \\bx %[entry]
        :
        : [limit] "r" (limit),
          [top] "r" (top),
          [entry] "r" (entry),
        : .{ .r3 = true, .memory = true });

    unreachable;
}

pub fn yield() void {
    scb.pend(.pend_sv);
}

pub fn sleepMs(ms: u32) void {
    if (ms == 0) return;
    tasks[current].sleep_start = @atomicLoad(u32, &ticks, .monotonic);
    tasks[current].sleep_duration = ms;
    yield();
}

pub fn pendsvHandler() callconv(.naked) void {
    asm volatile (
    // Hardware already saved the basic exception frame on the outgoing PSP.
        \\mrs r0, psp
        \\sub r1, r0, #32
        \\mrs r2, psplim
        \\cmp r1, r2
        \\blo 1f
        \\stmdb r0!, {r4-r11}
        // Preserve EXC_RETURN on MSP and keep it aligned across the Zig call.
        \\push {r3, lr}
        \\bl selectNextTask
        \\pop {r3, lr}
        // r0 points to the next Task: saved_frame followed by stack limit.
        \\ldr r1, [r0, #4]
        \\ldr r0, [r0]
        \\ldmia r0!, {r4-r11}
        \\msr psplim, r1
        \\msr psp, r0
        \\isb
        \\bx lr
        \\1: udf #0
    );
}

export fn selectNextTask(frame: *TaskStackFrame) *const Task {
    tasks[current].saved_frame = frame;
    while (true) {
        const now = @atomicLoad(u32, &ticks, .monotonic);
        for (0..tasks.len) |_| {
            current = (current + 1) % tasks.len;
            const task = &tasks[current];
            if (task.sleep_duration == 0 or now -% task.sleep_start >= task.sleep_duration) {
                task.sleep_duration = 0;
                return task;
            }
        }
        asm volatile ("wfi");
    }
}
