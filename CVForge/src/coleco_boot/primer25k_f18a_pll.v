// Independent F18A clocks from the 50 MHz reference:
// 50/2 * 40 = 1000 MHz VCO, divided by 10 and 40.
module primer25k_f18a_pll (
    input wire clk,
    output wire lock, core_clk, video_clk
);
    PLLA pll (
        .CLKIN(clk), .CLKFB(1'b0), .LOCK(lock), .CLKOUT0(core_clk), .CLKOUT1(video_clk),
        .CLKOUT2(), .CLKOUT3(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(), .CLKFBOUT(), .MDRDO(),
        .RESET(1'b0), .PLLPWD(1'b0), .RESET_I(1'b0), .RESET_O(1'b0),
        .PSSEL(3'b0), .PSDIR(1'b0), .PSPULSE(1'b0),
        .SSCPOL(1'b0), .SSCON(1'b0), .SSCMDSEL(7'b0), .SSCMDSEL_FRAC(3'b0),
        .MDCLK(1'b0), .MDOPC(2'b0), .MDAINC(2'b0), .MDWDI(8'b0)
    );
    defparam pll.FCLKIN = "50";
    defparam pll.IDIV_SEL = 2;
    defparam pll.FBDIV_SEL = 1;
    defparam pll.MDIV_SEL = 40;
    defparam pll.MDIV_FRAC_SEL = 0;
    defparam pll.ODIV0_SEL = 10;
    defparam pll.ODIV1_SEL = 40;
    defparam pll.CLKFB_SEL = "INTERNAL";
    defparam pll.CLKOUT0_EN = "TRUE";
    defparam pll.CLKOUT1_EN = "TRUE";
    defparam pll.CLKOUT2_EN = "FALSE";
    defparam pll.CLKOUT3_EN = "FALSE";
    defparam pll.CLKOUT4_EN = "FALSE";
    defparam pll.CLKOUT5_EN = "FALSE";
    defparam pll.CLKOUT6_EN = "FALSE";
endmodule
