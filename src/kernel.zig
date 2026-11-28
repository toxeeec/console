const std = @import("std");
const stm32 = @import("stm32");

const gpio_o: *volatile stm32.GPIO_TypeDef = stm32.GPIOO_S;
const pwr: *volatile stm32.PWR_TypeDef = stm32.PWR_S;
const rcc: *volatile stm32.RCC_TypeDef = stm32.RCC_S;
const scb: *volatile stm32.SCB_Type = stm32.SCB;
const systick: *volatile stm32.SysTick_Type = stm32.SysTick;

const hsi_hz: u32 = 64_000_000;

var ticks: u32 = 0;
pub fn systick_handler() callconv(.c) void {
    _ = @atomicRmw(u32, &ticks, .Add, 1, .monotonic);
}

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

// var blink_stack: [4096]u8 align(8) = undefined;
var a_stack: [4096]u8 align(8) = undefined;
var b_stack: [4096]u8 align(8) = undefined;
const Task = extern struct {
    saved_frame: *TaskStackFrame,
    limit: usize,
};
var tasks: [2]Task = undefined;
var current: u1 = 0;

pub fn kernel_main() noreturn {
    scb.SHPR[14 - 4] = 0xff;
    tasks[0].limit = @intFromPtr(&a_stack);
    tasks[1] = .{
        .saved_frame = prepare_task_stack(&b_stack, &task_b),
        .limit = @intFromPtr(&b_stack),
    };
    start_on_psp(&a_stack, &task_a);
}

fn prepare_task_stack(stack: *align(8) [4096]u8, entry: *const fn () callconv(.c) noreturn) *TaskStackFrame {
    const top = @intFromPtr(stack) + stack.len;
    const frame: *TaskStackFrame = @ptrFromInt(top - @sizeOf(TaskStackFrame));
    frame.* = .{
        .pc = @intFromPtr(entry) & ~@as(u32, 1),
        .lr = @intFromPtr(&task_returned),
    };
    return frame;
}

fn task_returned() callconv(.c) noreturn {
    @trap();
}

fn start_on_psp(stack: *align(8) [4096]u8, entry: *const fn () callconv(.c) noreturn) noreturn {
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

fn blink_task() callconv(.c) noreturn {
    init_ld1();

    systick.LOAD = hsi_hz / 1000 - 1;
    systick.VAL = 0;
    systick.CTRL = stm32.SysTick_CTRL_CLKSOURCE_Msk | stm32.SysTick_CTRL_TICKINT_Msk | stm32.SysTick_CTRL_ENABLE_Msk;

    for (0..5) |_| {
        turn_on_ld1();
        delay_ms(500);
        turn_off_ld1();
        delay_ms(500);
    }

    systick.CTRL = 0;
    while (true) asm volatile ("wfi");
}

export var a_runs: u32 = 0;
fn task_a() callconv(.c) noreturn {
    const runs: *volatile u32 = &a_runs;
    while (true) {
        runs.* +%= 1;
        yield();
    }
}

export var b_runs: u32 = 0;
fn task_b() callconv(.c) noreturn {
    const runs: *volatile u32 = &b_runs;
    while (true) {
        runs.* +%= 1;
        yield();
    }
}

fn yield() void {
    scb.ICSR = stm32.SCB_ICSR_PENDSVSET_Msk;
    asm volatile (
        \\dsb sy
        \\isb
        ::: .{ .memory = true });
}

pub fn pendsv_handler() callconv(.naked) void {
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
        \\bl select_next_task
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

export fn select_next_task(frame: *TaskStackFrame) *const Task {
    tasks[current].saved_frame = frame;
    current ^= 1;
    return &tasks[current];
}

fn delay_ms(ms: u32) void {
    const start = @atomicLoad(u32, &ticks, .monotonic);
    while (@atomicLoad(u32, &ticks, .monotonic) -% start < ms) {
        asm volatile ("wfi");
    }
}

fn init_ld1() void {
    enable_ld1_clocks();

    pwr.SVMCR3 |= stm32.PWR_SVMCR3_VDDIO2SV;

    turn_off_ld1();
    gpio_o.OTYPER &= ~stm32.GPIO_OTYPER_OT1;
    gpio_o.MODER = (gpio_o.MODER & ~stm32.GPIO_MODER_MODE1) | stm32.GPIO_MODER_MODE1_0;
}

fn enable_ld1_clocks() void {
    rcc.AHB4ENSR = stm32.RCC_AHB4ENSR_GPIOOENS | stm32.RCC_AHB4ENSR_PWRENS;
    _ = rcc.AHB4ENR;
}

fn turn_on_ld1() void {
    gpio_o.BSRR = stm32.GPIO_BSRR_BS1;
}

fn turn_off_ld1() void {
    gpio_o.BSRR = stm32.GPIO_BSRR_BR1;
}
