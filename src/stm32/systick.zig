const stm32 = @import("stm32");

const regs: *volatile stm32.SysTick_Type = stm32.SysTick;

pub const Config = struct {
    cycles_per_tick: u32,
    interrupt: bool,
};

pub fn start(comptime config: Config) void {
    if (config.cycles_per_tick == 0 or config.cycles_per_tick > (1 << 24))
        @compileError("SysTick cycles_per_tick must be between 1 and 2^24");

    regs.LOAD = config.cycles_per_tick - 1;
    regs.VAL = 0;
    regs.CTRL = stm32.SysTick_CTRL_CLKSOURCE_Msk | stm32.SysTick_CTRL_ENABLE_Msk |
        (if (config.interrupt) stm32.SysTick_CTRL_TICKINT_Msk else 0);
}

pub fn stop() void {
    regs.CTRL = 0;
}
