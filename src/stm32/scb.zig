const stm32 = @import("stm32");

const regs: *volatile stm32.SCB_Type = stm32.SCB;

pub fn setVectorTable(address: u32) void {
    regs.VTOR = address;
    asm volatile (
        \\dsb sy
        \\isb
        ::: .{ .memory = true });
}

pub const Exception = enum(i8) {
    nmi = stm32.NonMaskableInt_IRQn,
    hard_fault = stm32.HardFault_IRQn,
    mem_manage = stm32.MemoryManagement_IRQn,
    bus_fault = stm32.BusFault_IRQn,
    usage_fault = stm32.UsageFault_IRQn,
    svc = stm32.SVCall_IRQn,
    debug_monitor = stm32.DebugMonitor_IRQn,
    pend_sv = stm32.PendSV_IRQn,
    sys_tick = stm32.SysTick_IRQn,
};

pub fn setPriority(comptime exception: Exception, priority: u4) void {
    // SHPR[0] is the MemManage priority byte.
    const index: usize = switch (exception) {
        .nmi, .hard_fault => @compileError(@tagName(exception) ++ " has a fixed priority"),
        else => @intCast(@backingInt(exception) - stm32.MemoryManagement_IRQn),
    };
    regs.SHPR[index] = @as(u8, priority) << (8 - stm32.__NVIC_PRIO_BITS);
}

pub fn pend(comptime exception: Exception) void {
    regs.ICSR = switch (exception) {
        .nmi => stm32.SCB_ICSR_PENDNMISET_Msk,
        .pend_sv => stm32.SCB_ICSR_PENDSVSET_Msk,
        .sys_tick => stm32.SCB_ICSR_PENDSTSET_Msk,
        else => @compileError(@tagName(exception) ++ " cannot be pended through ICSR"),
    };
    asm volatile (
        \\dsb sy
        \\isb
        ::: .{ .memory = true });
}
