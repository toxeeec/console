const stm32 = @import("stm32");

pub const Port = enum { c, o };
pub const Level = enum(u1) { low, high };
pub const OutputType = enum(u1) {
    push_pull = 0,
    open_drain = 1,
};
pub const Mode = enum(u2) {
    input = 0b00,
    output = 0b01,
    alternate = 0b10,
    analog = 0b11,
};

pub const Pin = struct {
    port: Port,
    number: u4,

    fn regs(pin: Pin) *volatile stm32.GPIO_TypeDef {
        return switch (pin.port) {
            .c => stm32.GPIOC_S,
            .o => stm32.GPIOO_S,
        };
    }

    pub fn write(pin: Pin, level: Level) void {
        const bit: u5 = switch (level) {
            .high => pin.number,
            .low => @as(u5, pin.number) + 16,
        };
        pin.regs().BSRR = @as(u32, 1) << bit;
    }

    pub fn setOutputType(pin: Pin, output_type: OutputType) void {
        const port = pin.regs();
        const mask = @as(u32, 1) << pin.number;
        port.OTYPER = (port.OTYPER & ~mask) | (@as(u32, @backingInt(output_type)) << pin.number);
    }

    pub fn setMode(pin: Pin, mode: Mode) void {
        const port = pin.regs();
        const shift = @as(u5, pin.number) * 2;
        const mask = @as(u32, 0b11) << shift;
        port.MODER = (port.MODER & ~mask) | (@as(u32, @backingInt(mode)) << shift);
    }
};
