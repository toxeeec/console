const stm32 = @import("stm32");

const regs: *volatile stm32.TIM_TypeDef = stm32.TIM2_S;

pub const CounterConfig = struct {
    prescaler: u16,
    reload: u32,
};

pub fn startCounter(config: CounterConfig) void {
    regs.CR1 = 0;
    regs.SMCR = 0;
    regs.DIER = 0;
    regs.PSC = config.prescaler;
    regs.ARR = config.reload;
    regs.EGR = stm32.TIM_EGR_UG;
    regs.SR = 0;
    regs.CR1 = stm32.TIM_CR1_CEN;
}

pub fn count() u32 {
    return regs.CNT;
}
