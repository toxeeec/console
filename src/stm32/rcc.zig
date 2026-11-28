const stm32 = @import("stm32");

const regs: *volatile stm32.RCC_TypeDef = stm32.RCC_S;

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
