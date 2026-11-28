const stm32 = @import("stm32");

const regs: *volatile stm32.PWR_TypeDef = stm32.PWR_S;

pub const vddio2 = struct {
    pub fn markValid() void {
        regs.SVMCR3 |= stm32.PWR_SVMCR3_VDDIO2SV;
    }
};
