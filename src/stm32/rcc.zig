const stm32 = @import("stm32");

const regs: *volatile stm32.RCC_TypeDef = stm32.RCC_S;

pub const apb1 = struct {
    pub const Clocks = struct {
        tim2: bool = false,
    };

    pub fn enableClocks(clocks: Clocks) void {
        var mask: u32 = 0;
        if (clocks.tim2) mask |= stm32.RCC_APB1ENSR1_TIM2ENS;
        regs.APB1ENSR1 = mask;
        _ = regs.APB1ENR1;
    }
};

/// Currently supports only HSI as the system clock source.
pub fn timerGroupClockHz() error{UnsupportedSystemClockSource}!u32 {
    if (regs.CFGR1 & stm32.RCC_CFGR1_SYSSWS != 0) return error.UnsupportedSystemClockSource;
    const hsi_div: u2 = @intCast((regs.HSICFGR & stm32.RCC_HSICFGR_HSIDIV) >> stm32.RCC_HSICFGR_HSIDIV_Pos);
    const tim_pre: u2 = @intCast((regs.CFGR2 & stm32.RCC_CFGR2_TIMPRE) >> stm32.RCC_CFGR2_TIMPRE_Pos);
    return (@as(u32, 64_000_000) >> hsi_div) >> tim_pre;
}

pub const ahb4 = struct {
    pub const Clocks = struct {
        gpio_o: bool = false,
        pwr: bool = false,
    };

    pub fn enableClocks(clocks: Clocks) void {
        var mask: u32 = 0;
        if (clocks.gpio_o) mask |= stm32.RCC_AHB4ENSR_GPIOOENS;
        if (clocks.pwr) mask |= stm32.RCC_AHB4ENSR_PWRENS;
        regs.AHB4ENSR = mask;
        _ = regs.AHB4ENR;
    }
};
